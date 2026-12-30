# Lunar for Windows (C++20 + CMake + Win32)(DEPRECATED!! WILL NOT GET UPDATED ANYMORE)

Zero-dependency **C++20** port of **Lunar** for Windows 10/11 (no Metal, no WebKit, no Swift-on-Windows toolchain).

## What's Included
- **`lunar_core` (static library):**
  - Search engines (`DuckDuckGo`, `Google`, `Bing`, `Brave Search`, `Ecosia`)
  - URL resolver & tracking-parameter stripper (`utm_*`, `fbclid`, `gclid`, etc.)
  - Multiple isolated profiles (`%APPDATA%\Lunar\state.txt`) with **Google**, **Apple ID**, and **Proton Mail** account links
  - History (capped at `500`, strictly skipped in Stealth Mode)
  - Named Bookmark Lists (separate from history) & Starred Websites
  - Custom `Ctrl+Alt+<Key>` website shortcuts
  - Ranked omnibox suggestions across History, Starred, and Bookmark Lists
  - Vertical / Horizontal tab layout preference
- **`LunarWindows.exe` (Win32 shell):**
  - Native Windows window with toolbar (`<`, `>`, `R`, Address Bar with `Ctrl+L` select-all, `*` Star, `Go`), Windows 11 dark titlebar attribute (`DwmSetWindowAttribute`), Edge **WebView2** runtime detection, and `Ctrl+Alt+<Key>` shortcut dispatch.
- **`lunar_core_tests` (CTest):** Full unit test coverage compiled & verified on both macOS Clang and Windows MSVC.

## Build on Windows 11
```powershell
cd Windows
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
ctest --test-dir build -C Release --output-on-failure
.\build\Release\LunarWindows.exe
```

## Build & Test Core on macOS / Linux
```bash
cd Windows
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
ctest --test-dir build --output-on-failure
./build/LunarWindows
```
