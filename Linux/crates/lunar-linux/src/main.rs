//! Lunar for Linux — Ultra-low RAM native Rust browser.
//! - Default build: zero-dependency core + WGSL shader verification & CLI runner (compiles anywhere).
//! - `--features gtk-ui` on Linux: full native GTK4 + WebKitGTK 6.0 browser with Liquid Glass styling,
//!   non-overlapping top bar + vertical/horizontal tabs, Stealth ephemeral sessions, ad blocker,
//!   multi-profile history/bookmarks/stars/shortcuts, and immediate tab-close RAM reclamation.

use lunar_core::{ad_blocker, LunarStore, TabSession};
use lunar_gpu::verify_shaders_present;

#[cfg(all(target_os = "linux", feature = "gtk-ui"))]
mod linux_ui {
    use gtk4::prelude::*;
    use gtk4::{
        Application, ApplicationWindow, Box as GtkBox, Button, CssProvider, Entry, Orientation,
        ScrolledWindow,
    };
    use lunar_core::{ad_blocker, navigation, LunarStore, OperatingMode, TabLayout, TabSession};
    use std::cell::RefCell;
    use std::rc::Rc;
    use webkit6::prelude::*;
    use webkit6::{
        CacheModel, NetworkSession, UserContentFilterStore, UserContentInjectedFrames,
        UserStyleLevel, UserStyleSheet, WebView,
    };

    const LIQUID_GLASS_CSS: &str = r#"
    window {
        background-color: @window_bg_color;
        font-family: "Inter", "SF Pro Display", "Cantarell", system-ui, sans-serif;
    }
    .lunar-topbar {
        padding: 8px 12px;
        border-bottom: 1px solid alpha(currentColor, 0.08);
    }
    .lunar-pill {
        border-radius: 999px;
        padding: 4px 10px;
        background-color: alpha(currentColor, 0.07);
        border: 1px solid alpha(currentColor, 0.10);
        min-height: 32px;
    }
    .lunar-pill:hover {
        background-color: alpha(currentColor, 0.11);
    }
    .lunar-address {
        border-radius: 999px;
        padding: 0 14px;
        min-height: 34px;
        background-color: alpha(currentColor, 0.07);
        border: 1px solid alpha(currentColor, 0.10);
    }
    .lunar-sidebar {
        padding: 8px;
        border-right: 1px solid alpha(currentColor, 0.08);
        min-width: 224px;
    }
    .lunar-tab-strip {
        padding: 4px 10px;
        border-bottom: 1px solid alpha(currentColor, 0.08);
    }
    "#;

    fn configure_low_ram_webview(view: &WebView, mode: OperatingMode) {
        if let Some(ctx) = view.web_context() {
            // Slashes WebKitGTK decoded cache footprint on Linux
            let cache_model = match mode {
                OperatingMode::Performance => CacheModel::WebBrowser,
                _ => CacheModel::DocumentViewer,
            };
            ctx.set_cache_model(cache_model);
        }
        // Inject Lunar's cosmetic ad-hiding selectors and compiled network content filter
        if let Some(ucm) = view.user_content_manager() {
            let css = ad_blocker::cosmetic_css();
            let sheet = UserStyleSheet::new(
                &css,
                UserContentInjectedFrames::AllFrames,
                UserStyleLevel::User,
                &[],
                &[],
            );
            ucm.add_style_sheet(&sheet);

            let filter_dir = std::env::temp_dir().join("lunar-webkit-filters");
            let _ = std::fs::create_dir_all(&filter_dir);
            if let Some(path_str) = filter_dir.to_str() {
                let filter_store = UserContentFilterStore::new(path_str);
                let json = ad_blocker::webkit_content_filter_json();
                let bytes = gtk4::glib::Bytes::from(json.as_bytes());
                let ucm_clone = ucm.clone();
                filter_store.save(
                    "lunar-adblock-v1",
                    &bytes,
                    None::<&gtk4::gio::Cancellable>,
                    move |res| {
                        if let Ok(filter) = res {
                            ucm_clone.add_filter(&filter);
                        }
                    },
                );
            }
        }
    }

