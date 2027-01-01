# Lunar.

A quiet, ultra-lightweight native browser for **macOS** (**Swift 6 + SwiftUI + Liquid Glass + WebKit + Metal**), **Linux** (**Rust + WGPU/WGSL + GTK4 + WebKitGTK 6.0**), and **Android** (**Kotlin + Jetpack Compose + Rust JNI + AGSL**).

Zero Electron. Zero Chromium. Zero AI bloat.

> [!IMPORTANT]
> **Lunar for Linux (Rust)** is live (`x86_64` & `aarch64` `.deb`, `.rpm`, `.AppImage`) in [linux-v1.2.0](https://github.com/mylinuxmailbox-code/Lunar/releases/tag/linux-v1.2.0).
>
> **Lunar for Android (Kotlin + Rust JNI + AGSL · Preview)** is available as a debug APK in [android-v1.2.0](https://github.com/mylinuxmailbox-code/Lunar/releases/tag/android-v1.2.0) — built for device testing.
>
> **Windows is dead & deprecated:** The archived C++20 Windows port (`Windows/`) is a lightweight launcher/companion shell (`ShellExecuteW`) rather than an embedded browser, is permanently deprecated, and **will never receive updates again**. Active development is strictly **macOS**, **Linux**, and **Android**.

- **Website:** https://lunar-browser.lunarmac.workers.dev
- **macOS bundle:** `~4.2 MB` total (`arm64` native binary, `~70 MB` base footprint snapshot, `0.0%` idle CPU)
- **Linux Rust core:** `~312 KB` stripped LTO binary (`opt-level="z"`, `0` external deps in `lunar-core`), native GTK4 + WebKitGTK 6.0 UI (`lunar-gpu` contains WGSL shader sources)
- **Android (Preview):** Kotlin + Jetpack Compose + shared Rust `lunar-core` JNI + Android 13+ AGSL `RuntimeShader` (uses a single `WebView` with best-effort cookie/history separation)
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

## Install Lunar on Android (Kotlin + Rust JNI + AGSL · Untested)

> [!NOTE]
> **Untested Preview:** Compiled on GitHub Actions (`arm64-v8a` + `x86_64`, `minSdk 29`, AGSL Liquid Glass shader on Android 13+ / API 33+), not yet tested on physical hardware. Ready for sideloading or BrowserStack testing.

- **Direct APK:** [Lunar-Android-1.2.0.apk](https://github.com/mylinuxmailbox-code/Lunar/releases/download/android-v1.2.0/Lunar-Android-1.2.0.apk) ([android-v1.2.0 Release](https://github.com/mylinuxmailbox-code/Lunar/releases/tag/android-v1.2.0))
- **Build from source:** See [Android/README.md](Android/README.md) (`./build-rust-jni.sh` + `gradle assembleDebug`).

---

## Windows (Deprecated & Discontinued)

> [!CAUTION]
> **Windows is dead and deprecated.** The archived C++20 Windows port in [`Windows/`](Windows/README.md) compiles and works as-is, **but is permanently discontinued and will never be updated again**. Use **macOS** or **Linux**.

---

## Features
- **macOS (Primary):** Native SwiftUI + Liquid Glass chrome (`SF Pro`), vertical/horizontal tabs, workspaces, Stealth ephemeral sessions (`WKWebsiteDataStore.nonPersistent()`), `76`-domain WebKit `WKContentRuleList` tracker/ad blocker + `24` cosmetic selectors, tracking-parameter stripping, native download manager with Gatekeeper quarantine, profiles (`500`-entry capped history, bookmark lists, stars, custom shortcuts), and `WKWebExtensionController` support.
- **Linux (Rust + GTK4 + WebKitGTK 6.0):** Native GTK4/WebKitGTK browser sharing `lunar-core` (ad blocker + `UserContentFilterStore`, cosmetic CSS, interactive tab bar, ephemeral `NetworkSession::new_ephemeral()` Stealth window with nav bar, history/stars). Note: `.AppImage` expects system GTK4/WebKitGTK libraries on the host; `lunar-gpu` contains WGSL shader sources not yet composited into the GTK4 window.
- **Android (Preview):** Kotlin + Jetpack Compose + shared Rust `lunar-core` JNI + Android 13+ AGSL `RuntimeShader`, system Back handling, renderer-crash recovery, and Android `DownloadManager` handoff. Note: currently uses a single `WebView` with best-effort Stealth cookie/history separation and ships as a debug preview APK.
- **Pure Appearance:** Native `System` / `Light` / `Dark` only.

## License
Apache License 2.0 — see [LICENSE](LICENSE).
