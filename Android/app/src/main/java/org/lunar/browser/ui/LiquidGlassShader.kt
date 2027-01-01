package org.lunar.browser.ui

import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Native Android 13+ (API 33+) AGSL Liquid Glass fragment shader — 1:1 port of Lunar's
 * WGSL/MSL SDF capsule bevel refraction + restrained monochrome specular rim.
 * Zero neon/purple glows, zero glass-on-glass nesting.
 */
private const val LIQUID_GLASS_AGSL = """
uniform shader content;
uniform float2 resolution;
uniform float cornerRadius;
uniform float ior;
uniform float isDark;

float sdRoundedBox(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + float2(r, r);
    return min(max(q.x, q.y), 0.0) + length(max(q, float2(0.0))) - r;
}

half4 main(float2 fragCoord) {
    float2 halfSize = resolution * 0.5;
    float2 p = fragCoord - halfSize;
    float dist = sdRoundedBox(p, halfSize, cornerRadius);

    float eps = 1.5;
    float2 grad = float2(
        sdRoundedBox(p + float2(eps, 0.0), halfSize, cornerRadius)
            - sdRoundedBox(p - float2(eps, 0.0), halfSize, cornerRadius),
        sdRoundedBox(p + float2(0.0, eps), halfSize, cornerRadius)
            - sdRoundedBox(p - float2(0.0, eps), halfSize, cornerRadius)
    );
    float2 normal = normalize(grad + float2(1e-5));
    float edgeBand = clamp(1.0 - abs(dist) / 10.0, 0.0, 1.0);
    float2 offset = normal * (edgeBand * (ior - 1.0) * 5.0);

    half4 base = content.eval(fragCoord + offset);
    float rim = smoothstep(2.5, 0.0, abs(dist));
    float topLight = clamp(-normal.y * 0.5 + 0.5, 0.0, 1.0);
    float rimStrength = isDark > 0.5 ? 0.14 : 0.26;
    half3 lit = clamp(base.rgb + half3(rim * topLight * rimStrength), half3(0.0), half3(1.0));
    return half4(lit, base.a);
}
"""

/**
 * Applies Lunar's single-layer Liquid Glass capsule surface using AGSL RuntimeShader on Android 13+,
 * falling back cleanly to translucent monochrome surface on API 29–32.
 */
@Composable
fun Modifier.lunarLiquidGlass(
    cornerRadius: Dp = 999.dp,
    isDark: Boolean = isSystemInDarkTheme()
): Modifier {
    val shape = RoundedCornerShape(cornerRadius)
    val bgColor = if (isDark) Color(0x941E1E22) else Color(0x94FFFFFF)
    val borderColor = if (isDark) Color(0x1EFFFFFF) else Color(0x14000000)

    // Keep foreground text/icons crisp (zero text distortion): only apply subtle rim lighting
    // without offsetting foreground glyph coordinates.
    val shaderModifier = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        val shader = remember { RuntimeShader(LIQUID_GLASS_AGSL) }
        Modifier.graphicsLayer {
            shader.setFloatUniform("resolution", size.width.coerceAtLeast(1f), size.height.coerceAtLeast(1f))
            shader.setFloatUniform("cornerRadius", cornerRadius.toPx().coerceAtMost(size.minDimension * 0.5f))
            shader.setFloatUniform("ior", 1.0f)
            shader.setFloatUniform("isDark", if (isDark) 1f else 0f)
            renderEffect = RenderEffect.createRuntimeShaderEffect(shader, "content")
                .asComposeRenderEffect()
        }
    } else {
        Modifier
    }

    return this
        .clip(shape)
        .background(bgColor, shape)
        .border(0.5.dp, borderColor, shape)
        .then(shaderModifier)
}
