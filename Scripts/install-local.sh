#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building Lunar (release)..."
TMPDIR=/tmp CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache swift build -c release --disable-sandbox

echo "==> Packaging Lunar.app..."
./Scripts/package.sh
./Scripts/verify.sh

echo "==> Installing to /Applications/Lunar.app (keeping all user data)..."
rm -rf /Applications/Lunar.app
cp -R "${ROOT_DIR}/Lunar.app" /Applications/Lunar.app
touch /Applications/Lunar.app
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Lunar.app

echo "==> Done! Reopen /Applications/Lunar.app to run the latest build."
