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
"$ROOT/Tests/install-cycle.sh"

# No personal identity in shipped sources (bundle identifiers are kept for compatibility).
if grep -rniE 'mayank|sharma|gurgaon|gurugram|kolkata|28\.4595|77\.0266' "$ROOT/Sources" "$ROOT/scripts/install.sh" "$ROOT/scripts/uninstall.sh" "$ROOT/build.sh" \
   | grep -v 'com\.mayanksharma\.NeonDesk'; then
  echo "FAIL: legacy personal identity in sources"; exit 1
fi
if git -C "$ROOT" rev-parse >/dev/null 2>&1; then
  if git -C "$ROOT" ls-files | grep -E '(^|/)(settings\.json|transits\.json|\.env(\..*)?|state/|wallpaper-backup\.txt|dock-backup\.txt)$|(^|/)state/'; then
    echo "FAIL: local settings tracked in git"; exit 1
  fi
fi
echo "no legacy identity or tracked settings"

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

if [[ -x "$APP" ]]; then
  # A second, untouched home must not inherit the first home's profile.
  mkdir -p "$WORK/home2"
  NEONDESK_HOME="$WORK/home2" "$APP" --write-stills
  SECOND="$(shasum "$WORK/home2/Pictures/NeonDesk/wallpaper-1920x1080.png" | cut -d' ' -f1)"
  FIRST="$(shasum "$STILL" | cut -d' ' -f1)"
  [[ "$SECOND" != "$FIRST" && ! -e "$WORK/home2/Library/Application Support/NeonDesk/settings.json" ]] \
    || { echo "FAIL: homes are not isolated"; exit 1; }
  echo "second home is isolated"
fi
