#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="DisplayMenu"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"

echo "Building $APP_NAME v$VERSION (release)..."
swift build -c release --disable-sandbox --package-path "$ROOT_DIR"

BIN_PATH="$(swift build -c release --disable-sandbox --show-bin-path --package-path "$ROOT_DIR")/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_BUNDLE/Contents/Info.plist"

codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built: $APP_BUNDLE (v$VERSION)"
