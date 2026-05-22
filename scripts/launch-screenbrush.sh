#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="$ROOT_DIR/build/ScreenBrush.app"
EXECUTABLE="$APP_PATH/Contents/MacOS/ScreenBrush"

if [[ ! -x "$EXECUTABLE" ]]; then
  "$ROOT_DIR/scripts/build-app.sh"
fi

open "$APP_PATH"
