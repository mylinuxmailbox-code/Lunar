#include "lunar_core.hpp"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <sstream>
#include <unordered_map>
#include <unordered_set>

namespace lunar {

namespace {

std::string percent_encode_query(const std::string& raw) {
    std::ostringstream out;
    for (unsigned char ch : raw) {
        if (std::isalnum(ch) || ch == '-' || ch == '_' || ch == '.' || ch == '~') {
            out << static_cast<char>(ch);
        } else if (ch == ' ') {
            out << '+';
        } else {
            out << '%' << std::uppercase << std::hex << std::setw(2) << std::setfill('0')
                << static_cast<int>(ch) << std::dec;
        }
    }
    return out.str();
}

std::string percent_decode_query(const std::string& raw) {
    std::string out;
    out.reserve(raw.size());
    for (std::size_t i = 0; i < raw.size(); ++i) {
        if (raw[i] == '+') {
            out.push_back(' ');
        } else if (raw[i] == '%' && i + 2 < raw.size()) {
            const std::string hex = raw.substr(i + 1, 2);
            char* end = nullptr;
            const long val = std::strtol(hex.c_str(), &end, 16);
            if (end == hex.c_str() + 2 && val >= 0 && val <= 255) {
                out.push_back(static_cast<char>(val));
                i += 2;
            } else {
                out.push_back(raw[i]);
            }
        } else {
            out.push_back(raw[i]);
        }
    }
    return out;
}

std::string escape_field(const std::string& s) {
    std::string out;
    out.reserve(s.size());
    for (char c : s) {
        if (c == '\\') out += "\\\\";
        else if (c == '\t') out += "\\t";
        else if (c == '\n') out += "\\n";
        else if (c == '\r') out += "\\r";
        else out.push_back(c);
    }
    return out;
}

std::string unescape_field(const std::string& s) {
    std::string out;
    out.reserve(s.size());
    for (std::size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '\\' && i + 1 < s.size()) {
            const char n = s[++i];
            if (n == 't') out.push_back('\t');
            else if (n == 'n') out.push_back('\n');
            else if (n == 'r') out.push_back('\r');
            else out.push_back(n);
        } else {
            out.push_back(s[i]);
        }
    }
    return out;
}

std::vector<std::string> split_tabs(const std::string& line) {
    std::vector<std::string> parts;
    std::size_t start = 0;
    while (true) {
        const std::size_t pos = line.find('\t', start);
        if (pos == std::string::npos) {
            parts.push_back(unescape_field(line.substr(start)));
            break;
        }
        parts.push_back(unescape_field(line.substr(start, pos - start)));
        start = pos + 1;
    }
    return parts;
}

bool is_http_url(const std::string& url) {
    const std::string lower = url_utils::to_lower(url);
    return lower.rfind("http://", 0) == 0 || lower.rfind("https://", 0) == 0;
}

std::filesystem::path default_storage_dir() {
#ifdef _WIN32
    char* appdata = nullptr;
    std::size_t len = 0;
    if (_dupenv_s(&appdata, &len, "APPDATA") == 0 && appdata != nullptr) {
        std::filesystem::path p(appdata);
        std::free(appdata);
        return p / "Lunar";
    }
    return std::filesystem::temp_directory_path() / "Lunar";
#else
    if (const char* home = std::getenv("HOME")) {
        return std::filesystem::path(home) / ".lunar-windows";
    }
    return std::filesystem::temp_directory_path() / "lunar-windows";
#endif
}

const std::unordered_set<std::string>& tracking_params() {
    static const std::unordered_set<std::string> kParams = {
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
        "fbclid", "gclid", "mc_cid", "mc_eid", "ref_src"
    };
    return kParams;
}

} // namespace

std::string to_string(SearchEngine engine) {
    switch (engine) {
    case SearchEngine::DuckDuckGo: return "DuckDuckGo";
    case SearchEngine::Google: return "Google";
    case SearchEngine::Bing: return "Bing";
    case SearchEngine::Brave: return "Brave Search";
    case SearchEngine::Ecosia: return "Ecosia";
    }
    return "DuckDuckGo";
}

SearchEngine search_engine_from_string(const std::string& s) {
    if (s == "Google") return SearchEngine::Google;
    if (s == "Bing") return SearchEngine::Bing;
    if (s == "Brave Search") return SearchEngine::Brave;
    if (s == "Ecosia") return SearchEngine::Ecosia;
    return SearchEngine::DuckDuckGo;
}

std::string search_base_url(SearchEngine engine) {
    switch (engine) {
    case SearchEngine::DuckDuckGo: return "https://duckduckgo.com/?q=";
    case SearchEngine::Google: return "https://www.google.com/search?q=";
    case SearchEngine::Bing: return "https://www.bing.com/search?q=";
    case SearchEngine::Brave: return "https://search.brave.com/search?q=";
    case SearchEngine::Ecosia: return "https://www.ecosia.org/search?q=";
    }
    return "https://duckduckgo.com/?q=";
}

std::string to_string(TabLayout layout) {
    return layout == TabLayout::Horizontal ? "Horizontal" : "Vertical";
}

TabLayout tab_layout_from_string(const std::string& s) {
    return s == "Horizontal" ? TabLayout::Horizontal : TabLayout::Vertical;
}

std::string to_string(OperatingMode mode) {
    switch (mode) {
    case OperatingMode::Performance: return "Performance";
    case OperatingMode::Balanced: return "Balanced";
    case OperatingMode::Eco: return "Eco";
    case OperatingMode::Lite: return "Lite";
    case OperatingMode::LitePro: return "Lite Pro";
    }
    return "Balanced";
}

