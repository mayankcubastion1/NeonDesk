#!/bin/zsh
# Regression checks for install/uninstall. System commands are stubbed and HOME is temporary.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
export HOME="$W/home" FAKE="$W/fake"
ROOT="$W/elsewhere/checkout"
mkdir -p "$HOME" "$FAKE" "$W/bin" "$ROOT/scripts"
cp "$REPO"/scripts/*.sh "$ROOT/scripts/"

STORE="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
export STORE
BACKUP="$HOME/NeonDesk/state/backup"

stub() { { echo '#!/bin/zsh'; cat; } > "$W/bin/$1"; chmod +x "$W/bin/$1"; }
stub pgrep <<< 'exit 1'
stub killall <<< 'exit 0'
stub codesign <<< 'exit 0'
stub open <<< 'exit 0'
stub osascript <<< 'cat >/dev/null; print -r -- "$@" >> "$FAKE/osascript.log"'
stub defaults <<'EOF'
[[ "$1" == -currentHost ]] && shift
cmd=$1 dom="$FAKE/$2.plist" key=${3:-}
[[ -f $dom ]] || echo '<plist version="1.0"><dict/></plist>' > $dom
case $cmd in
  read) /usr/bin/plutil -extract $key raw -o - $dom 2>/dev/null | sed 's/^true$/1/;s/^false$/0/;s/\.500000$/.5/'; exit ${pipestatus[1]} ;;
  delete) /usr/bin/plutil -remove $key $dom 2>/dev/null ;;
  export) cp $dom $key ;;
  write)
    case $4 in
      -bool) [[ $5 == (true|false) ]] || exit 255; /usr/bin/plutil -replace $key -bool $5 $dom ;;
      -int) /usr/bin/plutil -replace $key -integer $5 $dom ;;
      -float) /usr/bin/plutil -replace $key -float $5 $dom ;;
      -dict) /usr/bin/plutil -replace $key -xml "<dict><key>$5</key><string>$6</string><key>$7</key><string>$8</string></dict>" $dom ;;
      *) /usr/bin/plutil -replace $key -xml "$(sed -n '/<dict>/,/<\/dict>/p' <<< $4)" $dom ;;
    esac ;;
esac
EOF
cat > "$ROOT/build.sh" <<'EOF'
#!/bin/zsh
B="$(dirname "$0")/build"
mkdir -p "$B/NeonDesk.app/Contents/MacOS" "$B/NeonDesk.saver"
cat > "$B/NeonDesk.app/Contents/MacOS/NeonDesk" <<'APP'
#!/bin/zsh
[[ $1 == --write-stills && -f $STORE ]] && echo neondesk > $STORE
exit 0
APP
chmod +x "$B/NeonDesk.app/Contents/MacOS/NeonDesk"
EOF
chmod +x "$ROOT/build.sh"
export PATH="$W/bin:$PATH"

failed=0 passed=0
expect() { # label actual expected
  if [[ "$2" == "$3" ]]; then (( passed++ )); else (( failed++ )); echo "FAIL: $1: got '$2', expected '$3'"; fi
}
dock() { for k in tilesize magnification largesize; do printf '%s ' "$(defaults read com.apple.dock $k || echo missing)"; done; }
saver() { defaults -currentHost read com.apple.screensaver moduleDict.moduleName || echo missing; }
install() { "$ROOT/scripts/install.sh" >/dev/null 2>&1; }
uninstall() { "$ROOT/scripts/uninstall.sh" >/dev/null 2>"$W/err"; }

# Existing values survive repeated reinstalls from a checkout outside ~/NeonDesk.
mkdir -p "$(dirname "$STORE")"
echo original > "$STORE"
defaults write com.apple.dock tilesize -float 48.5
defaults write com.apple.dock magnification -bool false
defaults write com.apple.dock largesize -int 80
defaults -currentHost write com.apple.screensaver moduleDict -dict moduleName Flurry path /x
for cycle in 1 2; do
  install; expect "install $cycle" $? 0
  install; expect "reinstall $cycle" $? 0
  expect "dock changed" "$(dock)" "48.5 1 64 "
  expect "saver changed" "$(saver)" NeonDesk
  uninstall; expect "uninstall $cycle" $? 0
  expect "wallpaper restored" "$(cat "$STORE")" original
  expect "dock restored" "$(dock)" "48.5 0 80 "
  expect "saver restored" "$(saver)" Flurry
  expect "backup consumed" "$([[ -e $BACKUP ]] && echo yes || echo no)" no
done

# Absent values are removed again, and a new cycle takes a fresh snapshot.
rm -f "$FAKE"/*.plist
echo second > "$STORE"
install; install; uninstall; expect "uninstall defaults" $? 0
expect "fresh snapshot" "$(cat "$STORE")" second
expect "dock defaults" "$(dock)" "missing missing missing "
expect "saver default" "$(saver)" missing

# Without a backup, nothing unrelated is touched.
echo unrelated > "$STORE"
defaults write com.apple.dock largesize -int 99
uninstall; expect "uninstall when absent" $? 0
install; rm -rf "$BACKUP"
uninstall; expect "missing backup is reported" $? 1
expect "no fallback wallpaper" "$(cat "$STORE")" neondesk
expect "no osascript fallback" "$([[ -e $FAKE/osascript.log ]] && echo yes || echo no)" no

# Path-list fallback handles a missing trailing newline and never restores NeonDesk stills.
touch "$W/orig.png"
install; rm -f "$BACKUP/wallpaper-store.plist"
printf '0\t%s' "$W/orig.png" > "$BACKUP/wallpaper.txt"
uninstall; expect "path restore" $? 0
expect "last line read" "$(cat "$FAKE/osascript.log")" "- $W/orig.png 1"
rm "$FAKE/osascript.log"
install; rm -f "$BACKUP/wallpaper-store.plist"
touch "$HOME/Pictures/NeonDesk/w.png"
printf '0\t%s\n' "$HOME/Pictures/NeonDesk/w.png" > "$BACKUP/wallpaper.txt"
uninstall; expect "own still rejected" $? 1
expect "own still not applied" "$([[ -e $FAKE/osascript.log ]] && echo yes || echo no)" no

# Prebuilt release layout installs without a compiler.
rm -rf "$BACKUP"
mv "$ROOT/build/"* "$ROOT/"
rm "$ROOT/build.sh"
echo third > "$STORE"
install; expect "prebuilt install" $? 0
expect "prebuilt applied" "$(cat "$STORE")" neondesk
uninstall; expect "prebuilt uninstall" $? 0
expect "prebuilt restored" "$(cat "$STORE")" third
rm -rf "$ROOT/NeonDesk.saver"
install; expect "incomplete package refused" $? 1
expect "no backup from refused install" "$([[ -e $BACKUP ]] && echo yes || echo no)" no

echo "install cycle: $passed passed, $failed failed"
(( failed == 0 ))
