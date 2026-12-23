# Lunar.

A quiet, ultra-lightweight native macOS browser built for Apple Silicon with **Swift 6, SwiftUI, AppKit, WebKit, and Metal**.

Zero Electron. Zero Chromium. Zero third-party runtime dependencies. Zero AI bloat.

- **App bundle:** `4.2 MB` total (`3.0 MB` native `arm64` binary)
- **Measured base process footprint:** `70 MB` (`0.0%` idle CPU) in a same-Mac snapshot check
- **Design language:** Native macOS 26+ **Liquid Glass** & **San Francisco Pro**
- **License:** Apache 2.0

---

## Install Lunar

> [!WARNING]
> **Gatekeeper Disclaimer (for `.dmg` downloads)**
> Lunar is open-source and ad-hoc signed rather than notarized with a paid Apple Developer ID. macOS Gatekeeper may show a *"Lunar cannot be verified"* warning when opening the `.dmg` build. You can inspect every line of source code right here, build from source (Option 1), or bypass Gatekeeper safely after dragging to Applications (Option 2).

### Option 1 — Build from source & codesign (recommended)

Copy and paste this single command in Terminal:

```bash
git clone https://github.com/mylinuxmailbox-code/Lunar.git && cd Lunar && chmod +x build.sh Scripts/package.sh Scripts/verify.sh && ./build.sh && cp -R Lunar.app /Applications/Lunar.app && open /Applications/Lunar.app
```

Requirements: macOS 26+ on Apple Silicon (`arm64`) with Swift Command Line Tools (`swift build -c release`). No Xcode GUI required.

### Option 2 — Install via `.dmg` (constellation drag-to-Applications)

Download `Lunar.dmg` from the [Releases](https://github.com/mylinuxmailbox-code/Lunar/releases) page, drag **Lunar.app** along the constellation into **Applications**, and if macOS Gatekeeper blocks first launch, run:

```bash
xattr -cr /Applications/Lunar.app && open /Applications/Lunar.app
```

*(Or Right-Click `Lunar.app` → **Open** → **Open**.)*

---

## Features
- **Native Liquid Glass Chrome**: Dedicated non-overlapping top bar capsules (`Sidebar`, `Back`, `Forward`, `Address/Search`, `Downloads` circle, `New Tab`, `Command Palette`, `Settings`), pure monochrome SF Symbols, pure **San Francisco Pro**.
- **Streamlined Start Screen**: Shows `Lunar.` with a centered `Search anything` capsule regardless of chosen search engine (`DuckDuckGo`, `Google`, `Bing`, `Brave Search`, `Ecosia`).
- **Stealth Mode (`⌘⇧N` or bottom-right eye toggle)**: Eyes closed (`eye.slash`) → click to open (`eye`) with an isolated `WKWebsiteDataStore.nonPersistent()` and random short phrases (`"Stealth time?"`, `"Off the record."`, `"Vanish mode."`). Clicking again closes the Stealth tab and destroys the temporary store when last.
- **Custom Scrollable Workspaces**: `Main`, `Work`, `Dev`, plus **`+`** to create, scroll through, persist, and delete custom workspaces with isolated `WKWebsiteDataStore` instances.
- **Privacy Shield & Optional Integrations**: `WKContentRuleList` tracker blocking with persistent lookup caching, tracking parameter stripping, cookie & site-data clearing, plus optional detection/download handoffs for **uBlock Origin Lite** (Mac App Store), **Proton VPN**, and **Bitwarden**.
- **Event-Driven Downloads (`⌘J`)**: Native `WKDownloadDelegate` progress tracking with zero polling, collision-safe filenames, cancel, open, and Reveal in Finder.
- **Focus Mode (`⌘⇧F`)**: Hides all chrome for distraction-free browsing.
- **Optional Performance Center (`⌘K` → Performance Center)**: On-demand sampling only — zero background polling timers.
- **Metal & Video Engine**: Runtime-compiled MSL shaders (`Shaders.metal`), CAS sharpening modes, ultrawide detection, and optional MetalFX spatial upscaling.
- **Pure Appearance**: Native **`System` / `Light` / `Dark`** only (no theme CSS overrides).

## Keyboard Shortcuts
| Shortcut | Action |
| --- | --- |
| `⌘T` | New Tab |
| `⌘⇧N` | New Stealth Tab |
| `⌘W` | Close Tab |
| `⌘L` | Focus Address Bar |
| `⌘S` | Toggle Sidebar |
| `⌘K` | Quick Actions / Command Palette |
| `⌘J` | Downloads |
| `⌘⇧F` | Toggle Focus Mode |
| `⌘,` | Settings |
| `⌘R` | Reload |
| `⌘[` / `⌘]` | Back / Forward |

## Build & Verify
```bash
./build.sh
swift test -c release -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
./Scripts/verify.sh
./Scripts/make-dmg.sh
```

## License
Apache License 2.0 — see [LICENSE](LICENSE).
