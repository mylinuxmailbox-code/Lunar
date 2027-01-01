use std::env;
use std::fs;
use std::path::PathBuf;

use lunar_core::ad_blocker;
use lunar_core::navigation;
use lunar_core::updater;
use lunar_core::{AccountProvider, LunarStore, OperatingMode, SearchEngine, TabLayout, TabSession};

fn temp_dir(tag: &str) -> PathBuf {
    let dir = env::temp_dir().join(format!("lunar-rust-test-{tag}"));
    let _ = fs::remove_dir_all(&dir);
    fs::create_dir_all(&dir).expect("create temp dir");
    dir
}

#[test]
fn url_resolution_and_privacy_stripping() {
    assert_eq!(
        navigation::resolve_url("https://kernel.org", SearchEngine::DuckDuckGo),
        "https://kernel.org"
    );
    assert_eq!(
        navigation::resolve_url("archlinux.org", SearchEngine::DuckDuckGo),
        "https://archlinux.org"
    );
    assert!(navigation::resolve_url("rust wgpu", SearchEngine::DuckDuckGo).contains("duckduckgo.com"));
    assert_eq!(
        navigation::strip_tracking_parameters("https://example.com/a?utm_source=x&fbclid=9&keep=1"),
        "https://example.com/a?keep=1"
    );
    assert_eq!(
        navigation::extract_search_query("https://www.google.com/search?q=lunar+linux").as_deref(),
        Some("lunar linux")
    );
    assert_eq!(
        navigation::extract_search_query("https://example.com/?q=ignored"),
        None
    );
}

