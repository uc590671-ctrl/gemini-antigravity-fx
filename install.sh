#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Gemini & Antigravity FX.app"
DEST_DIR="$HOME/Applications"

"$ROOT/build.sh"

mkdir -p "$DEST_DIR"
rm -rf "$DEST_DIR/$APP_NAME"
cp -R "$ROOT/Build/$APP_NAME" "$DEST_DIR/$APP_NAME"

echo "Installed to: $DEST_DIR/$APP_NAME"
echo "Launching app..."
open "$DEST_DIR/$APP_NAME"
