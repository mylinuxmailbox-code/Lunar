package org.lunar.browser

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.ui.graphics.Color
import org.lunar.browser.core.LunarCoreBridge
import org.lunar.browser.ui.LunarBrowserScreen

private val LunarDarkColors = darkColorScheme(
    background = Color(0xFF0B0B0D),
    surface = Color(0xFF141417),
    onBackground = Color(0xFFF5F5F7),
    onSurface = Color(0xFFF5F5F7),
    primary = Color(0xFFF5F5F7),
    onPrimary = Color(0xFF0B0B0D)
)

private val LunarLightColors = lightColorScheme(
    background = Color(0xFFF5F5F7),
    surface = Color(0xFFFFFFFF),
    onBackground = Color(0xFF111113),
    onSurface = Color(0xFF111113),
    primary = Color(0xFF111113),
    onPrimary = Color(0xFFF5F5F7)
)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        LunarCoreBridge.init(filesDir.resolve("lunar").absolutePath)

        val initialUrl = intent?.dataString?.takeIf {
            it.startsWith("http://") || it.startsWith("https://")
        }

        setContent {
            val isDark = isSystemInDarkTheme()
            MaterialTheme(colorScheme = if (isDark) LunarDarkColors else LunarLightColors) {
                LunarBrowserScreen(initialUrl = initialUrl)
            }
        }
    }
}
