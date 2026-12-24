# Lunar for Windows (Swift-on-Windows Core + Win32 Host)

Lightweight cross-platform Swift port of **Lunar** with **zero Metal**, **zero WebKit**, and **zero SwiftUI** dependencies.

## What's Included Now
- **`LunarWindowsCore`** (100% pure `Foundation`):
  - Search engine & URL resolver (`DuckDuckGo`, `Google`, `Bing`, `Brave Search`, `Ecosia`)
  - Tracking-parameter stripping (`utm_*`, `fbclid`, `gclid`, etc.)
  - Multi-profile persistence (`%APPDATA%\Lunar\profiles.json`) with **Google**, **Apple ID**, and **Proton Mail** links
  - History (capped at `500`, skipped in Stealth Mode)
  - Named Bookmark Lists (separate from history) & Starred Websites
  - Custom `Ctrl+Alt+<Key>` website shortcuts
  - Vertical / Horizontal tab layout preference
- **`LunarWindowsApp`** (`WinSDK` Win32 host shell):
  - Native Windows window creation & automatic Microsoft Edge **WebView2** runtime detection.
- **GitHub Actions CI**: `.github/workflows/windows-build.yml` compiles & tests on `windows-latest`.

## Next Step (WebView2 Engine Embedding)
To embed full web rendering inside the Win32 window on Windows 11, wire `ICoreWebView2Controller` from the Microsoft Edge WebView2 SDK into `Sources/LunarWindowsApp/main.swift`.

## Build on Windows 11
Requirements: Swift 6 toolchain for Windows + Visual Studio Build Tools (C++ desktop workload) + Microsoft Edge WebView2 Runtime.

```powershell
cd Windows
swift test -c release
swift build -c release
.\.build\release\LunarWindows.exe
```
