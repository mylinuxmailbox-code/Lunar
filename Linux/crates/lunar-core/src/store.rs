use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

use crate::extensions::validate_extension_dir;
use crate::navigation::{extract_host, extract_search_query, initials_for, is_http_url};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SearchEngine {
    DuckDuckGo,
    Google,
    Bing,
    Brave,
    Ecosia,
}

impl SearchEngine {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::DuckDuckGo => "DuckDuckGo",
            Self::Google => "Google",
            Self::Bing => "Bing",
            Self::Brave => "Brave Search",
            Self::Ecosia => "Ecosia",
        }
    }

    pub fn from_str(s: &str) -> Self {
        match s {
            "Google" => Self::Google,
            "Bing" => Self::Bing,
            "Brave Search" => Self::Brave,
            "Ecosia" => Self::Ecosia,
            _ => Self::DuckDuckGo,
        }
    }

    pub fn base_search_url(self) -> &'static str {
        match self {
            Self::DuckDuckGo => "https://duckduckgo.com/?q=",
            Self::Google => "https://www.google.com/search?q=",
            Self::Bing => "https://www.bing.com/search?q=",
            Self::Brave => "https://search.brave.com/search?q=",
            Self::Ecosia => "https://www.ecosia.org/search?q=",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TabLayout {
    Vertical,
    Horizontal,
}

impl TabLayout {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Vertical => "Vertical",
            Self::Horizontal => "Horizontal",
        }
    }

    pub fn from_str(s: &str) -> Self {
        if s == "Horizontal" {
            Self::Horizontal
        } else {
            Self::Vertical
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OperatingMode {
    Performance,
    Balanced,
    Eco,
    Lite,
    LitePro,
}

impl OperatingMode {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Performance => "Performance",
            Self::Balanced => "Balanced",
            Self::Eco => "Eco",
            Self::Lite => "Lite",
            Self::LitePro => "Lite Pro",
        }
    }

    pub fn from_str(s: &str) -> Self {
        match s {
            "Performance" => Self::Performance,
            "Eco" => Self::Eco,
            "Lite" => Self::Lite,
            "Lite Pro" => Self::LitePro,
            _ => Self::Balanced,
        }
    }

    pub fn max_resident_inactive_tabs(self) -> usize {
        match self {
            Self::Performance => 8,
            Self::Balanced => 4,
            Self::Eco => 2,
            Self::Lite => 2,
            Self::LitePro => 1,
        }
    }

    pub fn is_lite_ui(self) -> bool {
        matches!(self, Self::Lite | Self::LitePro)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AccountProvider {
    Google,
    AppleID,
    ProtonMail,
}

impl AccountProvider {
    pub const ALL: [AccountProvider; 3] = [Self::Google, Self::AppleID, Self::ProtonMail];

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Google => "Google",
            Self::AppleID => "Apple ID",
            Self::ProtonMail => "Proton Mail",
        }
    }

    pub fn from_str(s: &str) -> Self {
        match s {
            "Apple ID" => Self::AppleID,
            "Proton Mail" => Self::ProtonMail,
            _ => Self::Google,
        }
    }

    pub fn sign_in_url(self) -> &'static str {
        match self {
            Self::Google => "https://accounts.google.com/",
            Self::AppleID => "https://account.apple.com/",
            Self::ProtonMail => "https://account.proton.me/",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountLink {
    pub provider: AccountProvider,
    pub label: String,
    pub is_linked: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HistoryEntry {
    pub title: String,
    pub url: String,
    pub search_query: String,
    pub visit_count: u32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BookmarkEntry {
    pub title: String,
    pub url: String,
    pub is_starred: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BookmarkList {
    pub name: String,
    pub items: Vec<BookmarkEntry>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WebsiteShortcut {
    pub title: String,
    pub url: String,
    pub key: char,
}

impl WebsiteShortcut {
    pub fn display_chord(&self) -> String {
        format!("Ctrl+Alt+{}", self.key.to_ascii_uppercase())
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExtensionEntry {
    pub name: String,
    pub version: String,
    pub path: String,
    pub is_enabled: bool,
    pub is_pinned: bool,
    pub unsupported_permissions: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Profile {
    pub id: String,
    pub display_name: String,
    pub email: String,
    pub accounts: Vec<AccountLink>,
    pub history: Vec<HistoryEntry>,
    pub bookmarks: Vec<BookmarkEntry>,
    pub bookmark_lists: Vec<BookmarkList>,
    pub shortcuts: Vec<WebsiteShortcut>,
}

impl Profile {
    pub fn initials(&self) -> String {
        initials_for(&self.display_name)
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AddressSuggestion {
    pub title: String,
    pub url: String,
    pub subtitle: String,
    pub score: i32,
}

pub struct LunarStore {
    profiles: Vec<Profile>,
    active_profile_index: usize,
    tab_layout: TabLayout,
    search_engine: SearchEngine,
    operating_mode: OperatingMode,
    download_directory: String,
    extensions: Vec<ExtensionEntry>,
    state_file: PathBuf,
    next_id: u64,
}

impl LunarStore {
    pub const MAX_HISTORY_ENTRIES: usize = 500;
    pub const MAX_BOOKMARKS: usize = 500;

    pub fn new(storage_dir: Option<PathBuf>) -> Self {
        let dir = storage_dir.unwrap_or_else(default_storage_dir);
        let _ = fs::create_dir_all(&dir);
        let state_file = dir.join("state.tsv");

        let mut store = Self {
            profiles: Vec::new(),
            active_profile_index: 0,
            tab_layout: TabLayout::Vertical,
            search_engine: SearchEngine::DuckDuckGo,
            operating_mode: OperatingMode::Balanced,
            download_directory: String::new(),
            extensions: Vec::new(),
            state_file,
            next_id: 1,
        };

        if !store.load() || store.profiles.is_empty() {
            // Preserve damaged state file as .corrupt instead of silently overwriting user data.
            if store.state_file.exists() {
                let backup = store.state_file.with_extension("tsv.corrupt");
                let _ = fs::copy(&store.state_file, backup);
            }
            let mut def = Profile {
                id: "p1".into(),
                display_name: "Lunar Profile".into(),
                email: String::new(),
                accounts: Vec::new(),
                history: Vec::new(),
                bookmarks: Vec::new(),
                bookmark_lists: Vec::new(),
                shortcuts: Vec::new(),
            };
            ensure_default_accounts(&mut def);
            store.profiles.push(def);
            store.active_profile_index = 0;
            store.next_id = 2;
        }
        store
    }

    pub fn profiles(&self) -> &[Profile] {
        &self.profiles
    }

    pub fn active_profile(&self) -> &Profile {
        &self.profiles[self.active_profile_index]
    }

    pub fn tab_layout(&self) -> TabLayout {
        self.tab_layout
    }

    pub fn set_tab_layout(&mut self, layout: TabLayout) {
        self.tab_layout = layout;
        self.save();
    }

    pub fn search_engine(&self) -> SearchEngine {
        self.search_engine
    }

    pub fn set_search_engine(&mut self, engine: SearchEngine) {
        self.search_engine = engine;
        self.save();
    }

    pub fn operating_mode(&self) -> OperatingMode {
        self.operating_mode
    }

    pub fn set_operating_mode(&mut self, mode: OperatingMode) {
        self.operating_mode = mode;
        self.save();
    }

    pub fn download_directory(&self) -> &str {
        &self.download_directory
    }

    pub fn set_download_directory(&mut self, path: &str) {
        self.download_directory = path.trim().to_string();
        self.save();
    }

    // Profiles
    pub fn create_profile(&mut self, display_name: &str, email: &str) -> &Profile {
        let id = format!("p{}", self.next_id);
        self.next_id += 1;
        let clean = display_name.trim();
        let name = if clean.is_empty() {
            format!("Profile {}", self.profiles.len() + 1)
        } else {
            clean.to_string()
        };
        let mut p = Profile {
            id,
            display_name: name,
            email: email.trim().to_string(),
            accounts: Vec::new(),
            history: Vec::new(),
            bookmarks: Vec::new(),
            bookmark_lists: Vec::new(),
            shortcuts: Vec::new(),
        };
        ensure_default_accounts(&mut p);
        self.profiles.push(p);
        self.active_profile_index = self.profiles.len() - 1;
        self.save();
        &self.profiles[self.active_profile_index]
    }

    pub fn select_profile(&mut self, index: usize) -> bool {
        if index >= self.profiles.len() {
            return false;
        }
        self.active_profile_index = index;
        self.save();
        true
    }

    pub fn delete_profile(&mut self, index: usize) -> bool {
        if self.profiles.len() <= 1 || index >= self.profiles.len() {
            return false;
        }
        self.profiles.remove(index);
        if index < self.active_profile_index {
            // Keep the currently active profile selected when an earlier index is removed.
            self.active_profile_index -= 1;
        } else if self.active_profile_index >= self.profiles.len() {
            self.active_profile_index = self.profiles.len() - 1;
        }
        self.save();
        true
    }

    pub fn update_active_profile(&mut self, display_name: &str, email: &str) {
        let p = &mut self.profiles[self.active_profile_index];
        let clean = display_name.trim();
        p.display_name = if clean.is_empty() {
            "Lunar Profile".into()
        } else {
            clean.to_string()
        };
        p.email = email.trim().to_string();
        self.save();
    }

    // Accounts
    pub fn link_account(&mut self, provider: AccountProvider, label: &str) {
        let p = &mut self.profiles[self.active_profile_index];
        ensure_default_accounts(p);
        if let Some(a) = p.accounts.iter_mut().find(|a| a.provider == provider) {
            a.is_linked = true;
            a.label = label.trim().to_string();
            self.save();
        }
    }

    pub fn unlink_account(&mut self, provider: AccountProvider) {
        let p = &mut self.profiles[self.active_profile_index];
        if let Some(a) = p.accounts.iter_mut().find(|a| a.provider == provider) {
            a.is_linked = false;
            a.label.clear();
            self.save();
        }
    }

    pub fn find_account(&self, provider: AccountProvider) -> Option<&AccountLink> {
        self.active_profile()
            .accounts
            .iter()
            .find(|a| a.provider == provider)
    }

    // History (never records Stealth)
    pub fn record_visit(&mut self, url: &str, title: &str, is_stealth: bool) {
        if is_stealth {
            return;
        }
        let clean = url.trim();
        if !is_http_url(clean) {
            return;
        }
        let query = extract_search_query(clean).unwrap_or_default();
        let clean_title = if !title.trim().is_empty() {
            title.trim().to_string()
        } else if !query.is_empty() {
            query.clone()
        } else {
            extract_host(clean)
        };

        let hist = &mut self.profiles[self.active_profile_index].history;
        if let Some(pos) = hist.iter().position(|e| e.url == clean) {
            let mut entry = hist.remove(pos);
            entry.visit_count += 1;
            entry.title = clean_title;
            if !query.is_empty() {
                entry.search_query = query;
            }
            hist.insert(0, entry);
        } else {
            hist.insert(
                0,
                HistoryEntry {
                    title: clean_title,
                    url: clean.to_string(),
                    search_query: query,
                    visit_count: 1,
                },
            );
            if hist.len() > Self::MAX_HISTORY_ENTRIES {
                hist.truncate(Self::MAX_HISTORY_ENTRIES);
            }
        }
        self.save();
    }

    pub fn remove_history_at(&mut self, index: usize) {
        let hist = &mut self.profiles[self.active_profile_index].history;
        if index < hist.len() {
            hist.remove(index);
            self.save();
        }
    }

    pub fn clear_history(&mut self) {
        self.profiles[self.active_profile_index].history.clear();
        self.save();
    }

    // Named Bookmark Lists (separate from History)
    pub fn create_bookmark_list(&mut self, name: &str) -> &BookmarkList {
        let lists = &mut self.profiles[self.active_profile_index].bookmark_lists;
        let clean = name.trim();
        let label = if clean.is_empty() {
            format!("List {}", lists.len() + 1)
        } else {
            clean.to_string()
        };
        lists.push(BookmarkList {
            name: label,
            items: Vec::new(),
        });
        self.save();
        self.profiles[self.active_profile_index]
            .bookmark_lists
            .last()
            .expect("list pushed")
    }

    pub fn delete_bookmark_list(&mut self, index: usize) -> bool {
        let lists = &mut self.profiles[self.active_profile_index].bookmark_lists;
        if index >= lists.len() {
            return false;
        }
        lists.remove(index);
        self.save();
        true
    }

    pub fn add_to_bookmark_list(&mut self, list_index: usize, url: &str, title: &str) -> bool {
        let clean = url.trim();
        if !is_http_url(clean) {
            return false;
        }
        let lists = &mut self.profiles[self.active_profile_index].bookmark_lists;
        let Some(list) = lists.get_mut(list_index) else {
            return false;
        };
        if list.items.iter().any(|b| b.url == clean) {
            return true;
        }
        let label = if title.trim().is_empty() {
            extract_host(clean)
        } else {
            title.trim().to_string()
        };
        list.items.insert(
            0,
            BookmarkEntry {
                title: label,
                url: clean.to_string(),
                is_starred: false,
            },
        );
        self.save();
        true
    }

    pub fn remove_from_bookmark_list(&mut self, list_index: usize, item_index: usize) -> bool {
        let lists = &mut self.profiles[self.active_profile_index].bookmark_lists;
        let Some(list) = lists.get_mut(list_index) else {
            return false;
        };
        if item_index >= list.items.len() {
            return false;
        }
        list.items.remove(item_index);
        self.save();
        true
    }

    // Starred websites
    pub fn toggle_star(&mut self, url: &str, title: &str) -> bool {
        let clean = url.trim();
        if !is_http_url(clean) {
            return false;
        }
        let bms = &mut self.profiles[self.active_profile_index].bookmarks;
        if let Some(entry) = bms.iter_mut().find(|b| b.url == clean) {
            entry.is_starred = !entry.is_starred;
            let now = entry.is_starred;
            self.save();
            return now;
        }
        let label = if title.trim().is_empty() {
            extract_host(clean)
        } else {
            title.trim().to_string()
        };
        bms.insert(
            0,
            BookmarkEntry {
                title: label,
                url: clean.to_string(),
                is_starred: true,
            },
        );
        if bms.len() > Self::MAX_BOOKMARKS {
            // Evict oldest unstarred entries first so starred favorites are never silently dropped.
            while bms.len() > Self::MAX_BOOKMARKS {
                if let Some(pos) = bms.iter().rposition(|b| !b.is_starred) {
                    bms.remove(pos);
                } else {
                    break;
                }
            }
        }
        self.save();
        true
    }

    pub fn is_starred(&self, url: &str) -> bool {
        let clean = url.trim();
        self.active_profile()
            .bookmarks
            .iter()
            .any(|b| b.url == clean && b.is_starred)
    }

    pub fn starred_websites(&self) -> Vec<&BookmarkEntry> {
        self.active_profile()
            .bookmarks
            .iter()
            .filter(|b| b.is_starred)
            .collect()
    }

    // Shortcuts
    pub fn add_shortcut(&mut self, title: &str, url: &str, key: char) -> bool {
        let clean = url.trim();
        if !is_http_url(clean) || !key.is_ascii_alphanumeric() {
            return false;
        }
        let lower = key.to_ascii_lowercase();
        let shortcuts = &mut self.profiles[self.active_profile_index].shortcuts;
        shortcuts.retain(|s| s.key != lower);
        let label = if title.trim().is_empty() {
            extract_host(clean)
        } else {
            title.trim().to_string()
        };
        shortcuts.push(WebsiteShortcut {
            title: label,
            url: clean.to_string(),
            key: lower,
        });
        self.save();
        true
    }

    pub fn remove_shortcut(&mut self, key: char) -> bool {
        let lower = key.to_ascii_lowercase();
        let shortcuts = &mut self.profiles[self.active_profile_index].shortcuts;
        let before = shortcuts.len();
        shortcuts.retain(|s| s.key != lower);
        if shortcuts.len() == before {
            return false;
        }
        self.save();
        true
    }

    pub fn find_shortcut(&self, key: char) -> Option<&WebsiteShortcut> {
        let lower = key.to_ascii_lowercase();
        self.active_profile().shortcuts.iter().find(|s| s.key == lower)
    }

    // Extensions + Pinning
    pub fn extensions(&self) -> &[ExtensionEntry] {
        &self.extensions
    }

    pub fn pinned_extensions(&self) -> Vec<&ExtensionEntry> {
        self.extensions
            .iter()
            .filter(|e| e.is_enabled && e.is_pinned)
            .collect()
    }

    pub fn add_validated_extension(&mut self, dir: &Path) -> Result<String, String> {
        let val = validate_extension_dir(dir);
        if !val.ok {
            return Err(val.error);
        }
        let norm = fs::canonicalize(dir)
            .unwrap_or_else(|_| dir.to_path_buf())
            .to_string_lossy()
            .into_owned();
        if self.extensions.iter().any(|e| e.path == norm) {
            return Err("Extension already added.".into());
        }
        let msg = if val.unsupported_permissions.is_empty() {
            format!("Loaded {}.", val.name)
        } else {
            format!(
                "Loaded {} ({} unsupported permissions).",
                val.name,
                val.unsupported_permissions.len()
            )
        };
        self.extensions.push(ExtensionEntry {
            name: val.name,
            version: val.version,
            path: norm,
            is_enabled: true,
            is_pinned: false,
            unsupported_permissions: val.unsupported_permissions,
        });
        self.save();
        Ok(msg)
    }

    pub fn set_extension_pinned(&mut self, index: usize, pinned: bool) -> bool {
        let Some(ext) = self.extensions.get_mut(index) else {
            return false;
        };
        ext.is_pinned = pinned;
        self.save();
        true
    }

    pub fn toggle_extension(&mut self, index: usize) -> bool {
        let Some(ext) = self.extensions.get_mut(index) else {
            return false;
        };
        ext.is_enabled = !ext.is_enabled;
        self.save();
        true
    }

    pub fn remove_extension(&mut self, index: usize) -> bool {
        if index >= self.extensions.len() {
            return false;
        }
        self.extensions.remove(index);
        self.save();
        true
    }

    // Ranked omnibox suggestions
    pub fn address_suggestions(&self, query: &str, limit: usize) -> Vec<AddressSuggestion> {
        let q = query.trim().to_ascii_lowercase();
        let mut by_url: HashMap<String, AddressSuggestion> = HashMap::new();

        let mut consider = |title: &str, url: &str, base: i32, subtitle: String, sq: &str| {
            let host = extract_host(url);
            let tl = title.to_ascii_lowercase();
            let ul = url.to_ascii_lowercase();
            let sl = sq.to_ascii_lowercase();
            let mut score = base;
            if !q.is_empty() {
                if ul.starts_with(&q) || host.starts_with(&q) {
                    score += 120;
                } else if tl.starts_with(&q) || sl.starts_with(&q) {
                    score += 100;
                } else if tl.contains(&q) || ul.contains(&q) || sl.contains(&q) {
                    score += 60;
                } else {
                    return;
                }
            }
            if by_url.get(url).map(|e| e.score >= score).unwrap_or(false) {
                return;
            }
            by_url.insert(
                url.to_string(),
                AddressSuggestion {
                    title: title.to_string(),
                    url: url.to_string(),
                    subtitle,
                    score,
                },
            );
        };

        let p = self.active_profile();
        for h in &p.history {
            let host = extract_host(&h.url);
            let sub = if h.search_query.is_empty() {
                host
            } else {
                format!("Search · {host}")
            };
            consider(
                &h.title,
                &h.url,
                20 + (h.visit_count.min(10) as i32) * 4,
                sub,
                &h.search_query,
            );
        }
        for b in &p.bookmarks {
            if b.is_starred {
                consider(
                    &b.title,
                    &b.url,
                    50,
                    format!("Starred · {}", extract_host(&b.url)),
                    "",
                );
            }
        }
        for list in &p.bookmark_lists {
            for item in &list.items {
                consider(
                    &item.title,
                    &item.url,
                    42,
                    format!("{} · {}", list.name, extract_host(&item.url)),
                    "",
                );
            }
        }

        let mut results: Vec<AddressSuggestion> = by_url.into_values().collect();
        results.sort_by(|a, b| b.score.cmp(&a.score).then_with(|| a.title.cmp(&b.title)));
        results.truncate(limit);
        results
    }

    pub fn save(&self) -> bool {
        let mut out = String::new();
        out.push_str(&format!(
            "META\t{}\t{}\t{}\t{}\t{}\t{}\n",
            self.active_profile_index,
            self.tab_layout.as_str(),
            self.search_engine.as_str(),
            self.next_id,
            self.operating_mode.as_str(),
            escape_field(&self.download_directory)
        ));
        for ext in &self.extensions {
            out.push_str(&format!(
                "EXT\t{}\t{}\t{}\t{}\t{}\t{}\n",
                escape_field(&ext.name),
                escape_field(&ext.path),
                if ext.is_enabled { "1" } else { "0" },
                escape_field(&ext.version),
                if ext.is_pinned { "1" } else { "0" },
                escape_field(&ext.unsupported_permissions.join(","))
            ));
        }
        for p in &self.profiles {
            out.push_str(&format!(
                "PROFILE\t{}\t{}\t{}\n",
                escape_field(&p.id),
                escape_field(&p.display_name),
                escape_field(&p.email)
            ));
            for a in &p.accounts {
                out.push_str(&format!(
                    "ACCT\t{}\t{}\t{}\n",
                    a.provider.as_str(),
                    if a.is_linked { "1" } else { "0" },
                    escape_field(&a.label)
                ));
            }
            for h in &p.history {
                out.push_str(&format!(
                    "HIST\t{}\t{}\t{}\t{}\n",
                    escape_field(&h.title),
                    escape_field(&h.url),
                    escape_field(&h.search_query),
                    h.visit_count
                ));
            }
            for b in &p.bookmarks {
                out.push_str(&format!(
                    "BOOK\t{}\t{}\t{}\n",
                    escape_field(&b.title),
                    escape_field(&b.url),
                    if b.is_starred { "1" } else { "0" }
                ));
            }
            for list in &p.bookmark_lists {
                out.push_str(&format!("LIST\t{}\n", escape_field(&list.name)));
                for item in &list.items {
                    out.push_str(&format!(
                        "LITEM\t{}\t{}\n",
                        escape_field(&item.title),
                        escape_field(&item.url)
                    ));
                }
            }
            for sc in &p.shortcuts {
                out.push_str(&format!(
                    "SHORT\t{}\t{}\t{}\n",
                    escape_field(&sc.title),
                    escape_field(&sc.url),
                    sc.key
                ));
            }
        }
        // Atomic temp-file + rename write so crashes never leave a half-written state file.
        let tmp_path = self.state_file.with_extension("tsv.tmp");
        if fs::write(&tmp_path, out).is_err() {
            return false;
        }
        fs::rename(&tmp_path, &self.state_file).is_ok()
    }

    pub fn load(&mut self) -> bool {
        let Ok(text) = fs::read_to_string(&self.state_file) else {
            return false;
        };
        self.profiles.clear();
        self.extensions.clear();

        for line in text.lines() {
            if line.is_empty() {
                continue;
            }
            let f: Vec<String> = line.split('\t').map(unescape_field).collect();
            match f[0].as_str() {
                "META" if f.len() >= 5 => {
                    self.active_profile_index = f[1].parse().unwrap_or(0);
                    self.tab_layout = TabLayout::from_str(&f[2]);
                    self.search_engine = SearchEngine::from_str(&f[3]);
                    self.next_id = f[4].parse().unwrap_or(2);
                    if f.len() >= 6 {
                        self.operating_mode = OperatingMode::from_str(&f[5]);
                    }
                    if f.len() >= 7 {
                        self.download_directory = f[6].clone();
                    }
                }
                "EXT" if f.len() >= 4 => {
                    let perms = f
                        .get(6)
                        .map(|s| {
                            s.split(',')
                                .filter(|x| !x.is_empty())
                                .map(String::from)
                                .collect()
                        })
                        .unwrap_or_default();
                    self.extensions.push(ExtensionEntry {
                        name: f[1].clone(),
                        path: f[2].clone(),
                        is_enabled: f[3] == "1",
                        version: f.get(4).cloned().unwrap_or_default(),
                        is_pinned: f.get(5).map(|s| s == "1").unwrap_or(false),
                        unsupported_permissions: perms,
                    });
                }
                "PROFILE" if f.len() >= 4 => {
                    let mut p = Profile {
                        id: f[1].clone(),
                        display_name: f[2].clone(),
                        email: f[3].clone(),
                        accounts: Vec::new(),
                        history: Vec::new(),
                        bookmarks: Vec::new(),
                        bookmark_lists: Vec::new(),
                        shortcuts: Vec::new(),
                    };
                    ensure_default_accounts(&mut p);
                    self.profiles.push(p);
                }
                tag if !self.profiles.is_empty() => {
                    let cur = self.profiles.last_mut().expect("profile exists");
                    match tag {
                        "ACCT" if f.len() >= 4 => {
                            let prov = AccountProvider::from_str(&f[1]);
                            if let Some(a) = cur.accounts.iter_mut().find(|a| a.provider == prov) {
                                a.is_linked = f[2] == "1";
                                a.label = f[3].clone();
                            }
                        }
                        "HIST" if f.len() >= 5 => {
                            cur.history.push(HistoryEntry {
                                title: f[1].clone(),
                                url: f[2].clone(),
                                search_query: f[3].clone(),
                                visit_count: f[4].parse().unwrap_or(1),
                            });
                        }
                        "BOOK" if f.len() >= 4 => {
                            cur.bookmarks.push(BookmarkEntry {
                                title: f[1].clone(),
                                url: f[2].clone(),
                                is_starred: f[3] == "1",
                            });
                        }
                        "LIST" if f.len() >= 2 => {
                            cur.bookmark_lists.push(BookmarkList {
                                name: f[1].clone(),
                                items: Vec::new(),
                            });
                        }
                        "LITEM" if f.len() >= 3 => {
                            if let Some(list) = cur.bookmark_lists.last_mut() {
                                list.items.push(BookmarkEntry {
                                    title: f[1].clone(),
                                    url: f[2].clone(),
                                    is_starred: false,
                                });
                            }
                        }
                        "SHORT" if f.len() >= 4 => {
                            if let Some(ch) = f[3].chars().next() {
                                cur.shortcuts.push(WebsiteShortcut {
                                    title: f[1].clone(),
                                    url: f[2].clone(),
                                    key: ch,
                                });
                            }
                        }
                        _ => {}
                    }
                }
                _ => {}
            }
        }
        if self.active_profile_index >= self.profiles.len() {
            self.active_profile_index = 0;
        }
        !self.profiles.is_empty()
    }
}

fn ensure_default_accounts(p: &mut Profile) {
    for prov in AccountProvider::ALL {
        if !p.accounts.iter().any(|a| a.provider == prov) {
            p.accounts.push(AccountLink {
                provider: prov,
                label: String::new(),
                is_linked: false,
            });
        }
    }
}

fn default_storage_dir() -> PathBuf {
    if let Ok(xdg) = env::var("XDG_CONFIG_HOME") {
        if !xdg.is_empty() {
            return PathBuf::from(xdg).join("lunar");
        }
    }
    if let Ok(home) = env::var("HOME") {
        return PathBuf::from(home).join(".config").join("lunar");
    }
    env::temp_dir().join("lunar")
}

fn escape_field(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '\t' => out.push_str("\\t"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            _ => out.push(c),
        }
    }
    out
}

fn unescape_field(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            match chars.next() {
                Some('t') => out.push('\t'),
                Some('n') => out.push('\n'),
                Some('r') => out.push('\r'),
                Some(other) => out.push(other),
                None => {}
            }
        } else {
            out.push(c);
        }
    }
    out
}
