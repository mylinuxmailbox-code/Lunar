use std::fs;
use std::path::Path;

pub const SUPPORTED_PERMISSIONS: &[&str] = &[
    "activeTab",
    "alarms",
    "clipboardWrite",
    "contextMenus",
    "cookies",
    "declarativeNetRequest",
    "declarativeNetRequestFeedback",
    "declarativeNetRequestWithHostAccess",
    "menus",
    "nativeMessaging",
    "scripting",
    "storage",
    "tabs",
    "unlimitedStorage",
    "webNavigation",
    "webRequest",
];

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExtensionValidation {
    pub ok: bool,
    pub name: String,
    pub version: String,
    pub unsupported_permissions: Vec<String>,
    pub error: String,
}

fn extract_top_level_json_string(json: &str, key: &str) -> Option<String> {
    let bytes = json.as_bytes();
    let mut i = 0;
    let mut depth = 0usize;
    let mut in_str = false;
    while i < bytes.len() {
        let c = bytes[i] as char;
        if in_str {
            if c == '\\' {
                i += 2;
                continue;
            }
            if c == '"' {
                in_str = false;
            }
            i += 1;
            continue;
        }
        match c {
            '{' => depth += 1,
            '}' => depth = depth.saturating_sub(1),
            '"' if depth == 1 => {
                // Parse top-level key
                let start = i + 1;
                i += 1;
                while i < bytes.len() && bytes[i] != b'"' {
                    if bytes[i] == b'\\' {
                        i += 2;
                    } else {
                        i += 1;
                    }
                }
                let found_key = &json[start..i.min(bytes.len())];
                if found_key == key {
                    let after = &json[i.saturating_add(1)..];
                    let colon = after.find(':')?;
                    let rest = after[colon + 1..].trim_start();
                    if let Some(after_q) = rest.strip_prefix('"') {
                        let mut out = String::new();
                        let mut chars = after_q.chars();
                        while let Some(ch) = chars.next() {
                            if ch == '\\' {
                                if let Some(n) = chars.next() {
                                    out.push(n);
                                }
                            } else if ch == '"' {
                                return Some(out);
                            } else {
                                out.push(ch);
                            }
                        }
                    }
                    return None;
                }
            }
            '"' => in_str = true,
            _ => {}
        }
        i += 1;
    }
    None
}

fn extract_json_string_array(json: &str, key: &str) -> Vec<String> {
    let needle = format!("\"{key}\"");
    let Some(kpos) = json.find(&needle) else {
        return Vec::new();
    };
    let after = &json[kpos + needle.len()..];
    let Some(open) = after.find('[') else {
        return Vec::new();
    };
    let Some(close) = after[open + 1..].find(']') else {
        return Vec::new();
    };
    let slice = &after[open + 1..open + 1 + close];
    let mut out = Vec::new();
    let mut rest = slice;
    while let Some(q1) = rest.find('"') {
        rest = &rest[q1 + 1..];
        let Some(q2) = rest.find('"') else { break };
        out.push(rest[..q2].to_string());
        rest = &rest[q2 + 1..];
    }
    out
}

pub fn validate_extension_dir(dir: &Path) -> ExtensionValidation {
    if !dir.exists() || !dir.is_dir() {
        return ExtensionValidation {
            ok: false,
            name: String::new(),
            version: String::new(),
            unsupported_permissions: Vec::new(),
            error: "Select an unpacked extension folder containing manifest.json.".into(),
        };
    }
    let manifest_path = dir.join("manifest.json");
    let Ok(text) = fs::read_to_string(&manifest_path) else {
        return ExtensionValidation {
            ok: false,
            name: String::new(),
            version: String::new(),
            unsupported_permissions: Vec::new(),
            error: "No readable manifest.json found in selected folder.".into(),
        };
    };
    if !text.contains('{') {
        return ExtensionValidation {
            ok: false,
            name: String::new(),
            version: String::new(),
            unsupported_permissions: Vec::new(),
            error: "manifest.json is invalid.".into(),
        };
    }
    let name = extract_top_level_json_string(&text, "name")
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| {
            dir.file_name()
                .map(|s| s.to_string_lossy().into_owned())
                .unwrap_or_else(|| "Extension".into())
        });
    let version = extract_top_level_json_string(&text, "version").unwrap_or_default();

    let mut unsupported = Vec::new();
    for perm in extract_json_string_array(&text, "permissions") {
        if perm.contains("://") || perm == "<all_urls>" {
            continue;
        }
        if !SUPPORTED_PERMISSIONS.contains(&perm.as_str()) {
            unsupported.push(perm);
        }
    }

    ExtensionValidation {
        ok: true,
        name,
        version,
        unsupported_permissions: unsupported,
        error: String::new(),
    }
}
