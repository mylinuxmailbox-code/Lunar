#include <metal_stdlib>
using namespace metal;

struct LetterboxResult {
    atomic_uint minX;
    atomic_uint maxX;
    atomic_uint minY;
    atomic_uint maxY;
};

struct LetterboxUniforms {
    float lumaThreshold;
    uint width;
    uint height;
};

struct FusedUniforms {
    float casIntensity;
    float darkModeEnabled;
    float darkModeStrength;
    float oledEnabled;
    float oledThreshold;
    float contrastBoost;
    float tintR;
    float tintG;
    float tintB;
    uint maskCount;
};

struct MediaMaskRect {
    float4 rect; // normalized (x, y, width, height) in [0, 1]
};

struct TileStats {
    float minLuma;
    float maxLuma;
    float avgLuma;
    float contrastEstimate;
};

inline half luma709(half3 c) {
    return dot(c, half3(0.2126h, 0.7152h, 0.0722h));
}

// Kernel A: detect_letterbox_bars
// Samples pixel luminance using SIMD-group / threadgroup reductions and updates compact crop bounds.
kernel void detect_letterbox_bars(
    texture2d<half, access::read> inTex [[texture(0)]],
    device LetterboxResult* outBounds [[buffer(0)]],
    constant LetterboxUniforms& u [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint2 tgSize [[threads_per_threadgroup]]
) {
    threadgroup uint localMinX;
    threadgroup uint localMaxX;
    threadgroup uint localMinY;
    threadgroup uint localMaxY;

    if (tid == 0) {
        localMinX = u.width;
        localMaxX = 0;
        localMinY = u.height;
        localMaxY = 0;
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    bool active = false;
    if (gid.x < u.width && gid.y < u.height) {
        half4 px = inTex.read(gid);
        active = (float(luma709(px.rgb)) > u.lumaThreshold);
    }

    bool anyActive = simd_any(active);
    if (anyActive && active) {
        atomic_fetch_min_explicit((threadgroup atomic_uint*)&localMinX, gid.x, memory_order_relaxed);
        atomic_fetch_max_explicit((threadgroup atomic_uint*)&localMaxX, gid.x, memory_order_relaxed);
        atomic_fetch_min_explicit((threadgroup atomic_uint*)&localMinY, gid.y, memory_order_relaxed);
        atomic_fetch_max_explicit((threadgroup atomic_uint*)&localMaxY, gid.y, memory_order_relaxed);
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    if (tid == 0 && localMaxX >= localMinX && localMaxY >= localMinY) {
        atomic_fetch_min_explicit(&outBounds->minX, localMinX, memory_order_relaxed);
        atomic_fetch_max_explicit(&outBounds->maxX, localMaxX, memory_order_relaxed);
        atomic_fetch_min_explicit(&outBounds->minY, localMinY, memory_order_relaxed);
        atomic_fetch_max_explicit(&outBounds->maxY, localMaxY, memory_order_relaxed);
    }
}

// Kernel B: fused_cas_and_darkmode_kernel
// Combines Contrast Adaptive Sharpening, adaptive dark-mode luminance transform,
// theme tinting, media exclusion masks, and OLED True-Black clamping in FP16.
kernel void fused_cas_and_darkmode_kernel(
    texture2d<half, access::read> inTex [[texture(0)]],
    texture2d<half, access::write> outTex [[texture(1)]],
    constant FusedUniforms& u [[buffer(0)]],
    device const MediaMaskRect* masks [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint w = outTex.get_width();
    uint h = outTex.get_height();
    if (gid.x >= w || gid.y >= h) { return; }

    half4 centerPx = inTex.read(gid);
    half3 color = centerPx.rgb;

    // 1. Contrast Adaptive Sharpening (4-neighbor cross filter)
    if (u.casIntensity > 0.001) {
        uint2 left  = uint2(gid.x > 0 ? gid.x - 1 : 0, gid.y);
        uint2 right = uint2(gid.x + 1 < w ? gid.x + 1 : w - 1, gid.y);
        uint2 up    = uint2(gid.x, gid.y > 0 ? gid.y - 1 : 0);
        uint2 down  = uint2(gid.x, gid.y + 1 < h ? gid.y + 1 : h - 1);

        half3 cL = inTex.read(left).rgb;
        half3 cR = inTex.read(right).rgb;
        half3 cU = inTex.read(up).rgb;
        half3 cD = inTex.read(down).rgb;

        half3 minRGB = min(color, min(min(cL, cR), min(cU, cD)));
        half3 maxRGB = max(color, max(max(cL, cR), max(cU, cD)));
        half3 amp = clamp(min(minRGB, 1.0h - maxRGB) / max(maxRGB, 0.001h), 0.0h, 1.0h);
        amp = sqrt(amp);
        half peak = -1.0h / mix(8.0h, 5.0h, half(clamp(u.casIntensity, 0.0, 1.0)));
        half3 weight = amp * peak;
        half3 sharpened = (color + (cL + cR + cU + cD) * weight) / max(1.0h + 4.0h * weight, 0.001h);
        color = clamp(sharpened, 0.0h, 1.0h);
    }

    // Check media exclusion masks so images/video remain unmodified by dark-mode inversion.
    float2 uv = float2(float(gid.x) / float(max(w, 1u)), float(gid.y) / float(max(h, 1u)));
    bool isMaskedMedia = false;
    for (uint i = 0; i < u.maskCount; i++) {
        float4 m = masks[i].rect;
        if (uv.x >= m.x && uv.x <= (m.x + m.z) && uv.y >= m.y && uv.y <= (m.y + m.w)) {
            isMaskedMedia = true;
            break;
        }
    }

    // 2. Adaptive Dark Mode luminance inversion (skipping masked media)
    if (u.darkModeEnabled > 0.5 && !isMaskedMedia) {
        half l = luma709(color);
        if (l > 0.5h) {
            half targetL = mix(l, 1.0h - l, half(clamp(u.darkModeStrength, 0.0, 1.0)));
            half scale = targetL / max(l, 0.001h);
            color = clamp(color * scale, 0.0h, 1.0h);
        }
        // Subtle contrast boost & theme tint
        color = clamp((color - 0.5h) * half(u.contrastBoost) + 0.5h, 0.0h, 1.0h);
        color *= half3(half(u.tintR), half(u.tintG), half(u.tintB));
    }

    // 3. OLED True-Black clamping
    if (u.oledEnabled > 0.5 && !isMaskedMedia) {
        half l = luma709(color);
        if (l <= half(u.oledThreshold)) {
            color = half3(0.0h);
        }
    }

    outTex.write(half4(clamp(color, 0.0h, 1.0h), centerPx.a), gid);
}

// Kernel C: tile_luminance_stats_kernel
// Computes per-16x16-tile min, max, average luminance, and local contrast using SIMD reductions.
kernel void tile_luminance_stats_kernel(
    texture2d<half, access::read> inTex [[texture(0)]],
    device TileStats* outStats [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]],
    uint2 tgid [[threadgroup_position_in_grid]],
    uint2 tgCount [[threadgroups_per_grid]],
    uint tid [[thread_index_in_threadgroup]],
    uint simdLane [[thread_index_in_simdgroup]],
    uint simdGroupID [[simdgroup_index_in_threadgroup]]
) {
    uint w = inTex.get_width();
    uint h = inTex.get_height();
    float l = 0.0;
    bool valid = (gid.x < w && gid.y < h);
    if (valid) {
        l = float(luma709(inTex.read(gid).rgb));
    }

    float sMin = simd_min(valid ? l : 1.0);
    float sMax = simd_max(valid ? l : 0.0);
    float sSum = simd_sum(valid ? l : 0.0);
    float sCnt = simd_sum(valid ? 1.0 : 0.0);

    threadgroup float tgMin[8];
    threadgroup float tgMax[8];
    threadgroup float tgSum[8];
    threadgroup float tgCnt[8];

    if (simdLane == 0 && simdGroupID < 8) {
        tgMin[simdGroupID] = sMin;
        tgMax[simdGroupID] = sMax;
        tgSum[simdGroupID] = sSum;
        tgCnt[simdGroupID] = sCnt;
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);

    if (tid == 0) {
        float finalMin = 1.0;
        float finalMax = 0.0;
        float finalSum = 0.0;
        float finalCnt = 0.0;
        for (uint i = 0; i < 8; i++) {
            finalMin = min(finalMin, tgMin[i]);
            finalMax = max(finalMax, tgMax[i]);
            finalSum += tgSum[i];
            finalCnt += tgCnt[i];
        }
        float avg = finalCnt > 0.0 ? (finalSum / finalCnt) : 0.0;
        uint tileIdx = tgid.y * tgCount.x + tgid.x;
        outStats[tileIdx].minLuma = finalMin;
        outStats[tileIdx].maxLuma = finalMax;
        outStats[tileIdx].avgLuma = avg;
        outStats[tileIdx].contrastEstimate = max(0.0, finalMax - finalMin);
    }
}
