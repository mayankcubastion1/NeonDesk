#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/home"

APP_SRC=("$ROOT"/Sources/NeonDesk/*.swift)
APP_SRC=("${APP_SRC[@]:#*/main.swift}")

swiftc -Onone \
  -target arm64-apple-macos14.0 \
  -sdk "$(xcrun --show-sdk-path)" \
  -framework AppKit -framework Cocoa -framework ServiceManagement \
  -framework IOKit -framework Carbon -framework CoreGraphics -framework QuartzCore \
  -o "$WORK/neondesk-tests" \
  "$ROOT"/Sources/NeonDeskCore/*.swift "${APP_SRC[@]}" "$ROOT/Tests/main.swift"

NEONDESK_HOME="$WORK/home" "$WORK/neondesk-tests"

# The real --write-stills path, in an isolated home.
APP="$ROOT/build/NeonDesk.app/Contents/MacOS/NeonDesk"
if [[ -x "$APP" ]]; then
  STILL="$WORK/home/Pictures/NeonDesk/wallpaper-1920x1080.png"
  NEONDESK_HOME="$WORK/home" "$APP" --write-stills
  NEUTRAL="$(shasum "$STILL")"
  echo '{"displayName":"Test Profile","setupCompleted":true}' > "$WORK/home/Library/Application Support/NeonDesk/settings.json"
  NEONDESK_HOME="$WORK/home" "$APP" --write-stills
  [[ "$NEUTRAL" != "$(shasum "$STILL")" ]] || { echo "FAIL: --write-stills ignored settings"; exit 1; }
  echo "--write-stills uses stored settings"
fi
