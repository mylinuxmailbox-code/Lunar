//! WGSL shader bundle & lazy GPU pipeline metadata for Lunar Linux.
//! Zero GPU memory allocated until an optical glass surface or video kernel is actually invoked.

pub const LIQUID_GLASS_WGSL: &str = include_str!("../shaders/liquid_glass.wgsl");
pub const CAS_AND_LUMA_WGSL: &str = include_str!("../shaders/cas_and_luma.wgsl");

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct GlassMaterialParams {
    pub corner_radius: f32,
    pub ior: f32,
    pub tint_alpha: f32,
    pub is_dark: bool,
}

impl Default for GlassMaterialParams {
    fn default() -> Self {
        Self {
            corner_radius: 18.0,
            ior: 1.38,
            tint_alpha: 0.58,
            is_dark: true,
        }
    }
}

/// Lightweight compile-time & runtime sanity checks for embedded WGSL kernels.
pub fn verify_shaders_present() -> bool {
    LIQUID_GLASS_WGSL.contains("fn fs_liquid_glass")
        && LIQUID_GLASS_WGSL.contains("fn sd_rounded_box")
        && CAS_AND_LUMA_WGSL.contains("fn cas_sharpen_kernel")
}
