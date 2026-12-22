# Open-Source Attributions & Reference Policy

Lunar is an Apache 2.0 native macOS browser built in Swift, SwiftUI, AppKit, WebKit, and Metal.

## Classification of Reference Projects

| Project | Repository | License | Classification | What Was Studied | How Lunar Uses It |
| --- | --- | --- | --- | --- | --- |
| Helium Browser | `https://github.com/imputnet/helium` | GPL-3.0 (unique Helium code); BSD 3-Clause (upstream Chromium) | **A — Reference Only** | Minimalist chrome restraint, compact toolbar proportions, keyboard-first ergonomics | Studied interaction behavior and independently designed Lunar's native toolbar/omnibox. Zero GPL code copied. |
| Helium Onboarding | `https://github.com/imputnet/helium-onboarding` | GPL-3.0 | **B — Adaptation (Behavioral)** | Full-viewport dedicated setup canvas, single-focus step progression, persistent choices, interactive preview cards, clean completion handoff | Independently implemented as a native full-screen `NSWindow` + SwiftUI onboarding flow (`WindowManager`, `OnboardingView`). Zero GPL code, Svelte components, or assets copied. |
| Zen Browser | `https://github.com/zen-browser/desktop` | MPL-2.0 (Firefox desktop base); MIT (select utilities) | **B — Adaptation (Architectural)** | `--zen-*` semantic surface/border/accent token hierarchy, inset framed viewport, workspace-scoped vertical sidebar, restrained easing | Independently implemented as `LunarThemeTokens` (`ThemeEngine`), `LunarDesign` + `LunarAnimationEngine` (`BrowserUI`), `VerticalTabSidebarView`, and `TabBarView`. Zero MPL/MIT files copied. |

## Direct Ports (Class C)
None. GPL-3.0 (Helium / `helium-onboarding`) and MPL-2.0 (Zen Browser) carry copyleft/file-level obligations that would conflict with Lunar's Apache 2.0 license without separate legal review. All Lunar code, animations, components, and tokens are original native Swift implementations.

## Future Porting Rule
Before directly copying or translating any third-party source file or asset into Lunar:
1. Record the exact repository, file path, and license here.
2. Verify Apache 2.0 compatibility (or obtain explicit legal review).
3. Preserve copyright headers, attribution notices, and modification statements.
