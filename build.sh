#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "==> Building Lunar & lunar-theme-cli (release)..."
swift build -c release ${SWIFT_BUILD_FLAGS:-}

echo "==> Packaging Lunar.app..."
"${SCRIPT_DIR}/Scripts/package.sh"