#[test]
fn multi_profile_bookmarks_stars_shortcuts_and_persistence() {
    let dir = temp_dir("profiles");
    {
        let mut store = LunarStore::new(Some(dir.clone()));
        store.update_active_profile("Prince Arctic", "pa@proton.me");
        assert_eq!(store.active_profile().initials(), "PA");

        store.link_account(AccountProvider::ProtonMail, "pa@proton.me");
        store.record_visit("https://proton.me", "Proton", false);
        store.record_visit("https://secret.example", "Hidden", true);
        store.record_visit("https://proton.me", "Proton", false);
        assert_eq!(store.active_profile().history.len(), 1);
        assert_eq!(store.active_profile().history[0].visit_count, 2);

        store.create_bookmark_list("Linux Docs");
        assert!(store.add_to_bookmark_list(0, "https://wiki.archlinux.org", "Arch Wiki"));
        assert!(store.toggle_star("https://github.com", "GitHub"));
        assert!(store.is_starred("https://github.com"));
        assert!(store.add_shortcut("YouTube", "https://youtube.com", 'y'));
        assert_eq!(store.find_shortcut('Y').unwrap().display_chord(), "Ctrl+Alt+Y");

        let sug = store.address_suggestions("git", 6);
        assert_eq!(sug[0].url, "https://github.com");

        store.create_profile("Twisted Nematic", "tn@gmail.com");
        assert_eq!(store.active_profile().initials(), "TN");
        assert!(store.active_profile().history.is_empty());
        assert!(store.starred_websites().is_empty());
        assert!(!store.find_account(AccountProvider::ProtonMail).unwrap().is_linked);

        store.set_tab_layout(TabLayout::Horizontal);
        store.set_operating_mode(OperatingMode::LitePro);
    }

    let mut reloaded = LunarStore::new(Some(dir.clone()));
    assert_eq!(reloaded.profiles().len(), 2);
    assert_eq!(reloaded.tab_layout(), TabLayout::Horizontal);
    assert_eq!(reloaded.operating_mode(), OperatingMode::LitePro);
    assert!(reloaded.select_profile(0));
    assert_eq!(reloaded.active_profile().display_name, "Prince Arctic");
    assert_eq!(reloaded.active_profile().bookmark_lists.len(), 1);
    assert_eq!(reloaded.starred_websites().len(), 1);
    assert!(reloaded.delete_profile(1));
    assert!(!reloaded.delete_profile(0));

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn history_is_strictly_capped_for_low_ram() {
    let dir = temp_dir("cap");
    let mut store = LunarStore::new(Some(dir.clone()));
    for i in 0..(LunarStore::MAX_HISTORY_ENTRIES + 20) {
        store.record_visit(&format!("https://example.com/{i}"), &format!("P{i}"), false);
    }
    assert_eq!(store.active_profile().history.len(), LunarStore::MAX_HISTORY_ENTRIES);
    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn ad_blocker_extensions_tabs_and_updater() {
    assert!(ad_blocker::BLOCKED_DOMAINS.len() >= 70);
    assert!(ad_blocker::COSMETIC_SELECTORS.len() >= 20);
    assert!(ad_blocker::is_blocked_url("https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js"));
    assert!(!ad_blocker::is_blocked_url("https://wiki.archlinux.org/title/Main_page"));
    assert!(ad_blocker::cosmetic_css().contains("ins.adsbygoogle"));
    assert!(ad_blocker::webkit_content_filter_json().starts_with('['));

    let dir = temp_dir("ext");
    let ext_dir = dir.join("shield");
    fs::create_dir_all(&ext_dir).unwrap();
    fs::write(
        ext_dir.join("manifest.json"),
        r#"{"manifest_version":3,"name":"Shield","version":"1.4.0","permissions":["storage","debugger"]}"#,
    )
    .unwrap();

    let mut store = LunarStore::new(Some(dir.clone()));
    assert!(store.add_validated_extension(&ext_dir).is_ok());
    assert_eq!(store.extensions().len(), 1);
    assert_eq!(store.extensions()[0].unsupported_permissions, vec!["debugger"]);
    assert!(store.set_extension_pinned(0, true));
    assert_eq!(store.pinned_extensions().len(), 1);

    // Per-tab errors & hibernation safeguards
    let mut session = TabSession::new();
    let t1 = session.open_tab("https://youtube.com", false).id.clone();
    let t2 = session.open_tab("https://broken.example", false).id.clone();
    session.set_error(&t2, "TLS error");
    assert!(session.active_tab().unwrap().navigation_error.is_some());
    assert!(session.select_tab(&t1));
    assert!(session.active_tab().unwrap().navigation_error.is_none());
    assert!(session.create_workspace("Kernel"));
    assert!(session.delete_workspace("Kernel"));
    assert!(!session.delete_workspace("Main"));

    // Updater semver (including prefixed tags like linux-v1.3.0)
    assert!(updater::is_newer_version("v1.3.0", "1.2.0"));
    assert!(updater::is_newer_version("linux-v1.3.0", "1.2.0"));
    assert!(!updater::is_newer_version("v1.2", "1.2.0"));

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn security_and_edge_case_regressions() {
    // 1. Ad blocker false positives & trailing-dot bypass
    assert!(!ad_blocker::is_blocked_url("https://example.com/pageadmin"));
    assert!(!ad_blocker::is_blocked_url("https://example.com/adservers-guide"));
    assert!(!ad_blocker::is_blocked_url("https://example.com/login?next=/pagead"));
    assert!(ad_blocker::is_blocked_url("https://doubleclick.net./pixel"));
    assert!(ad_blocker::is_blocked_url("https://example.com/pagead/js"));

    // 2. Host parsing: IPv6 & backslash spoofing
    assert_eq!(navigation::extract_host("http://[::1]:8080/test"), "[::1]");
    assert_eq!(navigation::extract_host("https://evil.com\\@good.com/x"), "evil.com");

    // 3. URL resolution: node.js, e.g., private IPs, file://
    assert!(navigation::resolve_url("node.js", SearchEngine::DuckDuckGo).contains("duckduckgo.com"));
    assert!(navigation::resolve_url("e.g.", SearchEngine::DuckDuckGo).contains("duckduckgo.com"));
    assert_eq!(navigation::resolve_url("192.168.1.1", SearchEngine::DuckDuckGo), "http://192.168.1.1");
    assert_eq!(navigation::resolve_url("localhost:3000", SearchEngine::DuckDuckGo), "http://localhost:3000");
    assert_eq!(navigation::resolve_url("file:///tmp/a.html", SearchEngine::DuckDuckGo), "file:///tmp/a.html");

    // 4. delete_profile before active keeps active profile selected
    let dir = temp_dir("del-shift");
    let mut store = LunarStore::new(Some(dir.clone()));
    store.update_active_profile("A", "");
    store.create_profile("B", "");
    store.create_profile("C", "");
    assert!(store.select_profile(1)); // B
    assert!(store.delete_profile(0)); // delete A
    assert_eq!(store.active_profile().display_name, "B");

    // 5. Nested manifest author.name is ignored in favor of top-level name
    let ext_dir = dir.join("nested-ext");
    fs::create_dir_all(&ext_dir).unwrap();
    fs::write(
        ext_dir.join("manifest.json"),
        r#"{"author":{"name":"Someone Else"},"name":"Real Ext","version":"1.0"}"#,
    )
    .unwrap();
    let v = lunar_core::extensions::validate_extension_dir(&ext_dir);
    assert!(v.ok && v.name == "Real Ext");

    let _ = fs::remove_dir_all(&dir);
}
