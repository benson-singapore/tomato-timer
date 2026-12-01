#!/usr/bin/env bash
# Builds a Release TomatoTimer.app (ad-hoc signed, Apple Silicon) and packs it into a DMG.
# Usage: scripts/build-dmg.sh [version]   (default: MARKETING_VERSION from project.yml)
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="TomatoTimer"
VERSION="${1:-$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' project.yml | head -n 1)}"
[[ -n "$VERSION" ]] || { echo "Cannot read MARKETING_VERSION from project.yml" >&2; exit 1; }

BUILD_DIR="build/release"
DIST_DIR="dist"
DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-aarch64.dmg"

rm -rf "$BUILD_DIR" "$DIST_DIR"
mkdir -p "$DIST_DIR"

xcodebuild \
  -project "$APP_NAME.xcodeproj" \
  -scheme "$APP_NAME" \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$BUILD_DIR" \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY=- \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM= \
  build

APP_PATH="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
[[ -d "$APP_PATH" ]] || { echo "App not found: $APP_PATH" >&2; exit 1; }

# Re-sign the whole bundle so resources are sealed (not just linker-signed).
codesign --force --deep --sign - "$APP_PATH"

SIGN_INFO="$(codesign -dv "$APP_PATH" 2>&1)"
echo "$SIGN_INFO"
grep -q "Signature=adhoc" <<<"$SIGN_INFO" || { echo "Expected ad-hoc signature" >&2; exit 1; }
if grep -q "Sealed Resources=none" <<<"$SIGN_INFO"; then
  echo "Resources are not sealed (linker-signed only)" >&2
  exit 1
fi
codesign --verify --deep --strict "$APP_PATH"

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP_PATH" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGING" \
  -fs HFS+ \
  -format UDZO \
  -ov \
  "$DMG_PATH"

echo "DMG=$DMG_PATH"
