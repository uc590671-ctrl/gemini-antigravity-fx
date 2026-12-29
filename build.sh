#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
ARCH="$(uname -m)"
APP_NAME="Gemini & Antigravity FX.app"
APP_BUNDLE="$ROOT/Build/$APP_NAME"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS" "$RESOURCES"

echo "Compiling Swift + Metal binary ($ARCH, release optimization)..."
swiftc -O \
    -target "${ARCH}-apple-macosx14.0" \
    -framework AppKit \
    -framework Metal \
    -framework MetalKit \
    -framework QuartzCore \
    -framework CoreGraphics \
    -framework ImageIO \
    -framework UniformTypeIdentifiers \
    "$ROOT/Sources/Greeting.swift" \
    "$ROOT/Sources/Knot.swift" \
    "$ROOT/Sources/Prism.swift" \
    "$ROOT/Sources/Shaders.swift" \
    "$ROOT/Sources/CalligraphyPath.swift" \
    "$ROOT/Sources/FXRenderer.swift" \
    "$ROOT/Sources/Settings.swift" \
    "$ROOT/Sources/OverlayController.swift" \
    "$ROOT/Sources/ControlPanel.swift" \
    "$ROOT/Sources/AppDelegate.swift" \
    "$ROOT/Sources/main.swift" \
    -o "$MACOS/GeminiAntigravityFX"

echo "Bundling resources & Info.plist..."
cp "$ROOT/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT/Assets/AppIcon.icns" "$RESOURCES/AppIcon.icns"
cp "$ROOT/Assets/gemini_albedo.png" "$RESOURCES/gemini_albedo.png"
cp "$ROOT/Assets/gemini_color.png" "$RESOURCES/gemini_color.png"
cp "$ROOT/Assets/gemini_sdf_rgba16f.bin" "$RESOURCES/gemini_sdf_rgba16f.bin"
cp "$ROOT/Assets/antigravity_albedo.png" "$RESOURCES/antigravity_albedo.png"
cp "$ROOT/Assets/antigravity_color.png" "$RESOURCES/antigravity_color.png"
cp "$ROOT/Assets/antigravity_sdf_rgba16f.bin" "$RESOURCES/antigravity_sdf_rgba16f.bin"

cp "$ROOT"/Assets/*_lens.bin "$ROOT"/Assets/*_prism.png "$ROOT"/Assets/*_classic.png "$RESOURCES/"

echo "Signing app bundle (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built successfully: $APP_BUNDLE"
