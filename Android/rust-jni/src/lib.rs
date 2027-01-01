//! JNI bridge for Lunar Android — reuses `lunar-core` (profiles, history, named bookmark lists,
//! starred websites, omnibox suggestions, 77-domain ad blocker, cosmetic CSS, tracking stripper)
//! with zero duplicated business logic.

use jni::objects::{JClass, JString};
use jni::sys::{jboolean, jint, jstring, JNI_FALSE, JNI_TRUE};
use jni::JNIEnv;
use lunar_core::{ad_blocker, navigation, AccountProvider, LunarStore, OperatingMode, SearchEngine};
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

static STORE: OnceLock<Mutex<LunarStore>> = OnceLock::new();

fn with_store<R>(f: impl FnOnce(&mut LunarStore) -> R) -> R {
    let lock = STORE.get_or_init(|| Mutex::new(LunarStore::new(None)));
    let mut guard = lock.lock().expect("lunar store lock poisoned");
    f(&mut guard)
}

fn get_string(env: &mut JNIEnv, input: JString) -> String {
    env.get_string(&input)
        .map(|s| s.into())
        .unwrap_or_default()
}

fn make_jstring(env: &mut JNIEnv, text: &str) -> jstring {
    env.new_string(text)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

fn sanitize_tsv_cell(s: &str) -> String {
    s.replace(['\t', '\n', '\r'], " ")
}

/// Serializes simple string rows using `\n` and `\t` (sanitized so titles/URLs never corrupt rows).
pub fn format_suggestions_tsv(store: &LunarStore, query: &str, limit: usize) -> String {
    store
        .address_suggestions(query, limit)
        .into_iter()
        .map(|s| {
            format!(
                "{}\t{}\t{}",
                sanitize_tsv_cell(&s.title),
                sanitize_tsv_cell(&s.url),
                sanitize_tsv_cell(&s.subtitle)
            )
        })
        .collect::<Vec<_>>()
        .join("\n")
}

pub fn format_history_tsv(store: &LunarStore) -> String {
    store
        .active_profile()
        .history
        .iter()
        .map(|h| {
            format!(
                "{}\t{}\t{}",
                sanitize_tsv_cell(&h.title),
                sanitize_tsv_cell(&h.url),
                h.visit_count
            )
        })
        .collect::<Vec<_>>()
        .join("\n")
}

pub fn format_starred_tsv(store: &LunarStore) -> String {
    store
        .starred_websites()
        .into_iter()
        .map(|b| format!("{}\t{}", sanitize_tsv_cell(&b.title), sanitize_tsv_cell(&b.url)))
        .collect::<Vec<_>>()
        .join("\n")
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeInit(
    mut env: JNIEnv,
    _class: JClass,
    storage_dir: JString,
) -> jboolean {
    let dir = get_string(&mut env, storage_dir);
    let path = if dir.is_empty() {
        None
    } else {
        Some(PathBuf::from(dir))
    };
    let _ = STORE.set(Mutex::new(LunarStore::new(path)));
    JNI_TRUE
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeResolveUrl(
    mut env: JNIEnv,
    _class: JClass,
    raw_input: JString,
) -> jstring {
    let raw = get_string(&mut env, raw_input);
    let engine = with_store(|s| s.search_engine());
    let resolved = navigation::strip_tracking_parameters(&navigation::resolve_url(&raw, engine));
    make_jstring(&mut env, &resolved)
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeIsBlockedUrl(
    mut env: JNIEnv,
    _class: JClass,
    url: JString,
) -> jboolean {
    let u = get_string(&mut env, url);
    if ad_blocker::is_blocked_url(&u) {
        JNI_TRUE
    } else {
        JNI_FALSE
    }
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeCosmeticCss(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let css = ad_blocker::cosmetic_css();
    make_jstring(&mut env, &css)
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeRecordVisit(
    mut env: JNIEnv,
    _class: JClass,
    url: JString,
    title: JString,
    is_stealth: jboolean,
) {
    let u = get_string(&mut env, url);
    let t = get_string(&mut env, title);
    with_store(|s| s.record_visit(&u, &t, is_stealth == JNI_TRUE));
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeToggleStar(
    mut env: JNIEnv,
    _class: JClass,
    url: JString,
    title: JString,
) -> jboolean {
    let u = get_string(&mut env, url);
    let t = get_string(&mut env, title);
    if with_store(|s| s.toggle_star(&u, &t)) {
        JNI_TRUE
    } else {
        JNI_FALSE
    }
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeIsStarred(
    mut env: JNIEnv,
    _class: JClass,
    url: JString,
) -> jboolean {
    let u = get_string(&mut env, url);
    if with_store(|s| s.is_starred(&u)) {
        JNI_TRUE
    } else {
        JNI_FALSE
    }
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeSuggestionsTsv(
    mut env: JNIEnv,
    _class: JClass,
    query: JString,
    limit: jint,
) -> jstring {
    let q = get_string(&mut env, query);
    let lim = limit.max(1) as usize;
    let tsv = with_store(|s| format_suggestions_tsv(s, &q, lim));
    make_jstring(&mut env, &tsv)
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeHistoryTsv(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let tsv = with_store(|s| format_history_tsv(s));
    make_jstring(&mut env, &tsv)
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeClearHistory(
    _env: JNIEnv,
    _class: JClass,
) {
    with_store(|s| s.clear_history());
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeStarredTsv(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let tsv = with_store(|s| format_starred_tsv(s));
    make_jstring(&mut env, &tsv)
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeActiveProfileInfo(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let info = with_store(|s| {
        let p = s.active_profile();
        format!(
            "{}\t{}\t{}\t{}\t{}",
            p.display_name,
            p.initials(),
            p.email,
            s.search_engine().as_str(),
            s.operating_mode().as_str()
        )
    });
    make_jstring(&mut env, &info)
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeUpdateProfile(
    mut env: JNIEnv,
    _class: JClass,
    name: JString,
    email: JString,
) {
    let n = get_string(&mut env, name);
    let e = get_string(&mut env, email);
    with_store(|s| s.update_active_profile(&n, &e));
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeSetSearchEngine(
    mut env: JNIEnv,
    _class: JClass,
    engine_name: JString,
) {
    let name = get_string(&mut env, engine_name);
    with_store(|s| s.set_search_engine(SearchEngine::from_str(&name)));
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeSetOperatingMode(
    mut env: JNIEnv,
    _class: JClass,
    mode_name: JString,
) {
    let name = get_string(&mut env, mode_name);
    with_store(|s| s.set_operating_mode(OperatingMode::from_str(&name)));
}

#[no_mangle]
pub extern "system" fn Java_org_lunar_browser_core_LunarCoreBridge_nativeLinkAccount(
    mut env: JNIEnv,
    _class: JClass,
    provider: JString,
    label: JString,
) {
    let p = AccountProvider::from_str(&get_string(&mut env, provider));
    let l = get_string(&mut env, label);
    with_store(|s| s.link_account(p, &l));
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::env;
    use std::fs;

    #[test]
    fn tsv_serialization_for_jni_bridge() {
        let dir = env::temp_dir().join("lunar-android-jni-test");
        let _ = fs::remove_dir_all(&dir);
        let mut store = LunarStore::new(Some(dir.clone()));
        store.record_visit("https://kotlinlang.org", "Kotlin", false);
        assert!(store.toggle_star("https://rust-lang.org", "Rust"));

        let hist = format_history_tsv(&store);
        assert!(hist.contains("Kotlin\thttps://kotlinlang.org\t1"));
        let starred = format_starred_tsv(&store);
        assert!(starred.contains("Rust\thttps://rust-lang.org"));
        let sug = format_suggestions_tsv(&store, "rust", 5);
        assert!(sug.contains("https://rust-lang.org"));

        let _ = fs::remove_dir_all(&dir);
    }
}
