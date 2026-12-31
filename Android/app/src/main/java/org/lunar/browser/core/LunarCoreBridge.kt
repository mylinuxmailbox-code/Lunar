package org.lunar.browser.core

/**
 * JNI bridge to Lunar's zero-dependency Rust `lunar-core` crate (`liblunar_android.so`).
 * Falls back safely in Android Studio Compose Previews when native .so libs aren't loaded.
 */
object LunarCoreBridge {
    private var nativeLoaded: Boolean = false

    init {
        nativeLoaded = try {
            System.loadLibrary("lunar_android")
            true
        } catch (_: UnsatisfiedLinkError) {
            false
        }
    }

    val isNativeActive: Boolean get() = nativeLoaded

    data class Suggestion(val title: String, val url: String, val subtitle: String)
    data class HistoryRow(val title: String, val url: String, val visits: Int)
    data class StarredRow(val title: String, val url: String)
    data class ProfileInfo(
        val displayName: String,
        val initials: String,
        val email: String,
        val searchEngine: String,
        val operatingMode: String
    )

    fun init(storageDir: String) {
        if (nativeLoaded) nativeInit(storageDir)
    }

    fun resolveUrl(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return ""
        if (nativeLoaded) return nativeResolveUrl(trimmed)
        return if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            trimmed
        } else if (!trimmed.contains(' ') && trimmed.contains('.')) {
            "https://$trimmed"
        } else {
            "https://duckduckgo.com/?q=${trimmed.replace(' ', '+')}"
        }
    }

    fun isBlockedUrl(url: String): Boolean =
        if (nativeLoaded) nativeIsBlockedUrl(url) else false

    fun cosmeticCss(): String =
        if (nativeLoaded) nativeCosmeticCss() else ""

    fun recordVisit(url: String, title: String, isStealth: Boolean) {
        if (nativeLoaded) nativeRecordVisit(url, title, isStealth)
    }

    fun toggleStar(url: String, title: String): Boolean =
        if (nativeLoaded) nativeToggleStar(url, title) else false

    fun isStarred(url: String): Boolean =
        if (nativeLoaded) nativeIsStarred(url) else false

    fun suggestions(query: String, limit: Int = 6): List<Suggestion> {
        if (!nativeLoaded) return emptyList()
        val raw = nativeSuggestionsTsv(query, limit)
        if (raw.isEmpty()) return emptyList()
        return raw.lineSequence().mapNotNull { line ->
            val p = line.split('\t')
            if (p.size >= 3) Suggestion(p[0], p[1], p[2]) else null
        }.toList()
    }

    fun history(): List<HistoryRow> {
        if (!nativeLoaded) return emptyList()
        val raw = nativeHistoryTsv()
        if (raw.isEmpty()) return emptyList()
        return raw.lineSequence().mapNotNull { line ->
            val p = line.split('\t')
            if (p.size >= 3) HistoryRow(p[0], p[1], p[2].toIntOrNull() ?: 1) else null
        }.toList()
    }

    fun clearHistory() {
        if (nativeLoaded) nativeClearHistory()
    }

    fun starredWebsites(): List<StarredRow> {
        if (!nativeLoaded) return emptyList()
        val raw = nativeStarredTsv()
        if (raw.isEmpty()) return emptyList()
        return raw.lineSequence().mapNotNull { line ->
            val p = line.split('\t')
            if (p.size >= 2) StarredRow(p[0], p[1]) else null
        }.toList()
    }

    fun activeProfile(): ProfileInfo {
        if (!nativeLoaded) {
            return ProfileInfo("Lunar Profile", "LP", "", "DuckDuckGo", "Balanced")
        }
        val p = nativeActiveProfileInfo().split('\t')
        return ProfileInfo(
            displayName = p.getOrElse(0) { "Lunar Profile" },
            initials = p.getOrElse(1) { "LP" },
            email = p.getOrElse(2) { "" },
            searchEngine = p.getOrElse(3) { "DuckDuckGo" },
            operatingMode = p.getOrElse(4) { "Balanced" }
        )
    }

    fun updateProfile(name: String, email: String) {
        if (nativeLoaded) nativeUpdateProfile(name, email)
    }

    fun setSearchEngine(engine: String) {
        if (nativeLoaded) nativeSetSearchEngine(engine)
    }

    fun setOperatingMode(mode: String) {
        if (nativeLoaded) nativeSetOperatingMode(mode)
    }

    fun linkAccount(provider: String, label: String = "") {
        if (nativeLoaded) nativeLinkAccount(provider, label)
    }

    fun initialsFor(name: String): String {
        val chars = name.trim()
            .split(Regex("\\s+"))
            .filter { it.isNotEmpty() }
            .take(2)
            .map { it.first().uppercaseChar() }
            .joinToString("")
        return chars.ifEmpty { "L" }
    }

    private external fun nativeInit(storageDir: String): Boolean
    private external fun nativeResolveUrl(rawInput: String): String
    private external fun nativeIsBlockedUrl(url: String): Boolean
    private external fun nativeCosmeticCss(): String
    private external fun nativeRecordVisit(url: String, title: String, isStealth: Boolean)
    private external fun nativeToggleStar(url: String, title: String): Boolean
    private external fun nativeIsStarred(url: String): Boolean
    private external fun nativeSuggestionsTsv(query: String, limit: Int): String
    private external fun nativeHistoryTsv(): String
    private external fun nativeClearHistory()
    private external fun nativeStarredTsv(): String
    private external fun nativeActiveProfileInfo(): String
    private external fun nativeUpdateProfile(name: String, email: String)
    private external fun nativeSetSearchEngine(engineName: String)
    private external fun nativeSetOperatingMode(modeName: String)
    private external fun nativeLinkAccount(provider: String, label: String)
}
