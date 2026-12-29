#!/bin/zsh
# Usage: scripts/package.sh <version> [output-dir]
set -euo pipefail

VERSION="${1:?usage: scripts/package.sh <version> [output-dir]}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${2:-$ROOT/dist}"
NAME="NeonDesk-$VERSION-macos-arm64"

if [[ -n "$(git -C "$ROOT" status --porcelain)" ]]; then
  echo "Commit or stash local changes before packaging." >&2
  exit 1
fi
COMMIT="$(git -C "$ROOT" rev-parse HEAD)"

# Build from a clean export so no local state or custom icon is included.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/src" "$WORK/$NAME/scripts" "$OUT"
OUT="$(cd "$OUT" && pwd)"
git -C "$ROOT" archive HEAD | tar -x -C "$WORK/src"
"$WORK/src/build.sh"

PKG="$WORK/$NAME"
cp -R "$WORK/src/build/NeonDesk.app" "$WORK/src/build/NeonDesk.saver" "$PKG/"
cp "$WORK/src/scripts/install.sh" "$WORK/src/scripts/uninstall.sh" "$PKG/scripts/"
cp "$WORK/src/LICENSE" "$PKG/"
sed -e "s/@VERSION@/$VERSION/g" -e "s/@COMMIT@/$COMMIT/g" "$WORK/src/packaging/INSTALL.md" > "$PKG/INSTALL.md"
xattr -cr "$PKG"

rm -f "$OUT/$NAME.zip" "$OUT/$NAME.zip.sha256"
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$PKG" "$OUT/$NAME.zip"
unzip -tq "$OUT/$NAME.zip"
(cd "$OUT" && shasum -a 256 "$NAME.zip" > "$NAME.zip.sha256" && cat "$NAME.zip.sha256")
