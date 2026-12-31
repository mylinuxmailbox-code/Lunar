#!/usr/bin/env bash
set -euo pipefail

# Compiles lunar-android-jni (sharing Linux/crates/lunar-core) into Android JNI .so libraries.
# Requires: rustup targets (aarch64-linux-android, x86_64-linux-android), cargo-ndk, and Android NDK.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${ROOT_DIR}/rust-jni"

cargo ndk \
  -t arm64-v8a \
  -t x86_64 \
  -o "${ROOT_DIR}/app/src/main/jniLibs" \
  build --release

ls -lh "${ROOT_DIR}/app/src/main/jniLibs/"*/liblunar_android.so
