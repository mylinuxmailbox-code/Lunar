# Open-Source Attributions & Reference Policy

Lunar is built natively in Swift, SwiftUI, AppKit, WebKit, and Metal with zero copied source code from GPL/MPL browsers.

The following open-source projects were studied strictly for **architectural patterns, interaction design, and semantic token concepts**, and every corresponding Lunar feature was independently reimplemented in native Swift:

| Project | Repository | License | What Was Studied | How Lunar Uses It |
| --- | --- | --- | --- | --- |
| Helium Browser | `https://github.com/imputnet/helium` | GPL-3.0 (unique Helium code); BSD 3-Clause (upstream Chromium components) | Minimalist chrome restraint, calm typography, compact toolbar ergonomics | Independently reimplemented in native SwiftUI/AppKit (`BrowserUI`). No GPL code copied. |
| Helium Onboarding | `https://github.com/imputnet/helium-onboarding` | GPL-3.0 | Full-viewport dedicated setup canvas, single-focus step progression, tangible interactive preview cards, clean completion handoff | Independently reimplemented as a native full-screen `NSWindow` + SwiftUI onboarding flow (`OnboardingWindowController`, `OnboardingView`). No GPL code or assets copied. |
| Zen Browser | `https://github.com/zen-browser/desktop` | MPL-2.0 (desktop/Firefox base); MIT (select theme utilities) | Semantic `--zen-*` surface/border/accent token architecture, first-class vertical sidebar with workspaces, inset framed content viewport, restrained transitions | Independently reimplemented as `LunarThemeTokens` (`ThemeEngine`), `LunarDesignSystem` (`BrowserUI`), `VerticalTabSidebarView`, and `HorizontalTabBarView`. No MPL/MIT source files copied. |

## Licensing Notes
- Because Helium and `helium-onboarding` use GPL-3.0 and Zen Browser uses MPL-2.0, Lunar does **not** incorporate, link, or port their source files, Svelte components, CSS stylesheets, icons, or assets.
- All Lunar UI components, animations, shaders, and semantic color tokens are original Apache 2.0 native Swift implementations.
- If any third-party source or asset is directly reused in the future, its exact repository, file path, license, copyright header, and modification notice must be added here before merging.
