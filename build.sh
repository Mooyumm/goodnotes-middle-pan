#!/bin/zsh
set -euo pipefail

PROJECT_DIR="${0:A:h}"
BUILD_DIR="$PROJECT_DIR/.build"
APP_DIR="$PROJECT_DIR/Goodnotes 中键平移.app"
EXECUTABLE_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"
COMPILER_TMP_DIR="/private/tmp/goodnotes-middle-pan-build"

mkdir -p "$BUILD_DIR" "$EXECUTABLE_DIR" "$RESOURCES_DIR" "$COMPILER_TMP_DIR"

env TMPDIR="$COMPILER_TMP_DIR" CLANG_MODULE_CACHE_PATH="$COMPILER_TMP_DIR/module-cache-arm64" clang \
    -O \
    -fobjc-arc \
    -fmodules \
    -arch arm64 \
    -mmacosx-version-min=11.3 \
    -framework AppKit \
    -framework ApplicationServices \
    "$PROJECT_DIR/Sources/main.m" \
    -o "$BUILD_DIR/GoodnotesMiddlePan-arm64"

env TMPDIR="$COMPILER_TMP_DIR" CLANG_MODULE_CACHE_PATH="$COMPILER_TMP_DIR/module-cache-x86_64" clang \
    -O \
    -fobjc-arc \
    -fmodules \
    -arch x86_64 \
    -mmacosx-version-min=11.3 \
    -framework AppKit \
    -framework ApplicationServices \
    "$PROJECT_DIR/Sources/main.m" \
    -o "$BUILD_DIR/GoodnotesMiddlePan-x86_64"

lipo -create \
    "$BUILD_DIR/GoodnotesMiddlePan-arm64" \
    "$BUILD_DIR/GoodnotesMiddlePan-x86_64" \
    -output "$BUILD_DIR/GoodnotesMiddlePan"

cp "$BUILD_DIR/GoodnotesMiddlePan" "$EXECUTABLE_DIR/GoodnotesMiddlePan"
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

codesign --force --deep --sign - "$APP_DIR"
"$EXECUTABLE_DIR/GoodnotesMiddlePan" --self-test

print "Built: $APP_DIR"
