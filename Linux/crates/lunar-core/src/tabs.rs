use crate::navigation::extract_host;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TabEntry {
    pub id: String,
    pub title: String,
    pub url: String,
    pub workspace: String,
    pub is_stealth: bool,
    pub is_pinned: bool,
    pub is_hibernated: bool,
    pub has_active_media: bool,
    pub last_accessed_seq: u64,
    pub navigation_error: Option<String>,
}

#[derive(Debug, Clone)]
pub struct TabSession {
    tabs: Vec<TabEntry>,
    active_tab_id: String,
    workspaces: Vec<String>,
    active_workspace: String,
    next_id: u64,
    access_seq: u64,
}

impl Default for TabSession {
    fn default() -> Self {
        Self::new()
    }
}

impl TabSession {
    pub const STEALTH_PHRASES: &'static [&'static str] = &[
        "Stealth time?",
        "Off the record.",
        "Vanish mode.",
        "Zero trace.",
        "Quietly yours.",
        "Gone dark.",
        "Shadow session.",
    ];

    pub fn new() -> Self {
        Self {
            tabs: Vec::new(),
            active_tab_id: String::new(),
            workspaces: vec!["Main".into(), "Work".into(), "Dev".into()],
            active_workspace: "Main".into(),
            next_id: 1,
            access_seq: 1,
        }
    }

    pub fn open_tab(&mut self, url: &str, is_stealth: bool) -> &TabEntry {
        let id = format!("tab-{}", self.next_id);
        self.next_id += 1;
        let clean_url = if url.trim().is_empty() {
            "about:newtab".to_string()
        } else {
            url.trim().to_string()
        };
        let title = if clean_url == "about:newtab" || clean_url == "about:blank" {
            "New Tab".to_string()
        } else {
            extract_host(&clean_url)
        };
        self.access_seq += 1;
        let seq = self.access_seq;
        self.tabs.push(TabEntry {
            id: id.clone(),
            title,
            url: clean_url,
            workspace: self.active_workspace.clone(),
            is_stealth,
            is_pinned: false,
            is_hibernated: false,
            has_active_media: false,
            last_accessed_seq: seq,
            navigation_error: None,
        });
        self.active_tab_id = id;
        self.tabs.last().expect("tab just pushed")
    }

    pub fn close_tab(&mut self, id: &str) -> bool {
        let Some(idx) = self.tabs.iter().position(|t| t.id == id) else {
            return false;
        };
        let was_active = self.active_tab_id == id;
        self.tabs.remove(idx);
        if was_active {
            if self.tabs.is_empty() {
                self.active_tab_id.clear();
            } else {
                let next_idx = idx.min(self.tabs.len() - 1);
                self.active_tab_id = self.tabs[next_idx].id.clone();
            }
        }
        true
    }

    pub fn select_tab(&mut self, id: &str) -> bool {
        if let Some(tab) = self.tabs.iter_mut().find(|t| t.id == id) {
            self.access_seq += 1;
            tab.last_accessed_seq = self.access_seq;
            self.active_tab_id = id.to_string();
            true
        } else {
            false
        }
    }

    pub fn set_error(&mut self, id: &str, message: impl Into<String>) {
        if let Some(tab) = self.tabs.iter_mut().find(|t| t.id == id) {
            tab.navigation_error = Some(message.into());
        }
    }

    pub fn clear_error(&mut self, id: &str) {
        if let Some(tab) = self.tabs.iter_mut().find(|t| t.id == id) {
            tab.navigation_error = None;
        }
    }

    /// Selects excess inactive tabs by least-recently-used order (respects pinned/media safeguards).
    pub fn tabs_to_hibernate(&self, max_resident_inactive: usize) -> Vec<String> {
        let mut eligible: Vec<&TabEntry> = self
            .tabs
            .iter()
            .filter(|t| {
                t.id != self.active_tab_id
                    && !t.is_pinned
                    && !t.has_active_media
                    && !t.is_hibernated
            })
            .collect();
        if eligible.len() <= max_resident_inactive {
            return Vec::new();
        }
        eligible.sort_by_key(|t| t.last_accessed_seq);
        let excess = eligible.len() - max_resident_inactive;
        eligible.into_iter().take(excess).map(|t| t.id.clone()).collect()
    }

    pub fn tabs(&self) -> &[TabEntry] {
        &self.tabs
    }

    pub fn active_tab(&self) -> Option<&TabEntry> {
        self.tabs.iter().find(|t| t.id == self.active_tab_id)
    }

    pub fn active_tab_mut(&mut self) -> Option<&mut TabEntry> {
        self.tabs.iter_mut().find(|t| t.id == self.active_tab_id)
    }

    pub fn workspaces(&self) -> &[String] {
        &self.workspaces
    }

    pub fn active_workspace(&self) -> &str {
        &self.active_workspace
    }

    pub fn create_workspace(&mut self, name: &str) -> bool {
        let clean = name.trim();
        if clean.is_empty() || self.workspaces.iter().any(|w| w == clean) {
            return false;
        }
        self.workspaces.push(clean.to_string());
        self.active_workspace = clean.to_string();
        true
    }

    pub fn select_workspace(&mut self, name: &str) -> bool {
        if self.workspaces.iter().any(|w| w == name) {
            self.active_workspace = name.to_string();
            true
        } else {
            false
        }
    }

    pub fn delete_workspace(&mut self, name: &str) -> bool {
        if self.workspaces.len() <= 1 || name == "Main" {
            return false;
        }
        let Some(pos) = self.workspaces.iter().position(|w| w == name) else {
            return false;
        };
        self.workspaces.remove(pos);
        if self.active_workspace == name {
            self.active_workspace = self.workspaces[0].clone();
        }
        true
    }
}
