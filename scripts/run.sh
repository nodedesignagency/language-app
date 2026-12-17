#!/usr/bin/env bash
# Builds Sticker French and runs it in the iOS Simulator.
#
#   ./scripts/run.sh                    # uses a booted iPhone, else the newest "iPhone NN Pro"
#   ./scripts/run.sh "iPhone 16"        # or pick a simulator by name
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT="StickerFrench.xcodeproj"
SCHEME="StickerFrench"
BUNDLE_ID="com.example.StickerFrench"
DERIVED=".build/DerivedData"
APP="$DERIVED/Build/Products/Debug-iphonesimulator/StickerFrench.app"
UUID_RE='[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}'

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "✗ Xcode not found. Install Xcode, then run: sudo xcode-select -s /Applications/Xcode.app" >&2
  exit 1
fi

# 1. Pick a simulator. `find_sim <list filter> <line regex> <head|tail>` prints a UDID or nothing.
find_sim() {
  xcrun simctl list devices "$1" | grep -E "$2" | "$3" -n 1 | grep -oE "$UUID_RE" | head -n 1
}
UDID=""
if [[ $# -gt 0 ]]; then
  # Exact name, newest runtime that has it.
  UDID=$(xcrun simctl list devices available | grep -F "    $1 (" | tail -n 1 | grep -oE "$UUID_RE" || true)
else
  UDID=$(find_sim booted '^[[:space:]]+iPhone' head || true)
  [[ -z "$UDID" ]] && UDID=$(find_sim available '^[[:space:]]+iPhone [0-9]+ Pro \(' tail || true)
  [[ -z "$UDID" ]] && UDID=$(find_sim available '^[[:space:]]+iPhone' tail || true)
fi
if [[ -z "$UDID" ]]; then
  echo "✗ No matching iPhone simulator. Add one in Xcode → Window → Devices and Simulators." >&2
  exit 1
fi
NAME=$(xcrun simctl list devices | grep -F "$UDID" | head -1 | sed -E 's/^[[:space:]]+//; s/ \([0-9A-F-]{36}\).*//')
echo "▸ Simulator: $NAME"

# 2. Boot it while we build.
xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
open -a Simulator --args -CurrentDeviceUDID "$UDID"

# 3. The page's patterns are Metal shaders (PagePatterns.metal). Xcode 26 doesn't install its
#    Metal Toolchain by default, so fetch it the first time (once per Mac, a few minutes).
if ! xcrun -sdk iphonesimulator metal -v >/dev/null 2>&1; then
  echo "▸ Installing Xcode's Metal Toolchain (once per Mac, a few minutes)…"
  if ! xcodebuild -downloadComponent MetalToolchain; then
    echo "✗ Couldn't install the Metal Toolchain. Install it from Xcode → Settings → Components →" >&2
    echo "  Metal Toolchain → Get, then run this again." >&2
    exit 1
  fi
fi

# 4. Build.
echo "▸ Building…"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Debug \
  -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" \
  -quiet \
  build

# 5. Install and launch (relaunches if it was already running).
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BUNDLE_ID" >/dev/null

# 6. Bring the Simulator window to the front (reopens it if it was closed).
open -a Simulator
echo "✓ Running on $NAME"
