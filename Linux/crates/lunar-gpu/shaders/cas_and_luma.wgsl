// Lunar Linux — WGSL Compute Kernels (direct port of macOS Shaders.metal)
// Fused Contrast Adaptive Sharpening (CAS) + Luminance stats for video enhancement.

struct CasParams {
    intensity: f32,
    width: u32,
    height: u32,
    _pad: u32,
};

@group(0) @binding(0) var<uniform> params: CasParams;
@group(0) @binding(1) var input_tex: texture_2d<f32>;
@group(0) @binding(2) var output_tex: texture_storage_2d<rgba8unorm, write>;

fn luma(c: vec3<f32>) -> f32 {
    return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

@compute @workgroup_size(8, 8, 1)
fn cas_sharpen_kernel(@builtin(global_invocation_id) gid: vec3<u32>) {
    if (gid.x >= params.width || gid.y >= params.height) {
        return;
    }
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));
    let max_c = vec2<i32>(i32(params.width) - 1, i32(params.height) - 1);

    let c = textureLoad(input_tex, coord, 0);
    let n = textureLoad(input_tex, clamp(coord + vec2<i32>(0, -1), vec2<i32>(0), max_c), 0).rgb;
    let s = textureLoad(input_tex, clamp(coord + vec2<i32>(0, 1), vec2<i32>(0), max_c), 0).rgb;
    let e = textureLoad(input_tex, clamp(coord + vec2<i32>(1, 0), vec2<i32>(0), max_c), 0).rgb;
    let w = textureLoad(input_tex, clamp(coord + vec2<i32>(-1, 0), vec2<i32>(0), max_c), 0).rgb;

    let min_rgb = min(c.rgb, min(min(n, s), min(e, w)));
    let max_rgb = max(c.rgb, max(max(n, s), max(e, w)));
    let local_contrast = clamp(max_rgb - min_rgb, vec3<f32>(0.0), vec3<f32>(1.0));
    let weight = clamp(params.intensity, 0.0, 1.0) * (1.0 - local_contrast * 0.5);

    let neighbors = (n + s + e + w) * 0.25;
    let sharpened = clamp(c.rgb + (c.rgb - neighbors) * weight, vec3<f32>(0.0), vec3<f32>(1.0));
    textureStore(output_tex, coord, vec4<f32>(sharpened, c.a));
}
