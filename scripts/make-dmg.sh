#!/usr/bin/env bash
# Builds Tick.app (all build files stay in ./build) and packs it into build/Tick.dmg — no Xcode window needed.
#   ./scripts/make-dmg.sh            sign with your Apple ID's team (auto-detected) → widgets work
#   ./scripts/make-dmg.sh TEAMID     sign with this team
#   ./scripts/make-dmg.sh --adhoc    no Apple ID: app runs, but widgets can't see your tasks
set -euo pipefail
cd "$(dirname "$0")/.."

# Use full Xcode even if xcode-select still points at the Command Line Tools.
if [ -d /Applications/Xcode.app ] && ! xcode-select -p 2>/dev/null | grep -q Xcode.app; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.homebrew/bin:$PATH"

command -v xcodebuild >/dev/null || { echo "Needs Xcode (App Store), then run: sudo xcode-select -s /Applications/Xcode.app"; exit 1; }
command -v xcodegen  >/dev/null || { echo "Installing XcodeGen…"; brew install xcodegen; }

MODE="${1:-}"
TEAM=""
if [ "$MODE" != "--adhoc" ]; then
  TEAM="${MODE:-${DEVELOPMENT_TEAM:-}}"
  if [ -z "$TEAM" ]; then
    # Team ID = OU of your "Apple Development" certificate (created when you sign in to Xcode once).
    TEAM=$(security find-certificate -c "Apple Development" -p 2>/dev/null \
      | openssl x509 -noout -subject 2>/dev/null | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | head -1 || true)
  fi
  if [ -z "$TEAM" ]; then
    echo "No Apple Development certificate found. Either sign in once (Xcode › Settings › Accounts),"
    echo "or run with --adhoc. Continuing ad-hoc."
    MODE="--adhoc"
  fi
fi

xcodegen
rm -rf build
# New build number every time, so macOS refreshes its cached widget list.
BUILD_NO="$(date +%Y%m%d%H%M)"
if [ "$MODE" = "--adhoc" ]; then
  echo "▸ Building ad-hoc signed"
  xcodebuild -project Tick.xcodeproj -scheme Tick -configuration Release -derivedDataPath "$PWD/build/dd" CURRENT_PROJECT_VERSION="$BUILD_NO" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
    CODE_SIGN_ENTITLEMENTS="$PWD/Support/AdHoc.entitlements" build | tail -5
else
  echo "▸ Building signed with team $TEAM"
  xcodebuild -project Tick.xcodeproj -scheme Tick -configuration Release -derivedDataPath "$PWD/build/dd" CURRENT_PROJECT_VERSION="$BUILD_NO" \
    DEVELOPMENT_TEAM="$TEAM" -allowProvisioningUpdates build | tail -5
fi

APP="build/dd/Build/Products/Release/Tick.app"
[ -d "$APP" ] || { echo "Build failed — see output above."; exit 1; }
mkdir -p build/dmg
cp -R "$APP" build/dmg/
ln -s /Applications build/dmg/Applications
hdiutil create -volname Tick -srcfolder build/dmg -ov -format UDZO build/Tick.dmg >/dev/null
echo "✓ build/Tick.dmg — open it and drag Tick to Applications."
