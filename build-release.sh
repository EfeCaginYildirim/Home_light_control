#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_DIR="${1:-$ROOT/build}"
cd "$ROOT"
PM_WORK="${TMPDIR:-/tmp}/WiZKontrol-SwiftPM"
PM_CACHE="$PM_WORK/cache"
PM_CONFIG="$PM_WORK/config"
PM_MODULES="$PM_WORK/module-cache"
BUILD_SCRATCH="$PM_WORK/build"
ARM_BINARY="$PM_WORK/WiZKontrol-arm64"
INTEL_BINARY="$PM_WORK/WiZKontrol-x86_64"
mkdir -p "$OUTPUT_DIR"
mkdir -p "$PM_WORK" "$PM_CACHE" "$PM_CONFIG" "$PM_MODULES"

env CLANG_MODULE_CACHE_PATH="$PM_MODULES" SWIFT_MODULECACHE_PATH="$PM_MODULES" \
  swift build --cache-path "$PM_CACHE" --config-path "$PM_CONFIG" --scratch-path "$BUILD_SCRATCH" \
  --triple arm64-apple-macosx13.0 -c release
cp "$BUILD_SCRATCH/out/Products/Release/WiZKontrol" "$ARM_BINARY"
env CLANG_MODULE_CACHE_PATH="$PM_MODULES" SWIFT_MODULECACHE_PATH="$PM_MODULES" \
  swift build --cache-path "$PM_CACHE" --config-path "$PM_CONFIG" --scratch-path "$BUILD_SCRATCH" \
  --triple x86_64-apple-macosx13.0 -c release
cp "$BUILD_SCRATCH/out/Products/Release/WiZKontrol" "$INTEL_BINARY"

APP="$OUTPUT_DIR/WiZ Kontrol.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks"

lipo -create \
  "$ARM_BINARY" \
  "$INTEL_BINARY" \
  -output "$APP/Contents/MacOS/WiZKontrol"

cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp -R "$BUILD_SCRATCH/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$APP/Contents/Frameworks/"
install_name_tool -add_rpath '@executable_path/../Frameworks' "$APP/Contents/MacOS/WiZKontrol"
codesign --force --sign - --timestamp=none "$APP"

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname 'WiZ Kontrol' -srcfolder "$STAGING" -ov -format UDZO "$OUTPUT_DIR/WiZ Kontrol.dmg"

echo "Built $APP"
echo "Created $OUTPUT_DIR/WiZ Kontrol.dmg"
