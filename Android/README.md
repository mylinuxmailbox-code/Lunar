# Lunar for Android (Kotlin + Jetpack Compose + Rust JNI + AGSL)

Native, ultra-lightweight Android port of **Lunar**:
- **Kotlin + Jetpack Compose + `android.webkit.WebView`**: minimal overhead, native lifecycle, `shouldInterceptRequest` 77-domain ad blocking, cosmetic CSS hiding, Stealth cookie isolation, and immediate WebView teardown on close.
- **Rust (`lunar-core` via JNI)**: shares `Linux/crates/lunar-core` directly (`opt-level="z"`, LTO, stripped `liblunar_android.so` for `arm64-v8a` & `x86_64`).
- **AGSL (`LiquidGlassShader.kt`)**: Android 13+ (API 33+) native `RuntimeShader` porting Lunar's SDF rounded capsules, Snell bevel refraction, and monochrome specular rim, with clean fallback on Android 10–12 (API 29–32).

## Open & Test in Android Studio
1. Install Android NDK in Android Studio (**SDK Manager → SDK Tools → NDK (Side by side)**).
2. Add Rust Android targets & `cargo-ndk` once:
   ```bash
   rustup target add aarch64-linux-android x86_64-linux-android
   cargo install cargo-ndk
   ```
3. Build `liblunar_android.so`:
   ```bash
   cd Android
   chmod +x build-rust-jni.sh
   ./build-rust-jni.sh
   ```
4. In **Android Studio**: **File → Open** → select `/Users/vihaang/Lunar/Android` → Run on Emulator or physical Android device (`minSdk 29`, `targetSdk 35`).

## Automated APK Build
`.github/workflows/build-android.yml` builds `liblunar_android.so` (`arm64-v8a` + `x86_64`) and packages a ready-to-install APK automatically on GitHub Actions.
