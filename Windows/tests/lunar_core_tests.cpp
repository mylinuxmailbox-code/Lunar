#include "lunar_core.hpp"

#include <cassert>
#include <filesystem>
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

} // namespace

int main() {
    test_url_and_privacy();
    test_profiles_lists_stars_shortcuts_and_persistence();
    test_history_cap();
    test_modes_downloads_and_extensions();
    std::cout << "All lunar_core C++20 tests passed.\n";
    return 0;
}
