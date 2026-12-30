# Lunar for Linux (Rust + WGPU/WGSL + WebKitGTK 6.0)

Ultra-lightweight native Linux browser written in Rust with zero Electron and zero Chromium bloat.

## Why It's Fast & Light on RAM
- **Release profile**: `opt-level = "z"`, full LTO, `codegen-units = 1`, `panic = "abort"`, stripped symbols (`lunar-core` + `lunar-gpu` + CLI release binary is `312 KB`).
- **Zero-dependency core (`lunar-core`)**: pure Rust `std` only — flat TSV state persistence, bounded `500`-entry history/bookmarks, zero background polling threads.
- **Native WebKitGTK 6.0**: uses `CacheModel::DocumentViewer` in Balanced/Eco/Lite/Lite Pro modes, `NetworkSession::new_ephemeral()` for Stealth Mode, and immediate `terminate_web_process()` on tab/window close so zero audio or RAM lingers.
- **WGPU + WGSL Liquid Glass (`lunar-gpu`)**: custom SDF optical glass fragment shader (`liquid_glass.wgsl`) + CAS video sharpening compute kernel (`cas_and_luma.wgsl`), lazily initialized (0 MB GPU RAM when unused).

## Build from Source (x86_64 & aarch64)
```bash
# Ubuntu / Debian
sudo apt install libgtk-4-dev libwebkitgtk-6.0-dev pkg-config

# Fedora
sudo dnf install gtk4-devel webkitgtk6.0-devel pkgconf-pkg-config

# Arch
sudo pacman -S gtk4 webkitgtk-6.0 pkgconf

# Build & run
git clone https://github.com/mylinuxmailbox-code/Lunar.git
cd Lunar/Linux
cargo build --release --package lunar-linux --features gtk-ui
./target/release/lunar-linux
```

## Packaging (`.deb`, `.rpm`, `.AppImage`)
Built natively for **`x86_64`** and **`aarch64`** via `.github/workflows/build-linux.yml` or locally with:
```bash
./packaging/build-packages.sh 1.2.0 "$(uname -m)" target/release/lunar-linux dist
```
