#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${ROOT_DIR}/Lunar.app"

test -x "${APP}/Contents/MacOS/Lunar"
test -x "${APP}/Contents/MacOS/lunar-theme-cli"
test -d "${APP}/Contents/Resources/Lunar_MetalEngine.bundle"
test -f "${APP}/Contents/Resources/AppIcon.icns"
plutil -lint "${APP}/Contents/Info.plist"
codesign --verify --deep --strict "${APP}"
file "${APP}/Contents/MacOS/Lunar"
echo "==> Verification passed."
