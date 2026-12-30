//! Zero-dependency Rust core for Lunar on Linux.
//! Designed for ultra-low RSS: bounded collections, flat text persistence, zero background threads.

pub mod ad_blocker;
pub mod extensions;
pub mod navigation;
pub mod store;
pub mod tabs;
pub mod updater;

pub use store::{
    AccountLink, AccountProvider, AddressSuggestion, BookmarkEntry, BookmarkList, ExtensionEntry,
    HistoryEntry, LunarStore, OperatingMode, Profile, SearchEngine, TabLayout, WebsiteShortcut,
};
pub use tabs::{TabEntry, TabSession};
