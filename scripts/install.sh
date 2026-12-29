#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/state"
# Fixed per-user location, shared with the app and independent of where the repo lives.
APP_STATE="$HOME/NeonDesk/state"
BACKUP="$APP_STATE/backup"
APP_SRC="$ROOT/build/NeonDesk.app"
SAVER_SRC="$ROOT/build/NeonDesk.saver"
APP_DEST="$HOME/Applications/NeonDesk.app"
SAVER_DEST="$HOME/Library/Screen Savers/NeonDesk.saver"
STORE="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"

# Release packages ship prebuilt bundles next to the scripts folder and need no compiler.
if [[ ! -f "$ROOT/build.sh" ]]; then
  APP_SRC="$ROOT/NeonDesk.app"
  SAVER_SRC="$ROOT/NeonDesk.saver"
  if [[ ! -d "$APP_SRC" || ! -d "$SAVER_SRC" ]]; then
    echo "NeonDesk.app and NeonDesk.saver must sit next to the scripts folder." >&2
    exit 1
  fi
  if [[ "$(uname -m)" != arm64 ]]; then
    echo "This NeonDesk package requires an Apple Silicon Mac." >&2
    exit 1
  fi
  for bundle in "$APP_SRC" "$SAVER_SRC"; do
    codesign --verify --deep --strict "$bundle"
  done
else
  mkdir -p "$STATE"
  "$ROOT/build.sh"
fi

mkdir -p "$BACKUP" "$HOME/Applications" "$HOME/Library/Screen Savers" "$HOME/Pictures/NeonDesk"

# Backups are written once per install cycle, so reinstalling keeps the originals.
if [[ ! -f "$BACKUP/dock.txt" ]]; then
  if [[ -d "$APP_DEST" && -s "$STATE/dock-backup.txt" ]]; then
    # Upgrading over an install made by the older script.
    cp "$STATE/dock-backup.txt" "$BACKUP/dock.txt"
  else
    {
      for key in tilesize magnification largesize; do
        echo "$key=$(defaults read com.apple.dock "$key" 2>/dev/null || echo missing)"
      done
    } > "$BACKUP/dock.txt.tmp"
    mv "$BACKUP/dock.txt.tmp" "$BACKUP/dock.txt"
  fi
fi

if [[ ! -f "$BACKUP/wallpaper-store.plist" && ! -f "$BACKUP/wallpaper.txt" ]]; then
  legacy="$APP_STATE/wallpaper-backup.txt"
  if [[ -d "$APP_DEST" ]]; then
    # The current desktop may already be NeonDesk's; only an older backup can help.
    if [[ -s "$legacy" ]] && ! grep -qF "$HOME/Pictures/NeonDesk/" "$legacy"; then
      { cat "$legacy"; echo; } | sed '/^$/d' > "$BACKUP/wallpaper.txt"
    else
      echo "Warning: no original wallpaper backup found for the existing install." >&2
    fi
  elif [[ -s "$STORE" ]]; then
    cp "$STORE" "$BACKUP/wallpaper-store.plist"
  fi
fi

if [[ ! -f "$BACKUP/screensaver.plist" && ! -f "$BACKUP/screensaver.none" ]]; then
  tmp="$(mktemp)"
  if defaults -currentHost export com.apple.screensaver "$tmp" 2>/dev/null \
     && plutil -extract moduleDict xml1 -o "$BACKUP/screensaver.plist.tmp" "$tmp" 2>/dev/null; then
    if grep -qF "NeonDesk.saver" "$BACKUP/screensaver.plist.tmp"; then
      rm -f "$BACKUP/screensaver.plist.tmp"
      touch "$BACKUP/screensaver.none"
    else
      mv "$BACKUP/screensaver.plist.tmp" "$BACKUP/screensaver.plist"
    fi
  else
    rm -f "$BACKUP/screensaver.plist.tmp"
    touch "$BACKUP/screensaver.none"
  fi
  rm -f "$tmp"
fi

if pgrep -x NeonDesk >/dev/null; then
  killall NeonDesk 2>/dev/null || true
  sleep 0.4
fi

rm -rf "$APP_DEST"
cp -R "$APP_SRC" "$APP_DEST"
rm -rf "$SAVER_DEST"
cp -R "$SAVER_SRC" "$SAVER_DEST"

if [[ -f "$ROOT/build.sh" ]]; then
  codesign --force --deep -s - "$APP_DEST"
  codesign --force --deep -s - "$SAVER_DEST"
fi

"$APP_DEST/Contents/MacOS/NeonDesk" --write-stills

defaults -currentHost write com.apple.screensaver moduleDict -dict \
  moduleName NeonDesk \
  path "$SAVER_DEST" \
  type 0 2>/dev/null || true

defaults write com.apple.dock magnification -bool true
defaults write com.apple.dock largesize -int 64
killall Dock 2>/dev/null || true

open "$APP_DEST"

echo "NeonDesk installed."
echo "Menu bar: Work / Show Off / Off. Shortcut: Control-Option-N."
echo "Uninstall: $ROOT/scripts/uninstall.sh"
