#!/bin/zsh
# Builds the web UI and the agent, and packages build/ezpod.app.
#   scripts/build.sh            build only
#   scripts/build.sh --install  also copy to /Applications (or ~/Applications) and launch it
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
APP=$ROOT/build/ezpod.app

echo "==> web"
(cd web && { [ -d node_modules ] || npm ci; } && npm run build --silent)

echo "==> agent"
(cd agent && swift build -c release --product ezpod)
BIN=$(cd agent && swift build -c release --show-bin-path)/ezpod

echo "==> bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ezpod"
cp agent/Assets/Info.plist "$APP/Contents/Info.plist"
cp agent/Assets/ezpod.icns "$APP/Contents/Resources/ezpod.icns"
cp -R web/dist "$APP/Contents/Resources/web"

# A stable signing identity keeps macOS permissions (Accessibility, Automation) across rebuilds.
# Uses $EZPOD_SIGN_IDENTITY, else your first "Apple Development" certificate, else an ad-hoc signature.
IDENTITY=${EZPOD_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ {print $2; exit}')}
if [ -n "$IDENTITY" ]; then
  codesign --force --timestamp=none --sign "$IDENTITY" "$APP"
  echo "signed with: $IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "signed ad-hoc (permissions must be re-granted after each rebuild)"
fi

echo "built $APP"

if [[ "${1:-}" == "--install" ]]; then
  DEST=/Applications
  [ -w "$DEST" ] || DEST=$HOME/Applications
  mkdir -p "$DEST"
  pkill -x ezpod 2>/dev/null || true
  rm -rf "$DEST/ezpod.app"
  cp -R "$APP" "$DEST/"
  open "$DEST/ezpod.app"
  echo "installed to $DEST/ezpod.app and launched"
fi
