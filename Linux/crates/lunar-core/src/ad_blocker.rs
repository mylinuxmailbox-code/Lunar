use crate::navigation::extract_host;

pub const BLOCKED_DOMAINS: &[&str] = &[
    "doubleclick.net",
    "googlesyndication.com",
    "googleadservices.com",
    "google-analytics.com",
    "googletagmanager.com",
    "googletagservices.com",
    "adservice.google.com",
    "pagead2.googlesyndication.com",
    "adnxs.com",
    "adsrvr.org",
    "advertising.com",
    "adform.net",
    "adroll.com",
    "amazon-adsystem.com",
    "criteo.com",
    "criteo.net",
    "exoclick.com",
    "indexww.com",
    "lijit.com",
    "media.net",
    "mgid.com",
    "moatads.com",
    "outbrain.com",
    "pubmatic.com",
    "quantserve.com",
    "rubiconproject.com",
    "revcontent.com",
    "sharethrough.com",
    "smartadserver.com",
    "taboola.com",
    "tapad.com",
    "teads.tv",
    "yieldmo.com",
    "zedo.com",
    "33across.com",
    "casalemedia.com",
    "openx.net",
    "popads.net",
    "popcash.net",
    "propellerads.com",
    "adsterra.com",
    "highperformanceformat.com",
    "trafficjunky.net",
    "connect.facebook.net",
    "pixel.facebook.com",
    "ads-twitter.com",
    "analytics.twitter.com",
    "snap.licdn.com",
    "px.ads.linkedin.com",
    "analytics.tiktok.com",
    "sc-static.net",
    "ct.pinterest.com",
    "bat.bing.com",
    "scorecardresearch.com",
    "hotjar.com",
    "mixpanel.com",
    "segment.io",
    "segment.com",
    "amplitude.com",
    "fullstory.com",
    "mouseflow.com",
    "clarity.ms",
    "newrelic.com",
    "nr-data.net",
    "bugsnag.com",
    "chartbeat.com",
    "chartbeat.net",
    "omtrdc.net",
    "demdex.net",
    "krxd.net",
    "bluekai.com",
    "mathtag.com",
    "eyeota.net",
    "branch.io",
    "adjust.com",
    "appsflyer.com",
    "onesignal.com",
];

pub const COSMETIC_SELECTORS: &[&str] = &[
    "ins.adsbygoogle",
    ".adsbygoogle",
    "[id^=\"google_ads_iframe\"]",
    "[id^=\"div-gpt-ad\"]",
    "[data-ad-slot]",
    "[data-ad-client]",
    "[data-testid=\"ad-slot\"]",
    ".ad-banner",
    ".ad-container",
    ".ad-wrapper",
    ".ad-unit",
    ".advert-slot",
    ".advertisement",
    ".sponsored-content",
    ".taboola-widget",
    ".outbrain-widget",
    "#masthead-ad",
    "#player-ads",
    "ytd-ad-slot-renderer",
    "ytd-banner-promo-renderer",
    "ytd-in-feed-ad-layout-renderer",
    "ytd-display-ad-renderer",
    "ytd-promoted-sparkles-web-renderer",
    "ytd-statement-banner-renderer",
];

pub fn cosmetic_css() -> String {
    format!(
        "{} {{ display: none !important; visibility: hidden !important; }}",
        COSMETIC_SELECTORS.join(", ")
    )
}

pub fn is_blocked_url(url: &str) -> bool {
    let raw_host = extract_host(url);
    let host = raw_host.trim_end_matches('.');
    if host.is_empty() {
        return false;
    }
    for domain in BLOCKED_DOMAINS {
        if host == *domain
            || (host.len() > domain.len() + 1
                && host.ends_with(domain)
                && host.as_bytes()[host.len() - domain.len() - 1] == b'.')
        {
            return true;
        }
    }
    // Check path segments only (never query/fragment, never prefix-matching /pageadmin or /adservers-guide)
    let without_query = url.split(['?', '#']).next().unwrap_or(url);
    let path = match without_query.find("://") {
        Some(idx) => {
            let rest = &without_query[idx + 3..];
            match rest.find('/') {
                Some(slash) => &rest[slash..],
                None => "",
            }
        }
        None => without_query,
    };
    for seg in path.split('/') {
        let lower = seg.to_ascii_lowercase();
        if matches!(
            lower.as_str(),
            "pagead" | "adserver" | "popunder" | "adsbygoogle" | "adsbygoogle.js"
        ) {
            return true;
        }
    }
    false
}

/// Generates a WebKitGTK `UserContentFilter` JSON rule list matching Lunar's 77-domain blocklist.
pub fn webkit_content_filter_json() -> String {
    let mut out = String::from("[");
    for (i, domain) in BLOCKED_DOMAINS.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        let escaped = domain.replace('.', "\\\\.");
        out.push_str(&format!(
            r#"{{"trigger":{{"url-filter":"^https?://([^/]+\\.)?{escaped}/"}},"action":{{"type":"block"}}}}"#
        ));
    }
    out.push(']');
    out
}
