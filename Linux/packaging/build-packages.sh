#!/usr/bin/env bash
set -euo pipefail

# Packages Lunar Linux binary into .deb, .rpm, and .AppImage for x86_64 or aarch64.
# Usage: ./packaging/build-packages.sh <version> <arch: x86_64|aarch64> <binary-path> <out-dir>

VERSION="${1:?version required (e.g. 1.2.0)}"
ARCH="${2:?arch required (x86_64 or aarch64)}"
BIN_PATH="${3:?path to lunar-linux binary required}"
OUT_DIR="${4:?output directory required}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "${OUT_DIR}"

if [[ "${ARCH}" == "aarch64" ]]; then
    DEB_ARCH="arm64"
    RPM_ARCH="aarch64"
else
    DEB_ARCH="amd64"
    RPM_ARCH="x86_64"
fi

# 1. Debian / Ubuntu (.deb)
DEB_ROOT="/tmp/lunar-deb-${DEB_ARCH}"
rm -rf "${DEB_ROOT}"
mkdir -p "${DEB_ROOT}/DEBIAN" "${DEB_ROOT}/usr/bin" "${DEB_ROOT}/usr/share/applications"
cp "${BIN_PATH}" "${DEB_ROOT}/usr/bin/lunar-linux"
chmod 755 "${DEB_ROOT}/usr/bin/lunar-linux"
cp "${ROOT_DIR}/packaging/lunar.desktop" "${DEB_ROOT}/usr/share/applications/lunar.desktop"

cat > "${DEB_ROOT}/DEBIAN/control" <<EOF
Package: lunar-browser
Version: ${VERSION}
Section: web
Priority: optional
Architecture: ${DEB_ARCH}
Depends: libgtk-4-1, libwebkitgtk-6.0-4
Maintainer: Lunar <https://github.com/mylinuxmailbox-code/Lunar>
Description: Ultra-lightweight native Linux browser written in Rust
 Native Linux browser using Rust, WGPU/WGSL Liquid Glass shaders, and WebKitGTK 6.0.
EOF

dpkg-deb --build "${DEB_ROOT}" "${OUT_DIR}/lunar_${VERSION}_${DEB_ARCH}.deb"
rm -rf "${DEB_ROOT}"

# 2. Fedora / RHEL / openSUSE (.rpm)
if command -v rpmbuild >/dev/null 2>&1; then
    RPM_TOP="/tmp/lunar-rpm-${RPM_ARCH}"
    rm -rf "${RPM_TOP}"
    mkdir -p "${RPM_TOP}"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
    cp "${BIN_PATH}" "${RPM_TOP}/SOURCES/lunar-linux"
    cp "${ROOT_DIR}/packaging/lunar.desktop" "${RPM_TOP}/SOURCES/lunar.desktop"

    cat > "${RPM_TOP}/SPECS/lunar.spec" <<EOF
Name:           lunar-browser
Version:        ${VERSION}
Release:        1
Summary:        Ultra-lightweight native Linux browser written in Rust
License:        Apache-2.0
URL:            https://github.com/mylinuxmailbox-code/Lunar
Requires:       gtk4, webkitgtk6.0

%description
Native Linux browser built with Rust, WGPU/WGSL Liquid Glass shaders, and WebKitGTK 6.0.

%install
mkdir -p %{buildroot}/usr/bin %{buildroot}/usr/share/applications
install -m 755 %{_sourcedir}/lunar-linux %{buildroot}/usr/bin/lunar-linux
install -m 644 %{_sourcedir}/lunar.desktop %{buildroot}/usr/share/applications/lunar.desktop

%files
/usr/bin/lunar-linux
/usr/share/applications/lunar.desktop
EOF

    rpmbuild --define "_topdir ${RPM_TOP}" -bb "${RPM_TOP}/SPECS/lunar.spec"
    find "${RPM_TOP}/RPMS" -name '*.rpm' -exec cp {} "${OUT_DIR}/lunar-${VERSION}-1.${RPM_ARCH}.rpm" \;
    rm -rf "${RPM_TOP}"
fi

# 3. Universal AppImage (.AppImage)
if command -v appimagetool >/dev/null 2>&1; then
    APPDIR="/tmp/lunar-appdir-${ARCH}"
    rm -rf "${APPDIR}"
    mkdir -p "${APPDIR}/usr/bin"
    cp "${BIN_PATH}" "${APPDIR}/usr/bin/lunar-linux"
    chmod 755 "${APPDIR}/usr/bin/lunar-linux"
    cp "${ROOT_DIR}/packaging/lunar.desktop" "${APPDIR}/lunar.desktop"
    cat > "${APPDIR}/AppRun" <<'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "$0")")"
exec "${HERE}/usr/bin/lunar-linux" "$@"
EOF
    chmod 755 "${APPDIR}/AppRun"
    # Minimal placeholder 1x1 icon if none provided so appimagetool succeeds cleanly
    printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82' > "${APPDIR}/lunar.png"
    ARCH="${ARCH}" appimagetool --appimage-extract-and-run "${APPDIR}" "${OUT_DIR}/Lunar-${VERSION}-${ARCH}.AppImage"
    rm -rf "${APPDIR}"
fi

ls -lh "${OUT_DIR}"
