use std::env;
use std::path::Path;

pub const REPO_URL: &str = "https://github.com/mylinuxmailbox-code/Lunar.git";
pub const LATEST_RELEASE_API: &str = "https://api.github.com/repos/mylinuxmailbox-code/Lunar/releases/latest";

pub fn normalize_version(raw: &str) -> Vec<u32> {
    let trimmed = raw.trim();
    // Skip prefixes like "v", "V", "linux-v", "android-v" up to the first digit.
    let start = trimmed.find(|c: char| c.is_ascii_digit()).unwrap_or(trimmed.len());
    let rest = &trimmed[start..];
    let core = rest.split('-').next().unwrap_or(rest);
    if core.is_empty() {
        return vec![0];
    }
    core.split('.')
        .map(|part| {
            part.chars()
                .take_while(|c| c.is_ascii_digit())
                .collect::<String>()
                .parse::<u32>()
                .unwrap_or(0)
        })
        .collect()
}

pub fn is_newer_version(remote: &str, local: &str) -> bool {
    let r = normalize_version(remote);
    let l = normalize_version(local);
    let n = r.len().max(l.len());
    for i in 0..n {
        let rv = r.get(i).copied().unwrap_or(0);
        let lv = l.get(i).copied().unwrap_or(0);
        if rv != lv {
            return rv > lv;
        }
    }
    false
}

fn has_exe(name: &str) -> bool {
    let Some(path_var) = env::var_os("PATH") else {
        return false;
    };
    for dir in env::split_paths(&path_var) {
        let candidate = dir.join(name);
        if candidate.is_file() {
            return true;
        }
    }
    false
}

pub fn missing_dependencies() -> Vec<&'static str> {
    let mut missing = Vec::new();
    if !has_exe("git") {
        missing.push("git");
    }
    if !has_exe("cargo") {
        missing.push("cargo (rustup)");
    }
    missing
}

pub fn source_update_command(tag: &str, install_prefix: &Path) -> String {
    let prefix = install_prefix.display();
    format!(
        "git clone --depth 1 --branch {tag} {REPO_URL} /tmp/lunar-linux-src && cargo build --release --manifest-path /tmp/lunar-linux-src/Linux/Cargo.toml --features gtk-ui && install -Dm755 /tmp/lunar-linux-src/Linux/target/release/lunar-linux \"{prefix}/lunar-linux\""
    )
}
