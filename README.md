# Lunar — Foundation Release 1.0

Native Apple Silicon (`arm64`) macOS 26+ browser built with **Swift 6, SwiftUI, AppKit, WKWebView, Metal, MetalFX, ScreenCaptureKit, JavaScriptCore, and Apple Foundation Models**.

Zero Electron. Zero Chromium. Zero third-party runtime dependencies.

Evolved from **ProFari** (preserved untouched at `/Users/vihaang/ProFari`).

## Key Features
- **First-Launch Onboarding**: Persistent, skippable setup for tab layout (Vertical left/right vs Horizontal), default search engine (DuckDuckGo, Google, Bing, Brave Search, Ecosia), and AI assistant personality (`Minimal`, `Balanced`, `Proactive`, `Autonomous`). Re-runnable from `View -> Run Setup Onboarding...`.
- **Dual Tab Layouts & Workspaces (`BrowserCore`)**: Vertical compact/expandable sidebar or horizontal tab bar, tab duplication, reordering, pinning, disposable tabs (`WKWebsiteDataStore.nonPersistent()`), find in page (`Cmd+F`), and isolated workspaces (`Default`, `Work`, `Development`).
- **Engine Boundary (`BrowserEngineAdapter`)**: Clean protocol boundary isolating `WKWebView` specifics from the rest of Lunar.
- **Memory Intelligence Engine (`TabLifecycleManager`)**: Full lifecycle states (`Active`, `Recently active`, `Background`, `Inactive`, `Hibernating`, `Hibernated`, `Restoring`), priority safeguards (pinned/audio/call/download tabs are never hibernated), memory-pressure triggers, and bounded LRU snapshot cache (`TabSnapshotCache`).
- **Privacy & Network Engines (`PrivacyEngine`, `NetworkEngine`)**: Tracking-parameter stripping (`utm_*`, `gclid`, `fbclid`, etc.), per-site permission rules, disposable session tracking, prefetch control, and low-bandwidth mode.
- **Metal Compute & Video Engine (`MetalEngine`, `VideoEngine`)**: Runtime-compiled MSL kernels (`detect_letterbox_bars`, `fused_cas_and_darkmode_kernel`, `tile_luminance_stats_kernel`), sharpening modes (`Off`, `Light`, `Balanced`, `Aggressive`, `Adaptive`), `MTLFXSpatialScaler` upscaling with capability fallback, ultrawide fullscreen detection, and `ScreenCaptureKit` capture.
- **`.lunartheme` Ecosystem & Legacy Import (`ThemeEngine`, `lunar-theme-cli`)**: Sandboxed `JavaScriptCore` compiler supporting both `LunarThemeSDK` and legacy `ProFariThemeSDK`, safe ZIP archive validation (path-traversal blocked), WCAG AA contrast checks, and 4 built-in themes (`Lunar OLED Obsidian`, `Tokyo Night Metal`, `Solarized Glass`, `Nordic Frost`). Accepts both `.lunartheme` and legacy `.profaritheme` archives.
- **On-Device AI Browser Agent (`AIEngine`)**: Privacy-first `FoundationModels` integration with personality modes and strict `AgentPermissions` gating.
- **Resource Intelligence Dashboard**: Adaptive Operating Modes (`Performance`, `Balanced`, `Eco`), Low Power Mode awareness, measured RAM (`task_vm_info`) and CPU time, and explicit reporting when GPU utilization is unavailable via public APIs.

## Build, Test & Run
```bash
chmod +x build.sh Scripts/package.sh Scripts/verify.sh
swift build -c release
swift test -c release -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
./build.sh
./Scripts/verify.sh
open Lunar.app
```

## Honest Technical Limitations
- **WebKit internal framebuffer**: `WKWebView` does not expose its composited page as a writable `MTLTexture`. Adaptive Dark Mode uses CSS/DOM overrides; Metal kernels run on app-owned and `ScreenCaptureKit`-captured textures.
- **Tab freezing**: macOS public WebKit API does not expose arbitrary tab freeze/thaw primitives. Lunar hibernates eligible inactive tabs by releasing their backing `WKWebView` while keeping URL, title, and workspace state.
- **GPU utilization**: macOS provides no public per-app GPU utilization API, so the Resource Intelligence Dashboard marks it unavailable instead of fabricating estimates.
- **Metal shader compilation**: Command Line Tools lacks the offline `metal` CLI compiler, so `Shaders.metal` is bundled in `Lunar_MetalEngine.bundle` and compiled at runtime via `device.makeLibrary(source:options:)`.

## License
Apache License 2.0