OperatingMode operating_mode_from_string(const std::string& s) {
    if (s == "Performance") return OperatingMode::Performance;
    if (s == "Eco") return OperatingMode::Eco;
    if (s == "Lite") return OperatingMode::Lite;
    if (s == "Lite Pro") return OperatingMode::LitePro;
    return OperatingMode::Balanced;
}

std::size_t max_resident_inactive_tabs(OperatingMode mode) {
    switch (mode) {
    case OperatingMode::Performance: return 8;
    case OperatingMode::Balanced: return 4;
    case OperatingMode::Eco: return 2;
    case OperatingMode::Lite: return 2;
    case OperatingMode::LitePro: return 1;
    }
    return 4;
}

bool is_lite_ui(OperatingMode mode) {
    return mode == OperatingMode::Lite || mode == OperatingMode::LitePro;
}

std::string to_string(AccountProvider provider) {
    switch (provider) {
    case AccountProvider::Google: return "Google";
    case AccountProvider::AppleID: return "Apple ID";
    case AccountProvider::ProtonMail: return "Proton Mail";
    }
    return "Google";
}

std::string provider_sign_in_url(AccountProvider provider) {
    switch (provider) {
    case AccountProvider::Google: return "https://accounts.google.com/";
    case AccountProvider::AppleID: return "https://account.apple.com/";
    case AccountProvider::ProtonMail: return "https://account.proton.me/";
    }
    return "https://accounts.google.com/";
}

std::string WebsiteShortcut::display_chord() const {
    return std::string("Ctrl+Alt+") + static_cast<char>(std::toupper(static_cast<unsigned char>(key)));
}

std::string Profile::initials() const {
    return url_utils::initials_for(display_name);
}

