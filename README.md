# Lunar.

A quiet, ultra-lightweight native browser for **macOS** (**Swift 6 + SwiftUI + Liquid Glass + WebKit + Metal**) and **Linux** (**Rust + WGPU/WGSL + GTK4 + WebKitGTK 6.0**).

Zero Electron. Zero Chromium. Zero AI bloat.

> [!IMPORTANT]
> **Lunar for Linux (Rust) is here!** Native **`x86_64`** and **`aarch64`** builds (`.deb`, `.rpm`, `.AppImage`, and Cargo source build) are now live in [linux-v1.2.0](https://github.com/mylinuxmailbox-code/Lunar/releases/tag/linux-v1.2.0) and on the [website](https://lunar-browser.lunarmac.workers.dev/#linux).
>
> **Windows is dead & deprecated:** The experimental C++20 Windows port (`Windows/`) works as archived, is permanently deprecated, and **will never receive updates again**. Active development is strictly **macOS** and **Linux**.

- **Website:** https://lunar-browser.lunarmac.workers.dev
- **macOS bundle:** `4.2 MB` total (`3.0 MB` `arm64` binary, `~70 MB` base footprint snapshot, `0.0%` idle CPU)
- **Linux Rust core:** `312 KB` stripped LTO binary (`opt-level="z"`, `0` external deps in `lunar-core`), native WebKitGTK 6.0 + WGPU/WGSL Liquid Glass shaders
- **License:** Apache 2.0

---

## Install Lunar on Linux (Rust · `x86_64` & `aarch64`)

Prebuilt native packages from [linux-v1.2.0](https://github.com/mylinuxmailbox-code/Lunar/releases/tag/linux-v1.2.0):

| Format | x86_64 (Intel / AMD) | aarch64 (ARM64) |
| --- | --- | --- |
| **`.deb`** (Ubuntu / Debian / Mint) | [lunar_1.2.0_amd64.deb](https://github.com/mylinuxmailbox-code/Lunar/releases/download/linux-v1.2.0/lunar_1.2.0_amd64.deb) | [lunar_1.2.0_arm64.deb](https://github.com/mylinuxmailbox-code/Lunar/releases/download/linux-v1.2.0/lunar_1.2.0_arm64.deb) |
| **`.rpm`** (Fedora / RHEL / openSUSE) | [lunar-1.2.0-1.x86_64.rpm](https://github.com/mylinuxmailbox-code/Lunar/releases/download/linux-v1.2.0/lunar-1.2.0-1.x86_64.rpm) | [lunar-1.2.0-1.aarch64.rpm](https://github.com/mylinuxmailbox-code/Lunar/releases/download/linux-v1.2.0/lunar-1.2.0-1.aarch64.rpm) |
| **`.AppImage`** (Arch / Universal) | [Lunar-1.2.0-x86_64.AppImage](https://github.com/mylinuxmailbox-code/Lunar/releases/download/linux-v1.2.0/Lunar-1.2.0-x86_64.AppImage) | [Lunar-1.2.0-aarch64.AppImage](https://github.com/mylinuxmailbox-code/Lunar/releases/download/linux-v1.2.0/Lunar-1.2.0-aarch64.AppImage) |

### Build Linux from source (Cargo)
```bash
git clone https://github.com/mylinuxmailbox-code/Lunar.git && cd Lunar/Linux && cargo build --release --package lunar-linux --features gtk-ui && ./target/release/lunar-linux
```
See [Linux/README.md](Linux/README.md) for distro dependencies (`libgtk-4-dev`, `libwebkitgtk-6.0-dev`).

---

## Install Lunar on macOS (Apple Silicon · macOS 26+)

> [!WARNING]
> **Gatekeeper Disclaimer (for `.dmg` downloads)**
> Lunar is open-source and ad-hoc signed rather than notarized with a paid Apple Developer ID. macOS Gatekeeper may show a *"Lunar cannot be verified"* warning on first launch. Inspect the source, build locally (Option 1), or clear quarantine after dragging to Applications (Option 2).

### Option 1 — Build from source & codesign (recommended)
```bash
git clone https://github.com/mylinuxmailbox-code/Lunar.git && cd Lunar && chmod +x build.sh Scripts/package.sh Scripts/verify.sh && ./build.sh && cp -R Lunar.app /Applications/Lunar.app && open /Applications/Lunar.app
```

### Option 2 — Install via `.dmg`
Download `Lunar.dmg` from [Releases](https://github.com/mylinuxmailbox-code/Lunar/releases), drag **Lunar.app** into **Applications**, and if Gatekeeper blocks first launch, run:
```bash
xattr -cr /Applications/Lunar.app && open /Applications/Lunar.app
```

---

## Windows (Deprecated & Discontinued)

> [!CAUTION]
> **Windows is dead and deprecated.** The archived C++20 Windows port in [`Windows/`](Windows/README.md) compiles and works as-is, **but is permanently discontinued and will never be updated again**. Use **macOS** or **Linux**.

---

## Features (macOS & Linux)
- **Native Liquid Glass Chrome:** Non-overlapping top bar capsules, monochrome icons, pure system typography (`SF Pro` on macOS, WGPU/WGSL Liquid Glass shaders on Linux).
- **Vertical & Horizontal Tabs:** Switch anytime between a floating sidebar and a slim top tab strip.
- **Multiple Isolated Profiles:** Separate Google, Apple ID, and Proton Mail links, `500`-entry capped history (never records Stealth), named bookmark lists, starred websites, and custom keyboard shortcuts (`⌥⌘+Key` on macOS, `Ctrl+Alt+Key` on Linux). Never stores passwords.
- **Stealth Mode & Built-In Ad Blocker:** Isolated ephemeral sessions that vanish on close, `77`-domain tracker/ad blocker, `24` cosmetic selectors, and tracking-parameter stripping.
- **Lite & Lite Pro Modes:** Minimal chrome and aggressive inactive-tab hibernation for ultra-low RAM.
- **Native WebExtensions:** `WKWebExtensionController` on macOS + `manifest.json` permission auditor and pinning.
- **Pure Appearance:** Native `System` / `Light` / `Dark` only (no destructive CSS theme overrides).

## License
Apache License 2.0 — see [LICENSE](LICENSE).
