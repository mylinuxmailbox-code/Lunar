#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="${ROOT_DIR}/Lunar.app"
BG_TIFF="${ROOT_DIR}/Resources/Assets/dmg-background.tiff"
DMG_OUT="${ROOT_DIR}/Lunar.dmg"
RW_DMG="/tmp/Lunar-rw.dmg"
STAGING="/tmp/lunar-dmg-staging"
VOL_NAME="Lunar"

if [[ ! -d "${APP_BUNDLE}" ]]; then
    echo "Error: Lunar.app not found. Run ./build.sh first." >&2
    exit 1
fi

if [[ ! -f "${BG_TIFF}" ]]; then
    swift "${ROOT_DIR}/Scripts/generate-dmg-bg.swift" "${ROOT_DIR}/Resources/Assets"
fi

rm -rf "${STAGING}" "${RW_DMG}" "${DMG_OUT}"
mkdir -p "${STAGING}/.background"

cp -R "${APP_BUNDLE}" "${STAGING}/Lunar.app"
ln -s /Applications "${STAGING}/Applications"
cp "${BG_TIFF}" "${STAGING}/.background/dmg-background.tiff"

# Create read-write HFS+ DMG (standard for macOS distribution DMGs; respects Finder invisible bits cleanly)
hdiutil create -volname "${VOL_NAME}" -srcfolder "${STAGING}" -ov -fs HFS+ -format UDRW -size 60m "${RW_DMG}"

MOUNT_DIR="/Volumes/${VOL_NAME}"
if [[ -d "${MOUNT_DIR}" ]]; then
    hdiutil detach "${MOUNT_DIR}" -quiet || true
fi

hdiutil attach "${RW_DMG}" -mountpoint "${MOUNT_DIR}" -readwrite -noverify -noautoopen >/dev/null

# Style Finder window with constellation background and drag-to-Applications layout
osascript <<EOF || echo "Note: Finder layout step skipped (run interactively if needed)."
tell application "Finder"
    tell disk "${VOL_NAME}"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {240, 180, 840, 588}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:dmg-background.tiff"
        set position of item "Lunar.app" of container window to {165, 190}
        set position of item "Applications" of container window to {435, 190}
        close
        open
        update without registering applications
        delay 1
    end tell
end tell
EOF

sync
chflags hidden "${MOUNT_DIR}/.background" || true
chflags hidden "${MOUNT_DIR}/.DS_Store" || true
if command -v SetFile >/dev/null 2>&1; then
    SetFile -a V "${MOUNT_DIR}/.background" || true
    SetFile -a V "${MOUNT_DIR}/.DS_Store" || true
fi
# Remove .fseventsd so the volume stays clean
rm -rf "${MOUNT_DIR}/.fseventsd" || true
sync
hdiutil detach "${MOUNT_DIR}" -quiet
hdiutil convert "${RW_DMG}" -format UDZO -imagekey zlib-level=9 -o "${DMG_OUT}"
rm -rf "${STAGING}" "${RW_DMG}"
ls -lh "${DMG_OUT}"
echo "==> Created ${DMG_OUT}"
