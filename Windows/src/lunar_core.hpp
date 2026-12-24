#pragma once

#include <cstddef>
#include <cstdint>
#include <filesystem>
#include <optional>
#include <string>
#include <vector>

namespace lunar {

enum class SearchEngine {
    DuckDuckGo,
    Google,
    Bing,
    Brave,
    Ecosia
};

enum class TabLayout {
    Vertical,
    Horizontal
};

enum class OperatingMode {
    Performance,
    Balanced,
    Eco,
    Lite,
    LitePro
};

enum class AccountProvider {
    Google,
    AppleID,
    ProtonMail
};

std::string to_string(SearchEngine engine);
SearchEngine search_engine_from_string(const std::string& s);
std::string search_base_url(SearchEngine engine);

std::string to_string(TabLayout layout);
TabLayout tab_layout_from_string(const std::string& s);

std::string to_string(OperatingMode mode);
OperatingMode operating_mode_from_string(const std::string& s);
std::size_t max_resident_inactive_tabs(OperatingMode mode);
bool is_lite_ui(OperatingMode mode);

std::string to_string(AccountProvider provider);
std::string provider_sign_in_url(AccountProvider provider);
inline constexpr const char* kChromeWebStoreURL = "https://chromewebstore.google.com/";

struct AccountLink {
    AccountProvider provider{};
    std::string label;
    bool is_linked{false};
};

struct HistoryEntry {
    std::string title;
    std::string url;
    std::string search_query;
    std::uint32_t visit_count{1};
};

struct BookmarkEntry {
    std::string title;
    std::string url;
    bool is_starred{false};
};

struct BookmarkList {
    std::string name;
    std::vector<BookmarkEntry> items;
};

struct WebsiteShortcut {
    std::string title;
    std::string url;
    char key{}; // lowercase ASCII letter or digit; triggered via Ctrl+Alt+<Key>

    [[nodiscard]] std::string display_chord() const;
};

struct ExtensionEntry {
    std::string name;
    std::string path;
    bool is_enabled{true};
};

struct TabEntry {
    std::string id;
    std::string title;
    std::string url;
    bool is_stealth{false};
};

struct Profile {
    std::string id;
    std::string display_name{"Lunar Profile"};
    std::string email;
    std::vector<AccountLink> accounts;
    std::vector<HistoryEntry> history;
    std::vector<BookmarkEntry> bookmarks;
    std::vector<BookmarkList> bookmark_lists;
    std::vector<WebsiteShortcut> shortcuts;

    [[nodiscard]] std::string initials() const;
};

struct AddressSuggestion {
    std::string title;
    std::string url;
    std::string subtitle;
    int score{0};
};

namespace url_utils {
std::string trim(const std::string& s);
std::string to_lower(const std::string& s);
std::string initials_for(const std::string& name);
std::string resolve_url(const std::string& raw, SearchEngine engine = SearchEngine::DuckDuckGo);
std::string strip_tracking_parameters(const std::string& url);
std::optional<std::string> extract_search_query(const std::string& url);
std::string extract_host(const std::string& url);
} // namespace url_utils

class LunarStore {
public:
    static constexpr std::size_t kMaxHistoryEntries = 500;
    static constexpr std::size_t kMaxBookmarks = 500;

    explicit LunarStore(std::optional<std::filesystem::path> storage_dir = std::nullopt);

    [[nodiscard]] const std::vector<Profile>& profiles() const noexcept { return profiles_; }
    [[nodiscard]] std::size_t active_profile_index() const noexcept { return active_profile_index_; }
    [[nodiscard]] const Profile& active_profile() const noexcept { return profiles_[active_profile_index_]; }
    [[nodiscard]] Profile& active_profile_mut() noexcept { return profiles_[active_profile_index_]; }

    [[nodiscard]] TabLayout tab_layout() const noexcept { return tab_layout_; }
    void set_tab_layout(TabLayout layout);

    [[nodiscard]] SearchEngine search_engine() const noexcept { return search_engine_; }
    void set_search_engine(SearchEngine engine);

    [[nodiscard]] OperatingMode operating_mode() const noexcept { return operating_mode_; }
    void set_operating_mode(OperatingMode mode);

    [[nodiscard]] const std::string& download_directory() const noexcept { return download_directory_; }
    void set_download_directory(const std::string& path);

    // Windows Extensions (Chrome Web Store / unpacked extension metadata)
    [[nodiscard]] const std::vector<ExtensionEntry>& extensions() const noexcept { return extensions_; }
    void add_extension(const std::string& name, const std::string& path);
    bool toggle_extension(std::size_t index);
    bool remove_extension(std::size_t index);

    // Multi-profile management
    Profile& create_profile(const std::string& display_name, const std::string& email = "");
    bool select_profile(std::size_t index);
    bool delete_profile(std::size_t index);
    void update_active_profile(const std::string& display_name, const std::string& email);

    // Per-profile connected accounts (never stores passwords)
    void link_account(AccountProvider provider, const std::string& label = "");
    void unlink_account(AccountProvider provider);
    [[nodiscard]] const AccountLink* find_account(AccountProvider provider) const;

    // Per-profile history (strictly skipped in Stealth mode)
    void record_visit(const std::string& url, const std::string& title = "", bool is_stealth = false);
    void remove_history_at(std::size_t index);
    void clear_history();

    // Per-profile named bookmark lists (separate from history)
    BookmarkList& create_bookmark_list(const std::string& name);
    bool delete_bookmark_list(std::size_t list_index);
    bool add_to_bookmark_list(std::size_t list_index, const std::string& url, const std::string& title = "");
    bool remove_from_bookmark_list(std::size_t list_index, std::size_t item_index);

    // Per-profile starred websites
    bool toggle_star(const std::string& url, const std::string& title = "");
    [[nodiscard]] bool is_starred(const std::string& url) const;
    [[nodiscard]] std::vector<BookmarkEntry> starred_websites() const;

    // Per-profile Ctrl+Alt+<Key> website shortcuts
    bool add_shortcut(const std::string& title, const std::string& url, char key);
    bool remove_shortcut(char key);
    [[nodiscard]] const WebsiteShortcut* find_shortcut(char key) const;

    // Omnibox ranked suggestions across History, Starred, and Bookmark Lists
    [[nodiscard]] std::vector<AddressSuggestion> address_suggestions(const std::string& query, std::size_t limit = 6) const;

    // Persistence
    bool save() const;
    bool load();
    [[nodiscard]] const std::filesystem::path& storage_file() const noexcept { return state_file_; }

private:
    std::vector<Profile> profiles_;
    std::size_t active_profile_index_{0};
    TabLayout tab_layout_{TabLayout::Vertical};
    SearchEngine search_engine_{SearchEngine::DuckDuckGo};
    OperatingMode operating_mode_{OperatingMode::Balanced};
    std::string download_directory_;
    std::vector<ExtensionEntry> extensions_;
    std::filesystem::path state_file_;
    std::uint64_t next_id_{1};

    void ensure_default_accounts(Profile& profile);
};

} // namespace lunar