    pub fn run() {
        let app = Application::builder()
            .application_id("org.lunar.browser")
            .build();

        app.connect_activate(|app| {
            let provider = CssProvider::new();
            provider.load_from_data(LIQUID_GLASS_CSS);
            if let Some(display) = gtk4::gdk::Display::default() {
                gtk4::style_context_add_provider_for_display(
                    &display,
                    &provider,
                    gtk4::STYLE_PROVIDER_PRIORITY_APPLICATION,
                );
            }

            let store = Rc::new(RefCell::new(LunarStore::new(None)));
            let session = Rc::new(RefCell::new(TabSession::new()));
            session.borrow_mut().open_tab("https://duckduckgo.com/", false);

            let root = GtkBox::new(Orientation::Vertical, 0);

            // Non-overlapping Liquid Glass top bar
            let topbar = GtkBox::new(Orientation::Horizontal, 8);
            topbar.add_css_class("lunar-topbar");

            let back_btn = Button::with_label("‹");
            back_btn.add_css_class("lunar-pill");
            let fwd_btn = Button::with_label("›");
            fwd_btn.add_css_class("lunar-pill");
            let reload_btn = Button::with_label("↻");
            reload_btn.add_css_class("lunar-pill");

            let address = Entry::new();
            address.add_css_class("lunar-address");
            address.set_hexpand(true);
            address.set_placeholder_text(Some("Search anything or enter website"));

            let star_btn = Button::with_label("☆");
            star_btn.add_css_class("lunar-pill");
            let stealth_btn = Button::with_label("Stealth");
            stealth_btn.add_css_class("lunar-pill");
            let new_tab_btn = Button::with_label("+");
            new_tab_btn.add_css_class("lunar-pill");

            topbar.append(&back_btn);
            topbar.append(&fwd_btn);
            topbar.append(&reload_btn);
            topbar.append(&address);
            topbar.append(&star_btn);
            topbar.append(&stealth_btn);
            topbar.append(&new_tab_btn);
            root.append(&topbar);

            // Persistent WebKitGTK WebView (reused across navigations for minimal RSS)
            let mode = store.borrow().operating_mode();
            let webview = WebView::new();
            webview.set_hexpand(true);
            webview.set_vexpand(true);
            configure_low_ram_webview(&webview, mode);
            webview.load_uri("https://duckduckgo.com/");

            // Layout container supporting Vertical sidebar or Horizontal strip
            let content_box = GtkBox::new(
                if store.borrow().tab_layout() == TabLayout::Vertical {
                    Orientation::Horizontal
                } else {
                    Orientation::Vertical
                },
                0,
            );
            content_box.set_hexpand(true);
            content_box.set_vexpand(true);

            let tab_scroller = ScrolledWindow::new();
            let tab_list = GtkBox::new(
                if store.borrow().tab_layout() == TabLayout::Vertical {
                    Orientation::Vertical
                } else {
                    Orientation::Horizontal
                },
                4,
            );
            tab_scroller.set_child(Some(&tab_list));
            if store.borrow().tab_layout() == TabLayout::Vertical {
                tab_scroller.add_css_class("lunar-sidebar");
            } else {
                tab_scroller.add_css_class("lunar-tab-strip");
            }
            content_box.append(&tab_scroller);
            content_box.append(&webview);
            root.append(&content_box);

            // Helper to rebuild visible tab buttons
            let rebuild_tabs = {
                let tab_list = tab_list.clone();
                let session = session.clone();
                let webview = webview.clone();
                let address = address.clone();
                Rc::new(move || {
                    while let Some(child) = tab_list.first_child() {
                        tab_list.remove(&child);
                    }
                    let tabs = session.borrow().tabs.clone();
                    let active_id = session.borrow().active_tab_id;
                    for tab in tabs {
                        let label = if tab.title.is_empty() || tab.title == "New Tab" {
                            navigation::extract_host(&tab.url)
                        } else {
                            tab.title.clone()
                        };
                        let btn = Button::with_label(if label.is_empty() { "New Tab" } else { &label });
                        btn.add_css_class("lunar-pill");
                        if Some(tab.id) == active_id {
                            btn.set_opacity(1.0);
                        } else {
                            btn.set_opacity(0.68);
                        }
                        let sess_c = session.clone();
                        let wv_c = webview.clone();
                        let addr_c = address.clone();
                        let tab_id = tab.id;
                        let tab_url = tab.url.clone();
                        btn.connect_clicked(move |_| {
                            sess_c.borrow_mut().select_tab(tab_id);
                            addr_c.set_text(&tab_url);
                            wv_c.load_uri(&tab_url);
                        });
                        tab_list.append(&btn);
                    }
                })
            };
            rebuild_tabs();

            // + New Tab button
            {
                let sess_new = session.clone();
                let wv_new = webview.clone();
                let addr_new = address.clone();
                let rebuild_new = rebuild_tabs.clone();
                new_tab_btn.connect_clicked(move |_| {
                    sess_new.borrow_mut().open_tab("https://duckduckgo.com/", false);
                    addr_new.set_text("https://duckduckgo.com/");
                    wv_new.load_uri("https://duckduckgo.com/");
                    rebuild_new();
                });
            }

            // Sync address bar, star icon, tab metadata, and history on real URI navigation
            {
                let addr_sync = address.clone();
                let star_sync = star_btn.clone();
                let store_sync = store.clone();
                let sess_sync = session.clone();
                let rebuild_sync = rebuild_tabs.clone();
                webview.connect_uri_notify(move |wv| {
                    if let Some(uri) = wv.uri() {
                        let url = uri.to_string();
                        if !url.is_empty() && !url.starts_with("about:") {
                            addr_sync.set_text(&url);
                            let is_starred = store_sync.borrow().is_starred(&url);
                            star_sync.set_label(if is_starred { "★" } else { "☆" });
                            let host = navigation::extract_host(&url);
                            let is_stealth = sess_sync
                                .borrow()
                                .active_tab()
                                .map(|t| t.is_stealth)
                                .unwrap_or(false);
                            if let Some(tab) = sess_sync.borrow_mut().active_tab_mut() {
                                tab.url = url.clone();
                                if !host.is_empty() {
                                    tab.title = host.clone();
                                }
                            }
                            store_sync.borrow_mut().record_visit(&url, &host, is_stealth);
                            rebuild_sync();
                        }
                    }
                });
            }

            // Handle target=_blank / window.open in the active webview
            {
                let sess_open = session.clone();
                let rebuild_open = rebuild_tabs.clone();
                webview.connect_create(move |wv, action| {
                    if let Some(req) = action.request() {
                        if let Some(uri) = req.uri() {
                            let url = navigation::strip_tracking_parameters(&uri.to_string());
                            if !url.is_empty() && !ad_blocker::is_blocked_url(&url) {
                                sess_open.borrow_mut().open_tab(&url, false);
                                wv.load_uri(&url);
                                rebuild_open();
                            }
                        }
                    }
                    None
                });
            }

            // Navigation handlers
            let wv_back = webview.clone();
            back_btn.connect_clicked(move |_| wv_back.go_back());
            let wv_fwd = webview.clone();
            fwd_btn.connect_clicked(move |_| wv_fwd.go_forward());
            let wv_reload = webview.clone();
            reload_btn.connect_clicked(move |_| wv_reload.reload());

            let wv_nav = webview.clone();
            let store_nav = store.clone();
            let sess_nav = session.clone();
            address.connect_activate(move |entry| {
                let raw = entry.text().to_string();
                let engine = store_nav.borrow().search_engine();
                let resolved = navigation::strip_tracking_parameters(&navigation::resolve_url(
                    &raw, engine,
                ));
                if resolved.is_empty() || ad_blocker::is_blocked_url(&resolved) {
                    return;
                }
                let is_stealth = sess_nav
                    .borrow()
                    .active_tab()
                    .map(|t| t.is_stealth)
                    .unwrap_or(false);
                store_nav
                    .borrow_mut()
                    .record_visit(&resolved, &navigation::extract_host(&resolved), is_stealth);
                entry.set_text(&resolved);
                wv_nav.load_uri(&resolved);
            });

            // Star current site (uses live WebView URI, not unsubmitted typed text)
            let store_star = store.clone();
            let wv_star = webview.clone();
            star_btn.connect_clicked(move |btn| {
                let url = wv_star.uri().map(|u| u.to_string()).unwrap_or_default();
                if url.is_empty() {
                    return;
                }
                let starred = store_star.borrow_mut().toggle_star(&url, "");
                btn.set_label(if starred { "★" } else { "☆" });
            });

            // Ephemeral Stealth window (zero cookies/history persisted, RAM freed on close)
            let app_clone = app.clone();
            let store_stealth = store.clone();
            stealth_btn.connect_clicked(move |_| {
                let ephemeral = NetworkSession::new_ephemeral();
                let stealth_wv = WebView::builder().network_session(&ephemeral).build();
                stealth_wv.set_hexpand(true);
                stealth_wv.set_vexpand(true);
                configure_low_ram_webview(&stealth_wv, OperatingMode::Lite);
                stealth_wv.load_uri("https://duckduckgo.com/");

                let stealth_root = GtkBox::new(Orientation::Vertical, 0);
                let stealth_bar = GtkBox::new(Orientation::Horizontal, 8);
                stealth_bar.add_css_class("lunar-topbar");
                let s_back = Button::with_label("‹");
                s_back.add_css_class("lunar-pill");
                let s_fwd = Button::with_label("›");
                s_fwd.add_css_class("lunar-pill");
                let s_reload = Button::with_label("↻");
                s_reload.add_css_class("lunar-pill");
                let s_addr = Entry::new();
                s_addr.add_css_class("lunar-address");
                s_addr.set_hexpand(true);
                s_addr.set_placeholder_text(Some("Stealth — Search anything or enter website"));
                stealth_bar.append(&s_back);
                stealth_bar.append(&s_fwd);
                stealth_bar.append(&s_reload);
                stealth_bar.append(&s_addr);
                stealth_root.append(&stealth_bar);
                stealth_root.append(&stealth_wv);

                let swv_b = stealth_wv.clone();
                s_back.connect_clicked(move |_| swv_b.go_back());
                let swv_f = stealth_wv.clone();
                s_fwd.connect_clicked(move |_| swv_f.go_forward());
                let swv_r = stealth_wv.clone();
                s_reload.connect_clicked(move |_| swv_r.reload());
                let swv_nav = stealth_wv.clone();
                let st_nav = store_stealth.clone();
                s_addr.connect_activate(move |entry| {
                    let engine = st_nav.borrow().search_engine();
                    let resolved = navigation::strip_tracking_parameters(&navigation::resolve_url(
                        &entry.text(),
                        engine,
                    ));
                    if !resolved.is_empty() && !ad_blocker::is_blocked_url(&resolved) {
                        entry.set_text(&resolved);
                        swv_nav.load_uri(&resolved);
                    }
                });
                let s_addr_sync = s_addr.clone();
                stealth_wv.connect_uri_notify(move |wv| {
                    if let Some(uri) = wv.uri() {
                        s_addr_sync.set_text(&uri);
                    }
                });

                let win = ApplicationWindow::builder()
                    .application(&app_clone)
                    .title("Lunar — Stealth")
                    .default_width(1120)
                    .default_height(740)
                    .child(&stealth_root)
                    .build();
                // Immediately terminate WebProcess on close so zero audio or RAM lingers
                let wv_close = stealth_wv.clone();
                win.connect_close_request(move |_| {
                    wv_close.terminate_web_process();
                    gtk4::glib::Propagation::Proceed
                });
                win.present();
            });

            let window = ApplicationWindow::builder()
                .application(app)
                .title("Lunar")
                .default_width(1280)
                .default_height(820)
                .child(&root)
                .build();

            let wv_close = webview.clone();
            window.connect_close_request(move |_| {
                wv_close.terminate_web_process();
                gtk4::glib::Propagation::Proceed
            });
            window.present();
        });

        app.run();
    }
}

fn main() {
    #[cfg(all(target_os = "linux", feature = "gtk-ui"))]
    {
        linux_ui::run();
    }

    #[cfg(not(all(target_os = "linux", feature = "gtk-ui")))]
    {
        let store = LunarStore::new(None);
        let mut session = TabSession::new();
        session.open_tab("about:newtab", false);
        println!("Lunar for Linux (Rust + WGPU/WGSL + WebKitGTK)");
        println!(
            "Profile: {} ({}) · Layout: {} · Mode: {}",
            store.active_profile().display_name,
            store.active_profile().initials(),
            store.tab_layout().as_str(),
            store.operating_mode().as_str()
        );
        println!(
            "Ad blocker: {} domains, {} cosmetic selectors",
            ad_blocker::BLOCKED_DOMAINS.len(),
            ad_blocker::COSMETIC_SELECTORS.len()
        );
        println!(
            "WGSL shaders verified: {}",
            verify_shaders_present()
        );
    }
}
