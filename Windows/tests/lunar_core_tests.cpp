#include "lunar_core.hpp"

#include <cassert>
#include <filesystem>
#include <fstream>
#include <iostream>

namespace {

std::filesystem::path make_temp_dir(const std::string& tag) {
    auto dir = std::filesystem::temp_directory_path() / ("lunar-cpp-test-" + tag);
    std::error_code ec;
    std::filesystem::remove_all(dir, ec);
    std::filesystem::create_directories(dir, ec);
    return dir;
}

void test_url_and_privacy() {
    using namespace lunar::url_utils;
    assert(resolve_url("https://apple.com") == "https://apple.com");
    assert(resolve_url("github.com") == "https://github.com");
    assert(resolve_url("lunar browser", lunar::SearchEngine::DuckDuckGo).find("duckduckgo.com") != std::string::npos);

    const std::string tracked = "https://example.com/page?utm_source=x&fbclid=123&ok=1";
    assert(strip_tracking_parameters(tracked) == "https://example.com/page?ok=1");

    auto q = extract_search_query("https://www.google.com/search?q=lunar+browser");
    assert(q.has_value() && *q == "lunar browser");
    assert(!extract_search_query("https://example.com/?q=nope").has_value());
}

void test_profiles_lists_stars_shortcuts_and_persistence() {
    const auto dir = make_temp_dir("store");
    {
        lunar::LunarStore store(dir);
        store.update_active_profile("Prince Arctic", "pa@proton.me");
        assert(store.active_profile().initials() == "PA");

        store.link_account(lunar::AccountProvider::ProtonMail, "pa@proton.me");
        store.record_visit("https://proton.me", "Proton", false);
        store.record_visit("https://secret.example", "Hidden", true); // Stealth skipped
        store.record_visit("https://proton.me", "Proton", false);
        assert(store.active_profile().history.size() == 1);
        assert(store.active_profile().history[0].visit_count == 2);

        auto& docs = store.create_bookmark_list("Dev Docs");
        (void)docs;
        assert(store.add_to_bookmark_list(0, "https://swift.org", "Swift"));
        assert(store.toggle_star("https://github.com", "GitHub"));
        assert(store.is_starred("https://github.com"));
        assert(store.add_shortcut("YouTube", "https://youtube.com", 'y'));
        assert(store.find_shortcut('Y')->display_chord() == "Ctrl+Alt+Y");

        const auto suggestions = store.address_suggestions("git");
        assert(!suggestions.empty() && suggestions[0].url == "https://github.com");

        store.create_profile("Twisted Nematic", "tn@gmail.com");
        assert(store.active_profile().initials() == "TN");
        assert(store.active_profile().history.empty());
        assert(store.active_profile().bookmark_lists.empty());
        assert(store.starred_websites().empty());
        assert(!store.find_account(lunar::AccountProvider::ProtonMail)->is_linked);

        store.set_tab_layout(lunar::TabLayout::Horizontal);
    }

    lunar::LunarStore reloaded(dir);
    assert(reloaded.profiles().size() == 2);
    assert(reloaded.tab_layout() == lunar::TabLayout::Horizontal);
    assert(reloaded.active_profile().display_name == "Twisted Nematic");

    assert(reloaded.select_profile(0));
    assert(reloaded.active_profile().display_name == "Prince Arctic");
    assert(reloaded.find_account(lunar::AccountProvider::ProtonMail)->is_linked);
    assert(reloaded.active_profile().bookmark_lists.size() == 1);
    assert(reloaded.starred_websites().size() == 1);
    assert(reloaded.find_shortcut('y') != nullptr);

    assert(reloaded.delete_profile(1));
    assert(reloaded.profiles().size() == 1);
    assert(!reloaded.delete_profile(0)); // cannot delete final profile

    std::error_code ec;
    std::filesystem::remove_all(dir, ec);
}

void test_history_cap() {
    const auto dir = make_temp_dir("cap");
    lunar::LunarStore store(dir);
    for (std::size_t i = 0; i < lunar::LunarStore::kMaxHistoryEntries + 10; ++i) {
        store.record_visit("https://example.com/" + std::to_string(i), "P" + std::to_string(i));
    }
    assert(store.active_profile().history.size() == lunar::LunarStore::kMaxHistoryEntries);
    std::error_code ec;
    std::filesystem::remove_all(dir, ec);
}

void test_modes_downloads_and_extensions() {
    const auto dir = make_temp_dir("win-v13");
    {
        lunar::LunarStore store(dir);
        assert(lunar::max_resident_inactive_tabs(lunar::OperatingMode::Performance) == 8);
        assert(lunar::max_resident_inactive_tabs(lunar::OperatingMode::Balanced) == 4);
        assert(lunar::max_resident_inactive_tabs(lunar::OperatingMode::Eco) == 2);
        assert(lunar::max_resident_inactive_tabs(lunar::OperatingMode::Lite) == 2);
        assert(lunar::max_resident_inactive_tabs(lunar::OperatingMode::LitePro) == 1);
        assert(!lunar::is_lite_ui(lunar::OperatingMode::Eco));
        assert(lunar::is_lite_ui(lunar::OperatingMode::Lite));
        assert(lunar::is_lite_ui(lunar::OperatingMode::LitePro));

        store.set_operating_mode(lunar::OperatingMode::LitePro);
        store.set_download_directory("C:\\Users\\Lunar\\Downloads");
        store.add_extension("uBlock Origin Lite", "C:\\Extensions\\ubol");
        assert(store.extensions().size() == 1);
        assert(store.toggle_extension(0));
        assert(!store.extensions()[0].is_enabled);
    }

    lunar::LunarStore reloaded(dir);
    assert(reloaded.operating_mode() == lunar::OperatingMode::LitePro);
    assert(reloaded.download_directory() == "C:\\Users\\Lunar\\Downloads");
    assert(reloaded.extensions().size() == 1);
    assert(!reloaded.extensions()[0].is_enabled);
    assert(reloaded.remove_extension(0));
    assert(reloaded.extensions().empty());

    std::error_code ec;
    std::filesystem::remove_all(dir, ec);
}

void test_ad_blocker_and_updater() {
    assert(lunar::ad_blocker::blocked_domains().size() >= 60);
    assert(lunar::ad_blocker::cosmetic_selectors().size() >= 20);
    assert(lunar::ad_blocker::is_blocked_url("https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js"));
    assert(lunar::ad_blocker::is_blocked_url("https://sub.doubleclick.net/pixel"));
    assert(lunar::ad_blocker::is_blocked_url("https://example.com/adserver/banner.js"));
    assert(!lunar::ad_blocker::is_blocked_url("https://example.com/article"));

    assert(lunar::updater::is_newer_version("v1.2.1", "1.2"));
    assert(lunar::updater::is_newer_version("v2.0", "1.12"));
    assert(!lunar::updater::is_newer_version("v1.2", "1.2.0"));
    assert(!lunar::updater::is_newer_version("1.1.9", "1.2"));
    assert(lunar::updater::missing_dependency_message({}).empty());
    assert(lunar::updater::missing_dependency_message({"git", "cmake"}) ==
           "Install these to update Lunar: git, cmake");
    const std::string script = lunar::updater::source_update_script("v1.2.1", "C:\\Lunar\\LunarWindows.exe");
    assert(script.find("git clone --depth 1 --branch v1.2.1") != std::string::npos);
    assert(script.find("cmake --build lunar-update-build --config Release") != std::string::npos);

    const std::string css = lunar::ad_blocker::cosmetic_css();
    assert(css.find("ins.adsbygoogle") != std::string::npos);
    assert(css.find("display: none !important") != std::string::npos);
}

void test_extension_validation_pinning_and_tab_session() {
    const auto dir = make_temp_dir("ext-tabs");
    const auto ext_dir = dir / "sample-ext";
    std::filesystem::create_directories(ext_dir);
    {
        std::ofstream mf(ext_dir / "manifest.json");
        mf << R"({"manifest_version":3,"name":"Test Shield","version":"2.1.0","permissions":["storage","tabs","debugger"]})";
    }

    {
        lunar::LunarStore store(dir);
        std::string status;
        assert(store.add_validated_extension(ext_dir, status));
        assert(store.extensions().size() == 1);
        assert(store.extensions()[0].name == "Test Shield");
        assert(store.extensions()[0].version == "2.1.0");
        assert(store.extensions()[0].unsupported_permissions.size() == 1);
        assert(store.extensions()[0].unsupported_permissions[0] == "debugger");
        assert(store.pinned_extensions().empty());

        assert(store.set_extension_pinned(0, true));
        assert(store.pinned_extensions().size() == 1);

        // Missing manifest rejected
        const auto bad_dir = dir / "empty-ext";
        std::filesystem::create_directories(bad_dir);
        assert(!store.add_validated_extension(bad_dir, status));
    }

    lunar::LunarStore reloaded(dir);
    assert(reloaded.extensions().size() == 1);
    assert(reloaded.extensions()[0].version == "2.1.0");
    assert(reloaded.extensions()[0].is_pinned);
    assert(reloaded.extensions()[0].unsupported_permissions.size() == 1);

    // TabSession per-tab error isolation & workspaces
    lunar::TabSession session;
    const std::string t1 = session.open_tab("https://youtube.com", false).id;
    const std::string t2 = session.open_tab("https://broken.example", false).id;
    session.set_error(t2, "TLS handshake failed");
    assert(session.active_tab()->navigation_error.has_value());
    assert(session.select_tab(t1));
    assert(!session.active_tab()->navigation_error.has_value());
    assert(session.create_workspace("Research"));
    assert(session.active_workspace() == "Research");
    assert(session.delete_workspace("Research"));
    assert(!session.delete_workspace("Main"));

    std::error_code ec;
    std::filesystem::remove_all(dir, ec);
}

} // namespace

int main() {
    test_url_and_privacy();
    test_profiles_lists_stars_shortcuts_and_persistence();
    test_history_cap();
    test_modes_downloads_and_extensions();
    test_ad_blocker_and_updater();
    test_extension_validation_pinning_and_tab_session();
    std::cout << "All lunar_core C++20 tests passed.\n";
    return 0;
}
