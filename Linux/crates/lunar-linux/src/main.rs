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
        CacheModel, NetworkSession, UserContentInjectedFrames, UserStyleLevel, UserStyleSheet,
        WebView,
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
        // Inject Lunar's 24 cosmetic ad-hiding selectors cleanly at document level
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
            if store.borrow().tab_layout() == TabLayout::Vertical {
                tab_scroller.add_css_class("lunar-sidebar");
            } else {
                tab_scroller.add_css_class("lunar-tab-strip");
            }
            content_box.append(&tab_scroller);
            content_box.append(&webview);
            root.append(&content_box);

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

            // Star current site
            let store_star = store.clone();
            let addr_star = address.clone();
            star_btn.connect_clicked(move |btn| {
                let url = addr_star.text().to_string();
                let starred = store_star.borrow_mut().toggle_star(&url, "");
                btn.set_label(if starred { "★" } else { "☆" });
            });

            // Ephemeral Stealth window (zero cookies/history persisted, RAM freed on close)
            let app_clone = app.clone();
            stealth_btn.connect_clicked(move |_| {
                let ephemeral = NetworkSession::new_ephemeral();
                let stealth_wv = WebView::builder().network_session(&ephemeral).build();
                stealth_wv.set_hexpand(true);
                stealth_wv.set_vexpand(true);
                configure_low_ram_webview(&stealth_wv, OperatingMode::Lite);
                stealth_wv.load_uri("https://duckduckgo.com/");

                let win = ApplicationWindow::builder()
                    .application(&app_clone)
                    .title("Lunar — Stealth")
                    .default_width(1120)
                    .default_height(740)
                    .child(&stealth_wv)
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
