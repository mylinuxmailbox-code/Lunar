#!/usr/bin/env bash
set -euo pipefail

# Compiles lunar-android-jni (sharing Linux/crates/lunar-core) into Android JNI .so libraries.
# Requires: rustup targets (aarch64-linux-android, x86_64-linux-android), cargo-ndk, and Android NDK.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${ROOT_DIR}/rust-jni"

NDK_DIR="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-${ANDROID_NDK_LATEST_HOME:-}}}"
if [[ -z "${NDK_DIR}" ]]; then
  for candidate in \
    "${ANDROID_HOME:-}/ndk/"* \
    "/usr/local/lib/android/sdk/ndk/"* \
    "${ANDROID_SDK_ROOT:-}/ndk/"*; do
    if [[ -d "${candidate}/toolchains/llvm/prebuilt" ]]; then
      NDK_DIR="${candidate}"
    fi
  done
fi

if [[ -z "${NDK_DIR}" || ! -d "${NDK_DIR}" ]]; then
  echo "Unable to locate an Android NDK. Set ANDROID_NDK_HOME or ANDROID_NDK_ROOT." >&2
  exit 1
fi

export ANDROID_NDK_HOME="${NDK_DIR}"
export ANDROID_NDK_ROOT="${NDK_DIR}"

cargo ndk \
  -t arm64-v8a \
  -t x86_64 \
  -o "${ROOT_DIR}/app/src/main/jniLibs" \
  build --release

ls -lh "${ROOT_DIR}/app/src/main/jniLibs/"*/liblunar_android.so
