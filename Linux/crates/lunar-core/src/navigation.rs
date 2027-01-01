use crate::store::SearchEngine;

const TRACKING_PARAMS: &[&str] = &[
    "utm_source",
    "utm_medium",
    "utm_campaign",
    "utm_term",
    "utm_content",
    "fbclid",
    "gclid",
    "dclid",
    "msclkid",
    "mc_cid",
    "mc_eid",
    "igshid",
    "ref_src",
];

pub fn initials_for(name: &str) -> String {
    let mut out = String::with_capacity(2);
    for word in name.split_whitespace().take(2) {
        if let Some(ch) = word.chars().next() {
            for upper in ch.to_uppercase() {
                out.push(upper);
            }
        }
    }
    if out.is_empty() {
        out.push('L');
    }
    out
}

pub fn is_http_url(url: &str) -> bool {
    let lower = url.trim().to_ascii_lowercase();
    lower.starts_with("http://") || lower.starts_with("https://")
}

pub fn extract_host(url: &str) -> String {
    let s = url.trim();
    let after_scheme = match s.find("://") {
        Some(idx) => &s[idx + 3..],
        None => s,
    };
    // Stop at '/', '\\', '?', or '#' so backslash URLs cannot spoof host attribution.
    let end = after_scheme
        .find(['/', '\\', '?', '#'])
        .unwrap_or(after_scheme.len());
    let authority = &after_scheme[..end];
    let host_port = authority.rsplit('@').next().unwrap_or(authority);
    let host = if let Some(rest) = host_port.strip_prefix('[') {
        // IPv6 literal e.g. [::1]:8080
        match rest.find(']') {
            Some(close) => &host_port[..=close + 1],
            None => host_port,
        }
    } else {
        host_port.split(':').next().unwrap_or(host_port)
    };
    host.to_ascii_lowercase()
}

fn is_private_or_local_host(host: &str) -> bool {
    let h = host.trim_end_matches('.');
    if h == "localhost" || h == "[::1]" || h.ends_with(".local") {
        return true;
    }
    let octets: Vec<u8> = h.split('.').filter_map(|p| p.parse::<u8>().ok()).collect();
    if octets.len() == 4 {
        return octets[0] == 127
            || octets[0] == 10
            || (octets[0] == 192 && octets[1] == 168)
            || (octets[0] == 172 && (16..=31).contains(&octets[1]));
    }
    false
}

fn looks_like_hostname(raw: &str) -> bool {
    if raw.contains(' ') || raw.ends_with('.') {
        return false;
    }
    let host = extract_host(raw);
    if is_private_or_local_host(&host) {
        return true;
    }
    let Some(tld) = host.rsplit('.').next() else {
        return false;
    };
    if !host.contains('.') || tld.len() < 2 || !tld.chars().all(|c| c.is_ascii_alphabetic()) {
        return false;
    }
    // Avoid treating common file/code extensions like node.js or main.rs as web domains.
    const CODE_EXTS: &[&str] = &["js", "ts", "rs", "py", "cpp", "hpp", "swift", "kt", "json", "md"];
    !CODE_EXTS.contains(&tld)
}

pub fn percent_encode(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len() * 2);
    for b in raw.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                out.push(b as char);
            }
            b' ' => out.push('+'),
            _ => {
                const HEX: &[u8; 16] = b"0123456789ABCDEF";
                out.push('%');
                out.push(HEX[(b >> 4) as usize] as char);
                out.push(HEX[(b & 0x0F) as usize] as char);
            }
        }
    }
    out
}

pub fn percent_decode(raw: &str) -> String {
    let bytes = raw.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'+' {
            out.push(b' ');
            i += 1;
        } else if bytes[i] == b'%' && i + 2 < bytes.len() {
            let hi = (bytes[i + 1] as char).to_digit(16);
            let lo = (bytes[i + 2] as char).to_digit(16);
            if let (Some(h), Some(l)) = (hi, lo) {
                out.push(((h << 4) | l) as u8);
                i += 3;
                continue;
            }
            out.push(bytes[i]);
            i += 1;
        } else {
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub fn resolve_url(raw: &str, engine: SearchEngine) -> String {
    let t = raw.trim();
    if t.is_empty() {
        return String::new();
    }
    let lower = t.to_ascii_lowercase();
    if t == "about:newtab"
        || t == "about:blank"
        || is_http_url(t)
        || lower.starts_with("file://")
    {
        return t.to_string();
    }
    if looks_like_hostname(t) {
        let host = extract_host(t);
        let prefix = if is_private_or_local_host(&host) {
            "http://"
        } else {
            "https://"
        };
        return format!("{prefix}{t}");
    }
    format!("{}{}", engine.base_search_url(), percent_encode(t))
}

pub fn strip_tracking_parameters(url: &str) -> String {
    let Some(q_pos) = url.find('?') else {
        return url.to_string();
    };
    let hash_pos = url[q_pos..].find('#').map(|o| q_pos + o);
    let base = &url[..q_pos];
    let query = match hash_pos {
        Some(h) => &url[q_pos + 1..h],
        None => &url[q_pos + 1..],
    };
    let fragment = hash_pos.map(|h| &url[h..]).unwrap_or("");

    let mut kept = Vec::new();
    let mut removed = false;
    for pair in query.split('&') {
        if pair.is_empty() {
            continue;
        }
        let key = pair.split('=').next().unwrap_or("").to_ascii_lowercase();
        if key.starts_with("utm_") || TRACKING_PARAMS.contains(&key.as_str()) {
            removed = true;
        } else {
            kept.push(pair);
        }
    }
    if !removed {
        return url.to_string();
    }
    if kept.is_empty() {
        return format!("{base}{fragment}");
    }
    format!("{base}?{}{fragment}", kept.join("&"))
}

pub fn extract_search_query(url: &str) -> Option<String> {
    let host = extract_host(url);
    const ENGINES: &[&str] = &[
        "duckduckgo.com",
        "www.duckduckgo.com",
        "google.com",
        "www.google.com",
        "bing.com",
        "www.bing.com",
        "search.brave.com",
        "ecosia.org",
        "www.ecosia.org",
    ];
    if !ENGINES.contains(&host.as_str()) {
        return None;
    }
    let q_pos = url.find('?')?;
    let hash_pos = url[q_pos..].find('#').map(|o| q_pos + o);
    let query = match hash_pos {
        Some(h) => &url[q_pos + 1..h],
        None => &url[q_pos + 1..],
    };
    for pair in query.split('&') {
        if let Some(val) = pair.strip_prefix("q=") {
            let decoded = percent_decode(val).trim().to_string();
            if !decoded.is_empty() {
                return Some(decoded);
            }
        }
    }
    None
}
