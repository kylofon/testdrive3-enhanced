#!/usr/bin/env bash
set -euo pipefail

# Build a Linux AppImage for Test Drive III Enhanced.
#
# Prerequisites:
#   - CMake 3.24+, a C11/C++17 compiler, Ninja or Make
#   - SDL3 development files
#   - wxWidgets 3.2 development files for the launcher (optional; use --no-launcher)
#   - linuxdeploy (or linuxdeploy-x86_64.AppImage) in PATH
#   - appimagetool in PATH (unless linuxdeploy produces the AppImage directly)
#   - For widest compatibility, run on an old glibc baseline (not a very recent distro)
#
# Usage:
#   packaging/linux/build-appimage.sh [--no-launcher] [--build-dir DIR] [--appdir DIR] [--output DIR]
#
# The resulting AppImage packages the port binaries/runtime only. Original TD3 game
# files are not included; point the app at your Game directory at runtime.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD_DIR="$ROOT_DIR/build-appimage"
APPDIR="$ROOT_DIR/build-appimage/AppDir"
OUTPUT_DIR="$ROOT_DIR/dist"
WITH_LAUNCHER=1
JOBS="${JOBS:-$(command -v nproc >/dev/null 2>&1 && nproc || echo 4)}"

usage() {
  sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-launcher) WITH_LAUNCHER=0; shift ;;
    --build-dir) BUILD_DIR="$2"; shift 2 ;;
    --appdir) APPDIR="$2"; shift 2 ;;
    --output) OUTPUT_DIR="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required command: $1" >&2; exit 1; }
}

need_cmd cmake
LINUXDEPLOY=""
for c in linuxdeploy linuxdeploy-x86_64.AppImage; do
  if command -v "$c" >/dev/null 2>&1; then LINUXDEPLOY="$c"; break; fi
done
if [[ -z "$LINUXDEPLOY" ]]; then
  echo "Missing linuxdeploy (or linuxdeploy-x86_64.AppImage) in PATH." >&2
  echo "See https://github.com/linuxdeploy/linuxdeploy" >&2
  exit 1
fi

GENERATOR_ARGS=()
if command -v ninja >/dev/null 2>&1; then
  GENERATOR_ARGS=(-G Ninja)
fi

TD3E_LAUNCHER=OFF
if [[ $WITH_LAUNCHER -eq 1 ]]; then
  TD3E_LAUNCHER=ON
fi

VERSION="$(sed -n 's/^#define TD3E_VERSION "\([^"]*\)".*/\1/p' "$ROOT_DIR/launcher/version.h" | head -1)"
VERSION="${VERSION:-0.0.0}"
export VERSION

ARCH="${ARCH:-$(uname -m)}"
export ARCH

echo "==> Configuring ($BUILD_DIR, launcher=$TD3E_LAUNCHER)"
cmake -S "$ROOT_DIR" -B "$BUILD_DIR" \
  "${GENERATOR_ARGS[@]}" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DTD3E_LAUNCHER="$TD3E_LAUNCHER"

echo "==> Building"
cmake --build "$BUILD_DIR" -j "$JOBS"

echo "==> Installing into AppDir"
rm -rf "$APPDIR"
cmake --install "$BUILD_DIR" --prefix "$APPDIR/usr"

# Ensure a stable launcher command name for the .desktop file.
if [[ "$TD3E_LAUNCHER" == "ON" && -x "$APPDIR/usr/bin/Test Drive III Enhanced" && ! -e "$APPDIR/usr/bin/testdrive3-enhanced-launcher" ]]; then
  ln -s "Test Drive III Enhanced" "$APPDIR/usr/bin/testdrive3-enhanced-launcher"
fi

# Ensure desktop/icon are present even when install rules are older.
install -Dm644 "$ROOT_DIR/packaging/linux/testdrive3-enhanced.desktop" \
  "$APPDIR/usr/share/applications/testdrive3-enhanced.desktop"
install -Dm644 "$ROOT_DIR/packaging/linux/testdrive3-enhanced.png" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps/testdrive3-enhanced.png"

# For a game-only AppImage, point the desktop entry at the game binary.
if [[ "$TD3E_LAUNCHER" != "ON" ]]; then
  sed -i \
    -e 's|^Exec=testdrive3-enhanced-launcher$|Exec=testdrive3-enhanced|' \
    -e 's|^TryExec=testdrive3-enhanced-launcher$|TryExec=testdrive3-enhanced|' \
    "$APPDIR/usr/share/applications/testdrive3-enhanced.desktop"
fi

# linuxdeploy expects the desktop file/icon in the AppDir root in some workflows;
# keep canonical copies in usr/share and also provide top-level links/copies.
cp -f "$APPDIR/usr/share/applications/testdrive3-enhanced.desktop" "$APPDIR/testdrive3-enhanced.desktop"
cp -f "$APPDIR/usr/share/icons/hicolor/256x256/apps/testdrive3-enhanced.png" "$APPDIR/testdrive3-enhanced.png"

mkdir -p "$OUTPUT_DIR"

echo "==> Creating AppImage"
# For the wxGTK launcher, linuxdeploy-plugin-gtk is usually required.
# If available in PATH as linuxdeploy-plugin-gtk.sh, pass --plugin gtk.
DEPLOY_ARGS=(
  --appdir "$APPDIR"
  --desktop-file "$APPDIR/usr/share/applications/testdrive3-enhanced.desktop"
  --icon-file "$APPDIR/usr/share/icons/hicolor/256x256/apps/testdrive3-enhanced.png"
  --output appimage
)
if [[ "$TD3E_LAUNCHER" == "ON" && -x "$APPDIR/usr/bin/testdrive3-enhanced-launcher" ]]; then
  DEPLOY_ARGS+=( --executable "$APPDIR/usr/bin/testdrive3-enhanced-launcher" )
  DEPLOY_ARGS+=( --executable "$APPDIR/usr/bin/testdrive3-enhanced" )
  export DEPLOY_GTK_VERSION="${DEPLOY_GTK_VERSION:-3}"
  if command -v linuxdeploy-plugin-gtk.sh >/dev/null 2>&1; then
    DEPLOY_ARGS+=( --plugin gtk )
  else
    echo "Warning: linuxdeploy-plugin-gtk.sh not found; wxGTK bundling may be incomplete." >&2
  fi
else
  DEPLOY_ARGS+=( --executable "$APPDIR/usr/bin/testdrive3-enhanced" )
fi

( cd "$OUTPUT_DIR" && "$LINUXDEPLOY" "${DEPLOY_ARGS[@]}" )

echo "==> Done. AppImage(s) in $OUTPUT_DIR"
