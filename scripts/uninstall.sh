#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/state"
APP_STATE="$HOME/NeonDesk/state"
BACKUP="$APP_STATE/backup"
APP_DEST="$HOME/Applications/NeonDesk.app"
SAVER_DEST="$HOME/Library/Screen Savers/NeonDesk.saver"
STORE="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
status_code=0

warn() {
  echo "Warning: $1" >&2
  status_code=1
}

if pgrep -x NeonDesk >/dev/null; then
  killall NeonDesk 2>/dev/null || true
  sleep 0.4
fi

was_installed=0
[[ -d "$APP_DEST" ]] && was_installed=1

if [[ -x "$APP_DEST/Contents/MacOS/NeonDesk" ]]; then
  "$APP_DEST/Contents/MacOS/NeonDesk" --uninstall-login-item 2>/dev/null || true
fi

rm -rf "$APP_DEST" "$SAVER_DEST"

# Installs made by the older scripts kept backups elsewhere.
dock_backup="$BACKUP/dock.txt"
wall_backup="$BACKUP/wallpaper.txt"
if (( was_installed )); then
  [[ -f "$dock_backup" || ! -s "$STATE/dock-backup.txt" ]] || dock_backup="$STATE/dock-backup.txt"
  [[ -f "$wall_backup" || ! -s "$APP_STATE/wallpaper-backup.txt" ]] || wall_backup="$APP_STATE/wallpaper-backup.txt"
fi

# Wallpaper. The store copy also brings back dynamic wallpapers and the screen saver choice.
if [[ -s "$BACKUP/wallpaper-store.plist" ]]; then
  if mkdir -p "$(dirname "$STORE")" && cp "$BACKUP/wallpaper-store.plist" "$STORE.neondesk" && mv "$STORE.neondesk" "$STORE"; then
    killall WallpaperAgent 2>/dev/null || true
    rm -f "$BACKUP/wallpaper-store.plist" "$BACKUP/wallpaper.txt"
  else
    warn "could not restore the wallpaper; backup kept in $BACKUP"
  fi
elif [[ -s "$wall_backup" ]]; then
  ok=1
  while IFS=$'\t' read -r index picture || [[ -n "${index:-}" ]]; do
    [[ -n "${index:-}" ]] || continue
    if [[ "$picture" == "$HOME/Pictures/NeonDesk/"* || ! -f "${picture:-}" ]]; then
      warn "original wallpaper '${picture:-}' is unavailable; desktop $((index + 1)) left unchanged"
      ok=0
      continue
    fi
    if ! osascript - "$picture" "$((index + 1))" >/dev/null 2>&1 <<'OSA'
on run argv
  tell application "System Events" to set picture of desktop ((item 2 of argv) as integer) to (item 1 of argv)
end run
OSA
    then
      warn "could not restore wallpaper on desktop $((index + 1))"
      ok=0
    fi
  done < "$wall_backup"
  (( ok )) && rm -f "$BACKUP/wallpaper.txt"
elif (( was_installed )); then
  warn "no wallpaper backup found; the desktop was left unchanged"
fi

# Screen saver module.
if [[ -f "$BACKUP/screensaver.plist" ]]; then
  if defaults -currentHost write com.apple.screensaver moduleDict "$(cat "$BACKUP/screensaver.plist")"; then
    rm -f "$BACKUP/screensaver.plist"
  else
    warn "could not restore the screen saver; backup kept in $BACKUP"
  fi
elif [[ -f "$BACKUP/screensaver.none" ]]; then
  defaults -currentHost delete com.apple.screensaver moduleDict 2>/dev/null || true
  rm -f "$BACKUP/screensaver.none"
fi

# Dock.
if [[ -f "$dock_backup" ]]; then
  ok=1
  for key in tilesize magnification largesize; do
    value="$(awk -F= -v k="$key" '$1==k{print $2}' "$dock_backup")"
    [[ -n "$value" ]] || continue
    if [[ "$value" == "missing" ]]; then
      defaults delete com.apple.dock "$key" 2>/dev/null || true
      continue
    fi
    case "$key:$value" in
      magnification:1|magnification:true) args=(-bool true) ;;
      magnification:0|magnification:false) args=(-bool false) ;;
      *:<->) args=(-int "$value") ;;
      *:<->.<->) args=(-float "$value") ;;
      *) warn "unrecognized Dock backup $key=$value"; ok=0; continue ;;
    esac
    defaults write com.apple.dock "$key" "${args[@]}" || { warn "could not restore Dock $key"; ok=0; }
  done
  killall Dock 2>/dev/null || true
  (( ok )) && rm -f "$BACKUP/dock.txt"
fi

rmdir "$BACKUP" 2>/dev/null || true

echo "NeonDesk removed. The files in $ROOT were kept."
exit $status_code
