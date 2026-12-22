#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Lunar"
BUNDLE_ID="com.lunar.browser"
VERSION="1.0.0"
BUILD_NUMBER="1"
MIN_MACOS="26.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

BIN_DIR="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"
EXECUTABLE_PATH="${BIN_DIR}/${APP_NAME}"
CLI_PATH="${BIN_DIR}/lunar-theme-cli"

if [[ ! -x "${EXECUTABLE_PATH}" ]]; then
    echo "Error: Lunar binary not found at ${EXECUTABLE_PATH}" >&2
    exit 1
fi

APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${EXECUTABLE_PATH}" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"

if [[ -x "${CLI_PATH}" ]]; then
    cp "${CLI_PATH}" "${MACOS_DIR}/lunar-theme-cli"
    chmod +x "${MACOS_DIR}/lunar-theme-cli"
fi

# Copy SwiftPM resource bundles (contains Shaders.metal) into Contents/Resources
for bundle in "${BIN_DIR}"/*.bundle; do
    if [[ -d "${bundle}" ]]; then
        cp -R "${bundle}" "${RESOURCES_DIR}/"
    fi
done

if [[ -f "${ROOT_DIR}/Resources/Assets/AppIcon.icns" ]]; then
    cp "${ROOT_DIR}/Resources/Assets/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>${MIN_MACOS}</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Lunar uses ScreenCaptureKit only when MetalFX video upscaling or post-processing is enabled by you.</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Lunar Theme Archive</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.lunar.theme</string>
                <string>com.profari.theme</string>
            </array>
        </dict>
    </array>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>com.lunar.theme</string>
            <key>UTTypeDescription</key>
            <string>Lunar Theme Archive</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.zip-archive</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>lunartheme</string>
                </array>
            </dict>
        </dict>
    </array>
    <key>UTImportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>com.profari.theme</string>
            <key>UTTypeDescription</key>
            <string>Legacy ProFari Theme Archive</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.zip-archive</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>profaritheme</string>
                </array>
            </dict>
        </dict>
    </array>
</dict>
</plist>
EOF

plutil -lint "${CONTENTS_DIR}/Info.plist"
codesign --force --deep --sign "${CODESIGN_IDENTITY:--}" "${APP_BUNDLE}"
codesign --verify --deep --strict "${APP_BUNDLE}"
file "${MACOS_DIR}/${APP_NAME}"
echo "==> Packaged ${APP_BUNDLE}"
