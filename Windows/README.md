# Lunar for Windows (DEPRECATED / DISCONTINUED)

> [!CAUTION]
> **Deprecated & Dead:** Lunar for Windows (C++20) works as archived, **is permanently deprecated, and will never receive updates ever again**.
>
> Active platforms are **[macOS](../README.md#install-lunar-on-macos-apple-silicon--macos-26)** (Swift 6 + Liquid Glass + Metal) and **[Linux](../Linux/README.md)** (Rust + WGPU/WGSL + WebKitGTK 6.0).

---

## Archived Build Reference
Zero-dependency **C++20** port (`lunar_core` + Win32 shell + `lunar_core_tests`):

```powershell
cd Windows
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
ctest --test-dir build -C Release --output-on-failure
.\build\Release\LunarWindows.exe
```