namespace url_utils {

std::string trim(const std::string& s) {
    std::size_t begin = 0;
    while (begin < s.size() && std::isspace(static_cast<unsigned char>(s[begin]))) ++begin;
    std::size_t end = s.size();
    while (end > begin && std::isspace(static_cast<unsigned char>(s[end - 1]))) --end;
    return s.substr(begin, end - begin);
}

std::string to_lower(const std::string& s) {
    std::string out = s;
    std::transform(out.begin(), out.end(), out.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return out;
}

std::string initials_for(const std::string& name) {
    std::istringstream iss(name);
    std::string word;
    std::string result;
    while (iss >> word && result.size() < 2) {
        result.push_back(static_cast<char>(std::toupper(static_cast<unsigned char>(word[0]))));
    }
    return result.empty() ? "L" : result;
}

std::string resolve_url(const std::string& raw, SearchEngine engine) {
    const std::string t = trim(raw);
    if (t.empty()) return "";
    if (is_http_url(t)) return t;
    if (t.find(' ') == std::string::npos && t.find('.') != std::string::npos) {
        return "https://" + t;
    }
    return search_base_url(engine) + percent_encode_query(t);
}

std::string strip_tracking_parameters(const std::string& url) {
    const std::size_t q_pos = url.find('?');
    if (q_pos == std::string::npos) return url;

    const std::size_t hash_pos = url.find('#', q_pos);
    const std::string base = url.substr(0, q_pos);
    const std::string query = (hash_pos == std::string::npos)
        ? url.substr(q_pos + 1)
        : url.substr(q_pos + 1, hash_pos - q_pos - 1);
    const std::string fragment = (hash_pos == std::string::npos) ? "" : url.substr(hash_pos);

    std::vector<std::string> kept;
    std::size_t start = 0;
    bool removed_any = false;
    while (start <= query.size()) {
        const std::size_t amp = query.find('&', start);
        const std::string pair = (amp == std::string::npos)
            ? query.substr(start)
            : query.substr(start, amp - start);
        if (!pair.empty()) {
            const std::size_t eq = pair.find('=');
            const std::string key = to_lower(eq == std::string::npos ? pair : pair.substr(0, eq));
            if (tracking_params().count(key) > 0) {
                removed_any = true;
            } else {
                kept.push_back(pair);
            }
        }
        if (amp == std::string::npos) break;
        start = amp + 1;
    }

    if (!removed_any) return url;
    if (kept.empty()) return base + fragment;

    std::string rebuilt = base + "?";
    for (std::size_t i = 0; i < kept.size(); ++i) {
        if (i > 0) rebuilt.push_back('&');
        rebuilt += kept[i];
    }
    return rebuilt + fragment;
}

std::string extract_host(const std::string& url) {
    const std::size_t scheme_end = url.find("://");
    const std::size_t start = (scheme_end == std::string::npos) ? 0 : scheme_end + 3;
    std::size_t end = url.find_first_of("/?#", start);
    if (end == std::string::npos) end = url.size();
    return to_lower(url.substr(start, end - start));
}

std::optional<std::string> extract_search_query(const std::string& url) {
    const std::string host = extract_host(url);
    const bool is_engine =
        host == "duckduckgo.com" || host == "www.duckduckgo.com" ||
        host == "google.com" || host == "www.google.com" ||
        host == "bing.com" || host == "www.bing.com" ||
        host == "search.brave.com" ||
        host == "ecosia.org" || host == "www.ecosia.org";
    if (!is_engine) return std::nullopt;

    const std::size_t q_pos = url.find('?');
    if (q_pos == std::string::npos) return std::nullopt;
    const std::size_t hash_pos = url.find('#', q_pos);
    const std::string query = (hash_pos == std::string::npos)
        ? url.substr(q_pos + 1)
        : url.substr(q_pos + 1, hash_pos - q_pos - 1);

    std::size_t start = 0;
    while (start <= query.size()) {
        const std::size_t amp = query.find('&', start);
        const std::string pair = (amp == std::string::npos)
            ? query.substr(start)
            : query.substr(start, amp - start);
        const std::size_t eq = pair.find('=');
        if (eq != std::string::npos && pair.substr(0, eq) == "q") {
            const std::string decoded = trim(percent_decode_query(pair.substr(eq + 1)));
            return decoded.empty() ? std::nullopt : std::optional<std::string>(decoded);
        }
        if (amp == std::string::npos) break;
        start = amp + 1;
    }
    return std::nullopt;
}

} // namespace url_utils

LunarStore::LunarStore(std::optional<std::filesystem::path> storage_dir) {
    const std::filesystem::path dir = storage_dir.value_or(default_storage_dir());
    std::error_code ec;
    std::filesystem::create_directories(dir, ec);
    state_file_ = dir / "state.txt";

    if (!load() || profiles_.empty()) {
        Profile p;
        p.id = "p1";
        p.display_name = "Lunar Profile";
        ensure_default_accounts(p);
        profiles_.push_back(std::move(p));
        active_profile_index_ = 0;
        next_id_ = 2;
    }
}

void LunarStore::ensure_default_accounts(Profile& profile) {
    const AccountProvider providers[] = {
        AccountProvider::Google,
        AccountProvider::AppleID,
        AccountProvider::ProtonMail
    };
    for (AccountProvider prov : providers) {
        const bool exists = std::any_of(profile.accounts.begin(), profile.accounts.end(),
                                        [prov](const AccountLink& a) { return a.provider == prov; });
        if (!exists) {
            profile.accounts.push_back(AccountLink{prov, "", false});
        }
    }
}

void LunarStore::set_tab_layout(TabLayout layout) {
    tab_layout_ = layout;
    save();
}

void LunarStore::set_search_engine(SearchEngine engine) {
    search_engine_ = engine;
    save();
}

void LunarStore::set_operating_mode(OperatingMode mode) {
    operating_mode_ = mode;
    save();
}

void LunarStore::set_download_directory(const std::string& path) {
    download_directory_ = url_utils::trim(path);
    save();
}

std::vector<ExtensionEntry> LunarStore::pinned_extensions() const {
    std::vector<ExtensionEntry> out;
    for (const auto& ext : extensions_) {
        if (ext.is_enabled && ext.is_pinned) out.push_back(ext);
    }
    return out;
}

void LunarStore::add_extension(const std::string& name, const std::string& path,
                               const std::string& version, bool is_pinned,
                               const std::vector<std::string>& unsupported_permissions) {
    const std::string clean_name = url_utils::trim(name);
    const std::string clean_path = url_utils::trim(path);
    if (clean_name.empty() || clean_path.empty()) return;
    extensions_.push_back(ExtensionEntry{
        clean_name,
        url_utils::trim(version),
        clean_path,
        true,
        is_pinned,
        unsupported_permissions
    });
    save();
}

bool LunarStore::add_validated_extension(const std::filesystem::path& dir, std::string& status_out) {
    const auto v = extensions::validate_extension_dir(dir);
    if (!v.ok) {
        status_out = v.error;
        return false;
    }
    const std::string norm = std::filesystem::weakly_canonical(dir).string();
    for (const auto& existing : extensions_) {
        if (existing.path == norm) {
            status_out = "Extension already added.";
            return false;
        }
    }
    add_extension(v.name, norm, v.version, false, v.unsupported_permissions);
    status_out = v.unsupported_permissions.empty()
        ? ("Loaded " + v.name + ".")
        : ("Loaded " + v.name + " (partial: " + std::to_string(v.unsupported_permissions.size()) + " unsupported permissions).");
    return true;
}

bool LunarStore::toggle_extension(std::size_t index) {
    if (index >= extensions_.size()) return false;
    extensions_[index].is_enabled = !extensions_[index].is_enabled;
    save();
    return true;
}

bool LunarStore::set_extension_pinned(std::size_t index, bool pinned) {
    if (index >= extensions_.size()) return false;
    extensions_[index].is_pinned = pinned;
    save();
    return true;
}

bool LunarStore::remove_extension(std::size_t index) {
    if (index >= extensions_.size()) return false;
    extensions_.erase(extensions_.begin() + static_cast<std::ptrdiff_t>(index));
    save();
    return true;
}

Profile& LunarStore::create_profile(const std::string& display_name, const std::string& email) {
    Profile p;
    p.id = "p" + std::to_string(next_id_++);
    const std::string trimmed = url_utils::trim(display_name);
    p.display_name = trimmed.empty() ? ("Profile " + std::to_string(profiles_.size() + 1)) : trimmed;
    p.email = url_utils::trim(email);
    ensure_default_accounts(p);
    profiles_.push_back(std::move(p));
    active_profile_index_ = profiles_.size() - 1;
    save();
    return profiles_.back();
}

bool LunarStore::select_profile(std::size_t index) {
    if (index >= profiles_.size()) return false;
    active_profile_index_ = index;
    save();
    return true;
}

bool LunarStore::delete_profile(std::size_t index) {
    if (profiles_.size() <= 1 || index >= profiles_.size()) return false;
    profiles_.erase(profiles_.begin() + static_cast<std::ptrdiff_t>(index));
    if (active_profile_index_ >= profiles_.size()) {
        active_profile_index_ = profiles_.size() - 1;
    }
    save();
    return true;
}

void LunarStore::update_active_profile(const std::string& display_name, const std::string& email) {
    Profile& p = active_profile_mut();
    const std::string trimmed = url_utils::trim(display_name);
    p.display_name = trimmed.empty() ? "Lunar Profile" : trimmed;
    p.email = url_utils::trim(email);
    save();
}

void LunarStore::link_account(AccountProvider provider, const std::string& label) {
    Profile& p = active_profile_mut();
    ensure_default_accounts(p);
    for (auto& a : p.accounts) {
        if (a.provider == provider) {
            a.is_linked = true;
            a.label = url_utils::trim(label);
            save();
            return;
        }
    }
}

void LunarStore::unlink_account(AccountProvider provider) {
    Profile& p = active_profile_mut();
    for (auto& a : p.accounts) {
        if (a.provider == provider) {
            a.is_linked = false;
            a.label.clear();
            save();
            return;
        }
    }
}

const AccountLink* LunarStore::find_account(AccountProvider provider) const {
    const auto& accts = active_profile().accounts;
    for (const auto& a : accts) {
        if (a.provider == provider) return &a;
    }
    return nullptr;
}

void LunarStore::record_visit(const std::string& url, const std::string& title, bool is_stealth) {
    if (is_stealth) return;
    const std::string clean = url_utils::trim(url);
    if (!is_http_url(clean)) return;

    Profile& p = active_profile_mut();
    const auto query = url_utils::extract_search_query(clean).value_or("");
    const std::string clean_title = url_utils::trim(title).empty()
        ? (query.empty() ? url_utils::extract_host(clean) : query)
        : url_utils::trim(title);

    auto it = std::find_if(p.history.begin(), p.history.end(),
                           [&clean](const HistoryEntry& e) { return e.url == clean; });
    if (it != p.history.end()) {
        HistoryEntry entry = *it;
        p.history.erase(it);
        entry.visit_count += 1;
        entry.title = clean_title;
        if (!query.empty()) entry.search_query = query;
        p.history.insert(p.history.begin(), std::move(entry));
    } else {
        p.history.insert(p.history.begin(), HistoryEntry{clean_title, clean, query, 1});
        if (p.history.size() > kMaxHistoryEntries) {
            p.history.resize(kMaxHistoryEntries);
        }
    }
    save();
}

void LunarStore::remove_history_at(std::size_t index) {
    auto& h = active_profile_mut().history;
    if (index >= h.size()) return;
    h.erase(h.begin() + static_cast<std::ptrdiff_t>(index));
    save();
}

void LunarStore::clear_history() {
    active_profile_mut().history.clear();
    save();
}

BookmarkList& LunarStore::create_bookmark_list(const std::string& name) {
    auto& lists = active_profile_mut().bookmark_lists;
    const std::string trimmed = url_utils::trim(name);
    lists.push_back(BookmarkList{trimmed.empty() ? ("List " + std::to_string(lists.size() + 1)) : trimmed, {}});
    save();
    return lists.back();
}

bool LunarStore::delete_bookmark_list(std::size_t list_index) {
    auto& lists = active_profile_mut().bookmark_lists;
    if (list_index >= lists.size()) return false;
    lists.erase(lists.begin() + static_cast<std::ptrdiff_t>(list_index));
    save();
    return true;
}

bool LunarStore::add_to_bookmark_list(std::size_t list_index, const std::string& url, const std::string& title) {
    const std::string clean = url_utils::trim(url);
    if (!is_http_url(clean)) return false;
    auto& lists = active_profile_mut().bookmark_lists;
    if (list_index >= lists.size()) return false;

    auto& items = lists[list_index].items;
    const bool exists = std::any_of(items.begin(), items.end(),
                                    [&clean](const BookmarkEntry& b) { return b.url == clean; });
    if (exists) return true;

    const std::string label = url_utils::trim(title).empty() ? url_utils::extract_host(clean) : url_utils::trim(title);
    items.insert(items.begin(), BookmarkEntry{label, clean, false});
    save();
    return true;
}

bool LunarStore::remove_from_bookmark_list(std::size_t list_index, std::size_t item_index) {
    auto& lists = active_profile_mut().bookmark_lists;
    if (list_index >= lists.size()) return false;
    auto& items = lists[list_index].items;
    if (item_index >= items.size()) return false;
    items.erase(items.begin() + static_cast<std::ptrdiff_t>(item_index));
    save();
    return true;
}

bool LunarStore::toggle_star(const std::string& url, const std::string& title) {
    const std::string clean = url_utils::trim(url);
    if (!is_http_url(clean)) return false;
    auto& bookmarks = active_profile_mut().bookmarks;

    auto it = std::find_if(bookmarks.begin(), bookmarks.end(),
                           [&clean](const BookmarkEntry& b) { return b.url == clean; });
    if (it != bookmarks.end()) {
        it->is_starred = !it->is_starred;
        const bool now_starred = it->is_starred;
        save();
        return now_starred;
    }

    const std::string label = url_utils::trim(title).empty() ? url_utils::extract_host(clean) : url_utils::trim(title);
    bookmarks.insert(bookmarks.begin(), BookmarkEntry{label, clean, true});
    if (bookmarks.size() > kMaxBookmarks) {
        bookmarks.resize(kMaxBookmarks);
    }
    save();
    return true;
}

bool LunarStore::is_starred(const std::string& url) const {
    const std::string clean = url_utils::trim(url);
    const auto& bookmarks = active_profile().bookmarks;
    return std::any_of(bookmarks.begin(), bookmarks.end(),
                       [&clean](const BookmarkEntry& b) { return b.url == clean && b.is_starred; });
}

std::vector<BookmarkEntry> LunarStore::starred_websites() const {
    std::vector<BookmarkEntry> out;
    for (const auto& b : active_profile().bookmarks) {
        if (b.is_starred) out.push_back(b);
    }
    return out;
}

bool LunarStore::add_shortcut(const std::string& title, const std::string& url, char key) {
    const std::string clean = url_utils::trim(url);
    if (!is_http_url(clean) || !std::isalnum(static_cast<unsigned char>(key))) return false;
    const char lower = static_cast<char>(std::tolower(static_cast<unsigned char>(key)));
    auto& shortcuts = active_profile_mut().shortcuts;
    shortcuts.erase(std::remove_if(shortcuts.begin(), shortcuts.end(),
                                   [lower](const WebsiteShortcut& s) { return s.key == lower; }),
                    shortcuts.end());
    const std::string label = url_utils::trim(title).empty() ? url_utils::extract_host(clean) : url_utils::trim(title);
    shortcuts.push_back(WebsiteShortcut{label, clean, lower});
    save();
    return true;
}

bool LunarStore::remove_shortcut(char key) {
    const char lower = static_cast<char>(std::tolower(static_cast<unsigned char>(key)));
    auto& shortcuts = active_profile_mut().shortcuts;
    const std::size_t before = shortcuts.size();
    shortcuts.erase(std::remove_if(shortcuts.begin(), shortcuts.end(),
                                   [lower](const WebsiteShortcut& s) { return s.key == lower; }),
                    shortcuts.end());
    if (shortcuts.size() == before) return false;
    save();
    return true;
}

const WebsiteShortcut* LunarStore::find_shortcut(char key) const {
    const char lower = static_cast<char>(std::tolower(static_cast<unsigned char>(key)));
    for (const auto& s : active_profile().shortcuts) {
        if (s.key == lower) return &s;
    }
    return nullptr;
}

std::vector<AddressSuggestion> LunarStore::address_suggestions(const std::string& query, std::size_t limit) const {
    const std::string q = url_utils::to_lower(url_utils::trim(query));
    std::unordered_map<std::string, AddressSuggestion> by_url;

    auto consider = [&](const std::string& title, const std::string& url,
                        int base_score, const std::string& subtitle, const std::string& search_q) {
        const std::string host = url_utils::extract_host(url);
        const std::string t_low = url_utils::to_lower(title);
        const std::string u_low = url_utils::to_lower(url);
        const std::string s_low = url_utils::to_lower(search_q);
        int score = base_score;
        if (!q.empty()) {
            if (u_low.rfind(q, 0) == 0 || host.rfind(q, 0) == 0) score += 120;
            else if (t_low.rfind(q, 0) == 0 || s_low.rfind(q, 0) == 0) score += 100;
            else if (t_low.find(q) != std::string::npos || u_low.find(q) != std::string::npos || s_low.find(q) != std::string::npos) score += 60;
            else return;
        }
        auto it = by_url.find(url);
        if (it != by_url.end() && it->second.score >= score) return;
        by_url[url] = AddressSuggestion{title, url, subtitle, score};
    };

    const Profile& p = active_profile();
    for (const auto& h : p.history) {
        const std::string host = url_utils::extract_host(h.url);
        consider(h.title, h.url, 20 + static_cast<int>(std::min<std::uint32_t>(h.visit_count * 4, 40)),
                 h.search_query.empty() ? host : ("Search · " + host), h.search_query);
    }
    for (const auto& b : p.bookmarks) {
        if (!b.is_starred) continue;
        consider(b.title, b.url, 50, "Starred · " + url_utils::extract_host(b.url), "");
    }
    for (const auto& list : p.bookmark_lists) {
        for (const auto& b : list.items) {
            consider(b.title, b.url, 42, list.name + " · " + url_utils::extract_host(b.url), "");
        }
    }

    std::vector<AddressSuggestion> results;
    results.reserve(by_url.size());
    for (auto& kv : by_url) results.push_back(std::move(kv.second));
    std::sort(results.begin(), results.end(), [](const AddressSuggestion& a, const AddressSuggestion& b) {
        return a.score != b.score ? a.score > b.score : a.title < b.title;
    });
    if (results.size() > limit) results.resize(limit);
    return results;
}

bool LunarStore::save() const {
    std::ofstream out(state_file_, std::ios::trunc);
    if (!out.is_open()) return false;

    out << "META\t" << active_profile_index_
        << "\t" << to_string(tab_layout_)
        << "\t" << to_string(search_engine_)
        << "\t" << next_id_
        << "\t" << to_string(operating_mode_)
        << "\t" << escape_field(download_directory_) << "\n";

    for (const auto& ext : extensions_) {
        std::string perms;
        for (std::size_t i = 0; i < ext.unsupported_permissions.size(); ++i) {
            if (i > 0) perms.push_back(',');
            perms += ext.unsupported_permissions[i];
        }
        out << "EXT\t" << escape_field(ext.name)
            << "\t" << escape_field(ext.path)
            << "\t" << (ext.is_enabled ? "1" : "0")
            << "\t" << escape_field(ext.version)
            << "\t" << (ext.is_pinned ? "1" : "0")
            << "\t" << escape_field(perms) << "\n";
    }

    for (const auto& p : profiles_) {
        out << "PROFILE\t" << escape_field(p.id)
            << "\t" << escape_field(p.display_name)
            << "\t" << escape_field(p.email) << "\n";
        for (const auto& a : p.accounts) {
            out << "ACCT\t" << to_string(a.provider)
                << "\t" << (a.is_linked ? "1" : "0")
                << "\t" << escape_field(a.label) << "\n";
        }
        for (const auto& h : p.history) {
            out << "HIST\t" << escape_field(h.title)
                << "\t" << escape_field(h.url)
                << "\t" << escape_field(h.search_query)
                << "\t" << h.visit_count << "\n";
        }
        for (const auto& b : p.bookmarks) {
            out << "BOOK\t" << escape_field(b.title)
                << "\t" << escape_field(b.url)
                << "\t" << (b.is_starred ? "1" : "0") << "\n";
        }
        for (const auto& list : p.bookmark_lists) {
            out << "LIST\t" << escape_field(list.name) << "\n";
            for (const auto& b : list.items) {
                out << "LITEM\t" << escape_field(b.title)
                    << "\t" << escape_field(b.url) << "\n";
            }
        }
        for (const auto& s : p.shortcuts) {
            out << "SHORT\t" << escape_field(s.title)
                << "\t" << escape_field(s.url)
                << "\t" << s.key << "\n";
        }
    }
    return true;
}

bool LunarStore::load() {
    std::ifstream in(state_file_);
    if (!in.is_open()) return false;

    profiles_.clear();
    extensions_.clear();
    std::string line;
    while (std::getline(in, line)) {
        if (line.empty()) continue;
        const auto f = split_tabs(line);
        if (f.empty()) continue;

        if (f[0] == "META" && f.size() >= 5) {
            active_profile_index_ = static_cast<std::size_t>(std::strtoull(f[1].c_str(), nullptr, 10));
            tab_layout_ = tab_layout_from_string(f[2]);
            search_engine_ = search_engine_from_string(f[3]);
            next_id_ = static_cast<std::uint64_t>(std::strtoull(f[4].c_str(), nullptr, 10));
            if (f.size() >= 6) operating_mode_ = operating_mode_from_string(f[5]);
            if (f.size() >= 7) download_directory_ = f[6];
        } else if (f[0] == "EXT" && f.size() >= 4) {
            ExtensionEntry ext;
            ext.name = f[1];
            ext.path = f[2];
            ext.is_enabled = (f[3] == "1");
            if (f.size() >= 5) ext.version = f[4];
            if (f.size() >= 6) ext.is_pinned = (f[5] == "1");
            if (f.size() >= 7 && !f[6].empty()) {
                std::size_t pos = 0;
                while (pos <= f[6].size()) {
                    const auto comma = f[6].find(',', pos);
                    const std::string item = (comma == std::string::npos) ? f[6].substr(pos) : f[6].substr(pos, comma - pos);
                    if (!item.empty()) ext.unsupported_permissions.push_back(item);
                    if (comma == std::string::npos) break;
                    pos = comma + 1;
                }
            }
            extensions_.push_back(std::move(ext));
        } else if (f[0] == "PROFILE" && f.size() >= 4) {
            Profile p;
            p.id = f[1];
            p.display_name = f[2];
            p.email = f[3];
            ensure_default_accounts(p);
            profiles_.push_back(std::move(p));
        } else if (!profiles_.empty()) {
            Profile& cur = profiles_.back();
            if (f[0] == "ACCT" && f.size() >= 4) {
                AccountProvider prov = AccountProvider::Google;
                if (f[1] == "Apple ID") prov = AccountProvider::AppleID;
                else if (f[1] == "Proton Mail") prov = AccountProvider::ProtonMail;
                for (auto& a : cur.accounts) {
                    if (a.provider == prov) {
                        a.is_linked = (f[2] == "1");
                        a.label = f[3];
                    }
                }
            } else if (f[0] == "HIST" && f.size() >= 5) {
                cur.history.push_back(HistoryEntry{
                    f[1], f[2], f[3], static_cast<std::uint32_t>(std::strtoul(f[4].c_str(), nullptr, 10))
                });
            } else if (f[0] == "BOOK" && f.size() >= 4) {
                cur.bookmarks.push_back(BookmarkEntry{f[1], f[2], f[3] == "1"});
            } else if (f[0] == "LIST" && f.size() >= 2) {
                cur.bookmark_lists.push_back(BookmarkList{f[1], {}});
            } else if (f[0] == "LITEM" && f.size() >= 3 && !cur.bookmark_lists.empty()) {
                cur.bookmark_lists.back().items.push_back(BookmarkEntry{f[1], f[2], false});
            } else if (f[0] == "SHORT" && f.size() >= 4 && !f[3].empty()) {
                cur.shortcuts.push_back(WebsiteShortcut{f[1], f[2], f[3][0]});
            }
        }
    }

    if (active_profile_index_ >= profiles_.size()) {
        active_profile_index_ = 0;
    }
    return !profiles_.empty();
}

namespace ad_blocker {

const std::vector<std::string>& blocked_domains() {
    static const std::vector<std::string> kDomains = {
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "google-analytics.com", "googletagmanager.com", "googletagservices.com",
        "adservice.google.com", "pagead2.googlesyndication.com",
        "adnxs.com", "adsrvr.org", "advertising.com", "adform.net", "adroll.com",
        "amazon-adsystem.com", "criteo.com", "criteo.net", "exoclick.com",
        "indexww.com", "lijit.com", "media.net", "mgid.com", "moatads.com",
        "outbrain.com", "pubmatic.com", "quantserve.com", "rubiconproject.com",
        "revcontent.com", "sharethrough.com", "smartadserver.com", "taboola.com",
        "tapad.com", "teads.tv", "yieldmo.com", "zedo.com", "33across.com",
        "casalemedia.com", "openx.net", "popads.net", "popcash.net",
        "propellerads.com", "adsterra.com", "highperformanceformat.com",
        "trafficjunky.net", "connect.facebook.net", "pixel.facebook.com",
        "ads-twitter.com", "analytics.twitter.com", "snap.licdn.com",
        "px.ads.linkedin.com", "analytics.tiktok.com", "sc-static.net",
        "ct.pinterest.com", "bat.bing.com", "scorecardresearch.com",
        "hotjar.com", "mixpanel.com", "segment.io", "segment.com",
        "amplitude.com", "fullstory.com", "mouseflow.com", "clarity.ms",
        "newrelic.com", "nr-data.net", "bugsnag.com", "chartbeat.com",
        "chartbeat.net", "omtrdc.net", "demdex.net", "krxd.net",
        "bluekai.com", "mathtag.com", "eyeota.net", "branch.io",
        "adjust.com", "appsflyer.com", "onesignal.com"
    };
    return kDomains;
}

const std::vector<std::string>& cosmetic_selectors() {
    static const std::vector<std::string> kSelectors = {
        "ins.adsbygoogle", ".adsbygoogle", "[id^=\"google_ads_iframe\"]",
        "[id^=\"div-gpt-ad\"]", "[data-ad-slot]", "[data-ad-client]",
        "[data-testid=\"ad-slot\"]", ".ad-banner", ".ad-container",
        ".ad-wrapper", ".ad-unit", ".advert-slot", ".advertisement",
        ".sponsored-content", ".taboola-widget", ".outbrain-widget",
        "#masthead-ad", "#player-ads", "ytd-ad-slot-renderer",
        "ytd-banner-promo-renderer", "ytd-in-feed-ad-layout-renderer",
        "ytd-display-ad-renderer", "ytd-promoted-sparkles-web-renderer",
        "ytd-statement-banner-renderer"
    };
    return kSelectors;
}

std::string cosmetic_css() {
    std::string css;
    const auto& sels = cosmetic_selectors();
    for (std::size_t i = 0; i < sels.size(); ++i) {
        if (i > 0) css += ", ";
        css += sels[i];
    }
    css += " { display: none !important; visibility: hidden !important; }";
    return css;
}

bool is_blocked_url(const std::string& url) {
    const std::string host = url_utils::to_lower(url_utils::extract_host(url));
    if (host.empty()) {
        return false;
    }
    for (const auto& domain : blocked_domains()) {
        if (host == domain) {
            return true;
        }
        if (host.size() > domain.size() + 1 &&
            host.compare(host.size() - domain.size() - 1, domain.size() + 1, "." + domain) == 0) {
            return true;
        }
    }
    const std::string lower = url_utils::to_lower(url);
    return lower.find("/pagead") != std::string::npos ||
           lower.find("/adserver") != std::string::npos ||
           lower.find("/popunder") != std::string::npos ||
           lower.find("/adsbygoogle") != std::string::npos;
}

} // namespace ad_blocker

namespace extensions {

const std::vector<std::string>& supported_permissions() {
    static const std::vector<std::string> kPerms = {
        "activeTab", "alarms", "clipboardWrite", "contextMenus", "cookies",
        "declarativeNetRequest", "declarativeNetRequestFeedback",
        "declarativeNetRequestWithHostAccess", "menus", "nativeMessaging",
        "scripting", "storage", "tabs", "unlimitedStorage", "webNavigation", "webRequest"
    };
    return kPerms;
}

namespace {
std::optional<std::string> extract_json_string_field(const std::string& json, const std::string& key) {
    const std::string needle = "\"" + key + "\"";
    const auto kpos = json.find(needle);
    if (kpos == std::string::npos) return std::nullopt;
    const auto colon = json.find(':', kpos + needle.size());
    if (colon == std::string::npos) return std::nullopt;
    const auto q1 = json.find('"', colon + 1);
    if (q1 == std::string::npos) return std::nullopt;
    std::string out;
    for (std::size_t i = q1 + 1; i < json.size(); ++i) {
        if (json[i] == '\\' && i + 1 < json.size()) {
            out.push_back(json[++i]);
        } else if (json[i] == '"') {
            return out;
        } else {
            out.push_back(json[i]);
        }
    }
    return std::nullopt;
}

std::vector<std::string> extract_json_string_array(const std::string& json, const std::string& key) {
    std::vector<std::string> out;
    const std::string needle = "\"" + key + "\"";
    const auto kpos = json.find(needle);
    if (kpos == std::string::npos) return out;
    const auto open = json.find('[', kpos + needle.size());
    const auto close = (open == std::string::npos) ? std::string::npos : json.find(']', open + 1);
    if (open == std::string::npos || close == std::string::npos) return out;
    std::size_t i = open + 1;
    while (i < close) {
        const auto q1 = json.find('"', i);
        if (q1 == std::string::npos || q1 >= close) break;
        const auto q2 = json.find('"', q1 + 1);
        if (q2 == std::string::npos || q2 >= close) break;
        out.push_back(json.substr(q1 + 1, q2 - q1 - 1));
        i = q2 + 1;
    }
    return out;
}
} // namespace

ExtensionValidation validate_extension_dir(const std::filesystem::path& dir) {
    std::error_code ec;
    if (!std::filesystem::exists(dir, ec) || !std::filesystem::is_directory(dir, ec)) {
        return {false, "", "", {}, "Select an unpacked extension folder containing manifest.json."};
    }
    const auto manifest_path = dir / "manifest.json";
    if (!std::filesystem::exists(manifest_path, ec)) {
        return {false, "", "", {}, "No manifest.json found in selected folder."};
    }
    std::ifstream in(manifest_path);
    if (!in.is_open()) {
        return {false, "", "", {}, "Could not read manifest.json."};
    }
    const std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    if (text.find('{') == std::string::npos) {
        return {false, "", "", {}, "manifest.json is invalid."};
    }
    std::string name = extract_json_string_field(text, "name").value_or("");
    std::string version = extract_json_string_field(text, "version").value_or("");
    if (name.empty()) name = dir.filename().string();

    const auto& supported = supported_permissions();
    std::vector<std::string> unsupported;
    for (const auto& perm : extract_json_string_array(text, "permissions")) {
        if (perm.find("://") != std::string::npos || perm == "<all_urls>") continue;
        if (std::find(supported.begin(), supported.end(), perm) == supported.end()) {
            unsupported.push_back(perm);
        }
    }
    return {true, name, version, std::move(unsupported), ""};
}

} // namespace extensions

TabEntry& TabSession::open_tab(const std::string& url, bool is_stealth) {
    TabEntry t;
    t.id = "tab-" + std::to_string(next_tab_id_++);
    t.url = url.empty() ? "about:newtab" : url;
    t.title = (t.url == "about:newtab" || t.url == "about:blank") ? "New Tab" : url_utils::extract_host(t.url);
    t.workspace = active_workspace_;
    t.is_stealth = is_stealth;
    tabs_.push_back(std::move(t));
    active_tab_id_ = tabs_.back().id;
    return tabs_.back();
}

bool TabSession::close_tab(const std::string& id) {
    auto it = std::find_if(tabs_.begin(), tabs_.end(), [&id](const TabEntry& t) { return t.id == id; });
    if (it == tabs_.end()) return false;
    const bool was_active = (active_tab_id_ == id);
    const std::size_t idx = static_cast<std::size_t>(std::distance(tabs_.begin(), it));
    tabs_.erase(it);
    if (was_active) {
        active_tab_id_ = tabs_.empty() ? "" : tabs_[std::min(idx, tabs_.size() - 1)].id;
    }
    return true;
}

bool TabSession::select_tab(const std::string& id) {
    if (!find_tab(id)) return false;
    active_tab_id_ = id;
    return true;
}

void TabSession::set_error(const std::string& id, const std::string& message) {
    if (auto* t = find_tab(id)) t->navigation_error = message;
}

void TabSession::clear_error(const std::string& id) {
    if (auto* t = find_tab(id)) t->navigation_error.reset();
}

const TabEntry* TabSession::active_tab() const {
    for (const auto& t : tabs_) {
        if (t.id == active_tab_id_) return &t;
    }
    return nullptr;
}

TabEntry* TabSession::find_tab(const std::string& id) {
    for (auto& t : tabs_) {
        if (t.id == id) return &t;
    }
    return nullptr;
}

bool TabSession::create_workspace(const std::string& name) {
    const std::string clean = url_utils::trim(name);
    if (clean.empty()) return false;
    if (std::find(workspaces_.begin(), workspaces_.end(), clean) != workspaces_.end()) return false;
    workspaces_.push_back(clean);
    active_workspace_ = clean;
    return true;
}

bool TabSession::select_workspace(const std::string& name) {
    if (std::find(workspaces_.begin(), workspaces_.end(), name) == workspaces_.end()) return false;
    active_workspace_ = name;
    return true;
}

bool TabSession::delete_workspace(const std::string& name) {
    if (workspaces_.size() <= 1 || name == "Main") return false;
    auto it = std::find(workspaces_.begin(), workspaces_.end(), name);
    if (it == workspaces_.end()) return false;
    workspaces_.erase(it);
    if (active_workspace_ == name) active_workspace_ = workspaces_.front();
    return true;
}

namespace updater {

namespace {
bool has_executable_on_path(const std::string& name) {
    const char* path_env = std::getenv("PATH");
    if (!path_env) {
        return false;
    }
#ifdef _WIN32
    constexpr char kSep = ';';
    const std::string exe_name = name + ".exe";
#else
    constexpr char kSep = ':';
    const std::string exe_name = name;
#endif
    std::string_view sv(path_env);
    std::size_t start = 0;
    while (start <= sv.size()) {
        const std::size_t end = sv.find(kSep, start);
        const std::string_view dir = (end == std::string_view::npos) ? sv.substr(start) : sv.substr(start, end - start);
        if (!dir.empty()) {
            std::error_code ec;
            const auto candidate = std::filesystem::path(dir) / exe_name;
            if (std::filesystem::exists(candidate, ec) && !std::filesystem::is_directory(candidate, ec)) {
                return true;
            }
        }
        if (end == std::string_view::npos) {
            break;
        }
        start = end + 1;
    }
    return false;
}
} // namespace

std::vector<int> normalize_version(const std::string& raw) {
    std::string s = url_utils::trim(raw);
    if (!s.empty() && (s[0] == 'v' || s[0] == 'V')) {
        s.erase(s.begin());
    }
    const auto dash = s.find('-');
    if (dash != std::string::npos) {
        s.resize(dash);
    }
    std::vector<int> parts;
    std::size_t start = 0;
    while (start <= s.size()) {
        const auto dot = s.find('.', start);
        const std::string token = (dot == std::string::npos) ? s.substr(start) : s.substr(start, dot - start);
        int val = 0;
        for (char c : token) {
            if (c >= '0' && c <= '9') {
                val = val * 10 + (c - '0');
            } else {
                break;
            }
        }
        parts.push_back(val);
        if (dot == std::string::npos) {
            break;
        }
        start = dot + 1;
    }
    return parts;
}

bool is_newer_version(const std::string& remote, const std::string& local) {
    const auto r = normalize_version(remote);
    const auto l = normalize_version(local);
    const std::size_t n = std::max(r.size(), l.size());
    for (std::size_t i = 0; i < n; ++i) {
        const int rv = i < r.size() ? r[i] : 0;
        const int lv = i < l.size() ? l[i] : 0;
        if (rv != lv) {
            return rv > lv;
        }
    }
    return false;
}

std::vector<std::string> missing_dependencies() {
    std::vector<std::string> missing;
    if (!has_executable_on_path("git")) {
        missing.emplace_back("git");
    }
    if (!has_executable_on_path("cmake")) {
        missing.emplace_back("cmake");
    }
    return missing;
}

std::string missing_dependency_message(const std::vector<std::string>& missing) {
    if (missing.empty()) {
        return "";
    }
    std::string msg = "Install these to update Lunar: ";
    for (std::size_t i = 0; i < missing.size(); ++i) {
        if (i > 0) {
            msg += ", ";
        }
        msg += missing[i];
    }
    return msg;
}

std::string source_update_script(const std::string& tag, const std::string& target_exe_path) {
    std::string script;
    script += "git clone --depth 1 --branch " + tag + " " + kRepoURL + " lunar-update-src && ";
    script += "cmake -S lunar-update-src/Windows -B lunar-update-build -DCMAKE_BUILD_TYPE=Release && ";
    script += "cmake --build lunar-update-build --config Release && ";
    script += "move /Y lunar-update-build\\Release\\LunarWindows.exe \"" + target_exe_path + "\" && ";
    script += "start \"\" \"" + target_exe_path + "\"";
    return script;
}

} // namespace updater

} // namespace lunar
