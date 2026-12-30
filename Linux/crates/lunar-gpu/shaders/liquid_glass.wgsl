// Lunar Linux — Optical Liquid Glass WGSL Fragment Shader
// Inspired by MasterKPG/rust-glass & maxbergmark/iced_glass, matching macOS 26 Liquid Glass:
// Single-layer SDF rounded capsule, Snell's-law bevel refraction, subtle dual-lobe specular rim.
// Zero neon, zero purple/cyan glows, zero glass-on-glass nesting.

struct GlassUniforms {
    resolution: vec2<f32>,
    rect_center: vec2<f32>,
    rect_half_size: vec2<f32>,
    corner_radius: f32,
    ior: f32,            // Index of refraction (e.g. 1.38 for subtle optical glass)
    tint_alpha: f32,     // Neutral surface opacity (light/dark adaptive)
    is_dark: f32,        // 1.0 = dark appearance, 0.0 = light appearance
    pointer_uv: vec2<f32>,
};

@group(0) @binding(0) var<uniform> u: GlassUniforms;
@group(0) @binding(1) var backdrop_tex: texture_2d<f32>;
@group(0) @binding(2) var backdrop_samp: sampler;

fn sd_rounded_box(p: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
    let q = abs(p) - b + vec2<f32>(r, r);
    return min(max(q.x, q.y), 0.0) + length(max(q, vec2<f32>(0.0, 0.0))) - r;
}

@fragment
fn fs_liquid_glass(@builtin(position) frag_coord: vec4<f32>) -> @location(0) vec4<f32> {
    let p = frag_coord.xy - u.rect_center;
    let dist = sd_rounded_box(p, u.rect_half_size, u.corner_radius);
    if (dist > 1.0) {
        discard;
    }

    // Analytical SDF bevel normal near capsule edge for subtle Snell refraction
    let eps = 1.5;
    let grad = vec2<f32>(
        sd_rounded_box(p + vec2<f32>(eps, 0.0), u.rect_half_size, u.corner_radius)
            - sd_rounded_box(p - vec2<f32>(eps, 0.0), u.rect_half_size, u.corner_radius),
        sd_rounded_box(p + vec2<f32>(0.0, eps), u.rect_half_size, u.corner_radius)
            - sd_rounded_box(p - vec2<f32>(0.0, eps), u.rect_half_size, u.corner_radius)
    );
    let normal = normalize(grad + vec2<f32>(1e-5, 1e-5));
    let edge_band = clamp(1.0 - abs(dist) / 10.0, 0.0, 1.0);
    let refract_offset = normal * (edge_band * (u.ior - 1.0) * 6.0) / u.resolution;

    let base_uv = frag_coord.xy / u.resolution;
    // Gentle 5-tap frosted backdrop sample with subtle edge refraction
    let px = 2.5 / u.resolution;
    let c0 = textureSample(backdrop_tex, backdrop_samp, base_uv + refract_offset).rgb;
    let c1 = textureSample(backdrop_tex, backdrop_samp, base_uv + refract_offset + vec2<f32>(px.x, 0.0)).rgb;
    let c2 = textureSample(backdrop_tex, backdrop_samp, base_uv + refract_offset - vec2<f32>(px.x, 0.0)).rgb;
    let c3 = textureSample(backdrop_tex, backdrop_samp, base_uv + refract_offset + vec2<f32>(0.0, px.y)).rgb;
    let c4 = textureSample(backdrop_tex, backdrop_samp, base_uv + refract_offset - vec2<f32>(0.0, px.y)).rgb;
    let blurred = (c0 * 2.0 + c1 + c2 + c3 + c4) / 6.0;

    let surface_tint = select(vec3<f32>(0.98, 0.98, 0.99), vec3<f32>(0.11, 0.11, 0.13), u.is_dark > 0.5);
    var color = mix(blurred, surface_tint, u.tint_alpha);

    // Restrained top specular rim & pointer sheen (strictly neutral monochrome)
    let rim = smoothstep(2.5, 0.0, abs(dist));
    let top_light = clamp(-normal.y * 0.5 + 0.5, 0.0, 1.0);
    let pointer_dist = length(base_uv - u.pointer_uv);
    let sheen = smoothstep(0.22, 0.0, pointer_dist) * 0.08;
    let rim_strength = select(0.28, 0.14, u.is_dark > 0.5);
    color += vec3<f32>(rim * top_light * rim_strength + sheen);

    let aa_alpha = clamp(1.0 - smoothstep(-0.75, 0.75, dist), 0.0, 1.0);
    return vec4<f32>(clamp(color, vec3<f32>(0.0), vec3<f32>(1.0)), aa_alpha);
}
