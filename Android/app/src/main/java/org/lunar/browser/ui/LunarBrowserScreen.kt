package org.lunar.browser.ui

import android.annotation.SuppressLint
import android.app.DownloadManager
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Environment
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.URLUtil
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import org.lunar.browser.core.LunarCoreBridge
import java.io.ByteArrayInputStream
import java.util.UUID

data class AndroidTab(
    val id: String = UUID.randomUUID().toString(),
    val title: String = "New Tab",
    val url: String = "about:newtab",
    val isStealth: Boolean = false,
    val navigationError: String? = null
)

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun LunarBrowserScreen(initialUrl: String? = null) {
    val tabs = remember {
        mutableStateListOf(
            AndroidTab(
                title = if (initialUrl != null) initialUrl else "New Tab",
                url = initialUrl ?: "about:newtab"
            )
        )
    }
    var activeTabId by remember { mutableStateOf(tabs.first().id) }
    val activeTab = tabs.firstOrNull { it.id == activeTabId } ?: tabs.first()

    var addressField by remember {
        mutableStateOf(TextFieldValue(if (activeTab.url == "about:newtab") "" else activeTab.url))
    }
    var addressFocused by remember { mutableStateOf(false) }
    var isLoading by remember { mutableStateOf(false) }
    var canGoBack by remember { mutableStateOf(false) }
    var canGoForward by remember { mutableStateOf(false) }
    var showTabsSheet by remember { mutableStateOf(false) }
    var showSettingsSheet by remember { mutableStateOf(false) }
    var webViewRef by remember { mutableStateOf<WebView?>(null) }

    var isStarred by remember { mutableStateOf(LunarCoreBridge.isStarred(activeTab.url)) }
    val suggestions = remember(addressField.text, addressFocused) {
        if (addressFocused) LunarCoreBridge.suggestions(addressField.text, 6) else emptyList()
    }

    fun navigate(rawInput: String) {
        val resolved = LunarCoreBridge.resolveUrl(rawInput)
        if (resolved.isEmpty()) return
        val idx = tabs.indexOfFirst { it.id == activeTab.id }
        if (idx >= 0) {
            tabs[idx] = tabs[idx].copy(url = resolved, navigationError = null)
        }
        addressField = TextFieldValue(resolved)
        isStarred = LunarCoreBridge.isStarred(resolved)
        addressFocused = false
        webViewRef?.loadUrl(resolved)
    }

    fun closeTab(id: String) {
        if (tabs.size <= 1) {
            tabs[0] = AndroidTab()
            activeTabId = tabs[0].id
            addressField = TextFieldValue("")
            CookieManager.getInstance().setAcceptCookie(true)
            webViewRef?.loadUrl("about:blank")
            return
        }
        val idx = tabs.indexOfFirst { it.id == id }
        if (idx >= 0) {
            tabs.removeAt(idx)
            if (activeTabId == id) {
                val next = tabs[idx.coerceAtMost(tabs.lastIndex)]
                activeTabId = next.id
                addressField = TextFieldValue(if (next.url == "about:newtab") "" else next.url)
                CookieManager.getInstance().setAcceptCookie(!next.isStealth)
                webViewRef?.loadUrl(if (next.url == "about:newtab") "about:blank" else next.url)
            }
        }
    }

    // Wire Android system Back gesture/button to WebView history
    BackHandler(enabled = canGoBack) {
        webViewRef?.goBack()
    }

    val colors = MaterialTheme.colorScheme

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.background)
            .statusBarsPadding()
            .navigationBarsPadding()
    ) {
        // Non-overlapping single-layer Liquid Glass top bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            // Back / Forward capsule
            Row(
                modifier = Modifier
                    .height(38.dp)
                    .lunarLiquidGlass(cornerRadius = 999.dp)
                    .padding(horizontal = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "‹",
                    fontSize = 18.sp,
                    color = colors.onSurface.copy(alpha = if (canGoBack) 0.9f else 0.3f),
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable(enabled = canGoBack) { webViewRef?.goBack() }
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                )
                Text(
                    text = "›",
                    fontSize = 18.sp,
                    color = colors.onSurface.copy(alpha = if (canGoForward) 0.9f else 0.3f),
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable(enabled = canGoForward) { webViewRef?.goForward() }
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                )
            }

            // Center address & search capsule (auto-selects URL on focus)
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(38.dp)
                    .lunarLiquidGlass(cornerRadius = 999.dp)
                    .padding(horizontal = 14.dp),
                contentAlignment = Alignment.CenterStart
            ) {
                if (addressField.text.isEmpty()) {
                    Text(
                        text = if (activeTab.isStealth) "Stealth time?" else "Search anything",
                        fontSize = 13.5.sp,
                        color = colors.onSurface.copy(alpha = 0.45f),
                        maxLines = 1
                    )
                }
                BasicTextField(
                    value = addressField,
                    onValueChange = { addressField = it },
                    singleLine = true,
                    textStyle = TextStyle(color = colors.onSurface, fontSize = 13.5.sp),
                    cursorBrush = SolidColor(colors.onSurface),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                    keyboardActions = KeyboardActions(onGo = { navigate(addressField.text) }),
                    modifier = Modifier
                        .fillMaxWidth()
                        .onFocusChanged { state ->
                            addressFocused = state.isFocused
                            if (state.isFocused && addressField.text.isNotEmpty()) {
                                addressField = addressField.copy(
                                    selection = TextRange(0, addressField.text.length)
                                )
                            }
                        }
                )
            }

            // Star circle
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .lunarLiquidGlass(cornerRadius = 999.dp)
                    .clickable {
                        if (activeTab.url.startsWith("http")) {
                            isStarred = LunarCoreBridge.toggleStar(activeTab.url, activeTab.title)
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = if (isStarred) "★" else "☆",
                    fontSize = 15.sp,
                    color = colors.onSurface.copy(alpha = if (isStarred) 0.95f else 0.65f)
                )
            }

            // Tabs count circle
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .lunarLiquidGlass(cornerRadius = 999.dp)
                    .clickable { showTabsSheet = true },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = tabs.size.toString(),
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.onSurface
                )
            }

            // Settings / Profile circle
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .lunarLiquidGlass(cornerRadius = 999.dp)
                    .clickable { showSettingsSheet = true },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "⋯",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.onSurface
                )
            }
        }

        // Hairline loading indicator
        if (isLoading) {
            LinearProgressIndicator(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.5.dp),
                color = colors.onSurface.copy(alpha = 0.55f),
                trackColor = colors.background
            )
        }

        // Indexed Omnibox Suggestions dropdown (from Rust lunar-core)
        AnimatedVisibility(
            visible = addressFocused && suggestions.isNotEmpty(),
            enter = fadeIn(),
            exit = fadeOut()
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 4.dp)
                    .lunarLiquidGlass(cornerRadius = 16.dp)
                    .padding(6.dp)
            ) {
                suggestions.forEach { item ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .clickable { navigate(item.url) }
                            .padding(horizontal = 10.dp, vertical = 7.dp)
                    ) {
                        Text(item.title, fontSize = 13.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(item.subtitle, fontSize = 11.sp, color = colors.onSurface.copy(alpha = 0.5f), maxLines = 1)
                    }
                }
            }
        }

        // Primary edge-to-edge WebView / Start Screen
        Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    WebView(ctx).apply {
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = true
                        settings.cacheMode = WebSettings.LOAD_DEFAULT
                        settings.setSupportZoom(true)
                        settings.builtInZoomControls = true
                        settings.displayZoomControls = false

                        setDownloadListener { dlUrl, userAgent, contentDisposition, mimeType, _ ->
                            val dm = ctx.getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager ?: return@setDownloadListener
                            val req = DownloadManager.Request(Uri.parse(dlUrl))
                                .setMimeType(mimeType)
                                .addRequestHeader("User-Agent", userAgent)
                                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                                .setDestinationInExternalPublicDir(
                                    Environment.DIRECTORY_DOWNLOADS,
                                    URLUtil.guessFileName(dlUrl, contentDisposition, mimeType)
                                )
                            dm.enqueue(req)
                        }

                        webViewClient = object : WebViewClient() {
                            override fun onRenderProcessGone(
                                view: WebView?,
                                detail: RenderProcessGoneDetail?
                            ): Boolean {
                                // Prevent renderer crash from killing the app process.
                                view?.loadUrl("about:blank")
                                return true
                            }

                            override fun shouldOverrideUrlLoading(
                                view: WebView?,
                                request: WebResourceRequest?
                            ): Boolean {
                                val raw = request?.url?.toString() ?: return false
                                val cleaned = LunarCoreBridge.resolveUrl(raw)
                                if (cleaned.isNotEmpty() && cleaned != raw) {
                                    view?.loadUrl(cleaned)
                                    return true
                                }
                                return false
                            }

                            override fun shouldInterceptRequest(
                                view: WebView?,
                                request: WebResourceRequest?
                            ): WebResourceResponse? {
                                val reqUrl = request?.url?.toString() ?: return null
                                // Rust 77-domain tracker/ad blocker — zero network bytes on match
                                if (LunarCoreBridge.isBlockedUrl(reqUrl)) {
                                    return WebResourceResponse(
                                        "text/plain",
                                        "utf-8",
                                        ByteArrayInputStream(ByteArray(0))
                                    )
                                }
                                return super.shouldInterceptRequest(view, request)
                            }

                            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                                isLoading = true
                                canGoBack = view?.canGoBack() == true
                                canGoForward = view?.canGoForward() == true
                            }

                            override fun onPageFinished(view: WebView?, url: String?) {
                                isLoading = false
                                canGoBack = view?.canGoBack() == true
                                canGoForward = view?.canGoForward() == true
                                val currentUrl = url ?: return
                                if (currentUrl == "about:blank") return
                                val pageTitle = view?.title ?: currentUrl
                                val idx = tabs.indexOfFirst { it.id == activeTabId }
                                if (idx >= 0) {
                                    tabs[idx] = tabs[idx].copy(title = pageTitle, url = currentUrl)
                                }
                                addressField = TextFieldValue(currentUrl)
                                isStarred = LunarCoreBridge.isStarred(currentUrl)

                                val isStealth = tabs.firstOrNull { it.id == activeTabId }?.isStealth == true
                                LunarCoreBridge.recordVisit(currentUrl, pageTitle, isStealth)

                                // Inject Lunar's 24 cosmetic ad-hiding selectors
                                val css = LunarCoreBridge.cosmeticCss()
                                if (css.isNotEmpty()) {
                                    val escaped = css.replace("\\", "\\\\").replace("'", "\\'")
                                    view?.evaluateJavascript(
                                        "(function(){var s=document.getElementById('lunar-adblock');if(!s){s=document.createElement('style');s.id='lunar-adblock';(document.head||document.documentElement).appendChild(s);}s.textContent='$escaped';})();",
                                        null
                                    )
                                }
                            }
                        }

                        if (activeTab.url != "about:newtab") {
                            loadUrl(activeTab.url)
                        }
                        webViewRef = this
                    }
                },
                onRelease = { wv ->
                    // Immediate audio/RAM reclamation on teardown
                    wv.stopLoading()
                    wv.onPause()
                    wv.loadUrl("about:blank")
                    wv.destroy()
                }
            )

            // Streamlined "Lunar." start screen when on about:newtab
            if (activeTab.url == "about:newtab") {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(colors.background),
                    contentAlignment = Alignment.Center
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = if (activeTab.isStealth) "Stealth time?" else "Lunar.",
                            fontSize = 42.sp,
                            fontWeight = FontWeight.SemiBold,
                            letterSpacing = (-1.2).sp,
                            color = colors.onSurface
                        )
                        Spacer(Modifier.height(10.dp))
                        Text(
                            text = if (LunarCoreBridge.isNativeActive)
                                "Rust lunar-core active · 77 ad-block domains"
                            else
                                "Search anything above",
                            fontSize = 12.sp,
                            color = colors.onSurface.copy(alpha = 0.45f)
                        )
                    }
                }
            }
        }
    }

    // Tabs Sheet
    if (showTabsSheet) {
        AlertDialog(
            onDismissRequest = { showTabsSheet = false },
            title = { Text("Tabs (${tabs.size})", fontWeight = FontWeight.SemiBold) },
            text = {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(tabs, key = { it.id }) { tab ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(
                                    if (tab.id == activeTabId) colors.onSurface.copy(alpha = 0.10f)
                                    else colors.onSurface.copy(alpha = 0.04f)
                                )
                                .clickable {
                                    activeTabId = tab.id
                                    addressField = TextFieldValue(if (tab.url == "about:newtab") "" else tab.url)
                                    isStarred = LunarCoreBridge.isStarred(tab.url)
                                    CookieManager.getInstance().setAcceptCookie(!tab.isStealth)
                                    webViewRef?.loadUrl(if (tab.url == "about:newtab") "about:blank" else tab.url)
                                    showTabsSheet = false
                                }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = if (tab.isStealth) "Stealth · ${tab.title}" else tab.title,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = tab.url,
                                    fontSize = 11.sp,
                                    color = colors.onSurface.copy(alpha = 0.48f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            Text(
                                text = "✕",
                                fontSize = 13.sp,
                                modifier = Modifier
                                    .clickable { closeTab(tab.id) }
                                    .padding(6.dp)
                            )
                        }
                    }
                }
            },
            confirmButton = {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    TextButton(onClick = {
                        val stealth = AndroidTab(isStealth = true)
                        tabs.add(stealth)
                        activeTabId = stealth.id
                        addressField = TextFieldValue("")
                        CookieManager.getInstance().setAcceptCookie(false)
                        webViewRef?.loadUrl("about:blank")
                        showTabsSheet = false
                    }) { Text("+ Stealth") }
                    TextButton(onClick = {
                        val fresh = AndroidTab()
                        tabs.add(fresh)
                        activeTabId = fresh.id
                        addressField = TextFieldValue("")
                        CookieManager.getInstance().setAcceptCookie(true)
                        webViewRef?.loadUrl("about:blank")
                        showTabsSheet = false
                    }) { Text("+ New Tab") }
                }
            }
        )
    }

    // Settings, Profile, Starred & History Sheet
    if (showSettingsSheet) {
        val profile = remember(showSettingsSheet) { LunarCoreBridge.activeProfile() }
        var nameDraft by remember(showSettingsSheet) { mutableStateOf(profile.displayName) }
        var historyList by remember(showSettingsSheet) { mutableStateOf(LunarCoreBridge.history()) }
        val starredList = remember(showSettingsSheet) { LunarCoreBridge.starredWebsites() }

        AlertDialog(
            onDismissRequest = { showSettingsSheet = false },
            title = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(colors.onSurface.copy(alpha = 0.12f)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(LunarCoreBridge.initialsFor(nameDraft), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                    Text("Profile & Settings", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                }
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedTextField(
                        value = nameDraft,
                        onValueChange = { nameDraft = it },
                        label = { Text("Profile name") },
                        singleLine = true
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextButton(onClick = {
                            LunarCoreBridge.updateProfile(nameDraft, profile.email)
                        }) { Text("Save Profile") }
                        TextButton(onClick = {
                            LunarCoreBridge.clearHistory()
                            historyList = emptyList()
                        }) { Text("Clear History (${historyList.size})") }
                    }
                    Text("Starred (${starredList.size})", fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    starredList.take(5).forEach { s ->
                        Text(
                            text = "★ ${s.title}",
                            fontSize = 12.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    showSettingsSheet = false
                                    navigate(s.url)
                                }
                                .padding(vertical = 3.dp)
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showSettingsSheet = false }) { Text("Done") }
            }
        )
    }
}
