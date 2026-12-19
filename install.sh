#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BUILD_ARGS=(CODE_SIGNING_ALLOWED=YES -allowProvisioningUpdates)
if [ -n "${DEVELOPMENT_TEAM:-}" ]; then
  BUILD_ARGS+=("DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM}")
fi
./build.sh "${BUILD_ARGS[@]}"
APP="build/DerivedData/Build/Products/Debug/MacOSUsageWidgets.app"
if [ ! -d "$APP" ]; then
  echo "Build succeeded but app bundle was not found at $APP" >&2
  exit 1
fi

TEAM_ID="$(codesign -dv --verbose=4 "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p' | head -1)"
EXT="$APP/Contents/PlugIns/MacOSUsageWidgetsExtension.appex"
EXT_TEAM_ID="$(codesign -dv --verbose=4 "$EXT" 2>&1 | sed -n 's/^TeamIdentifier=//p' | head -1)"
if [ -z "$TEAM_ID" ] || [ "$TEAM_ID" = "not set" ] || [ ! -d "$EXT" ]; then
  echo "The host app and widget extension must be signed with the same Apple Development Team." >&2
  echo "Open MacOSUsageWidgets.xcodeproj in Xcode, select a Team for both targets, then retry." >&2
  exit 1
fi
if [ "$EXT_TEAM_ID" != "$TEAM_ID" ]; then
  echo "The host app and widget extension are signed by different Teams." >&2
  exit 1
fi

HOST_GROUP="$(plutil -extract WidgetAppGroupIdentifier raw -o - "$APP/Contents/Info.plist" 2>/dev/null || true)"
EXT_GROUP="$(plutil -extract WidgetAppGroupIdentifier raw -o - "$EXT/Contents/Info.plist" 2>/dev/null || true)"
case "$HOST_GROUP" in
  "$TEAM_ID".*) ;;
  *)
    echo "The App Group must use the selected Team ID prefix. Check both targets' App Group settings in Xcode." >&2
    exit 1
    ;;
esac
if [ "$HOST_GROUP" != "$EXT_GROUP" ]; then
  echo "The host app and widget extension must use the same App Group identifier." >&2
  exit 1
fi

mkdir -p "$HOME/Applications"
pkill -x MacOSUsageWidgetsExtension 2>/dev/null || true
pkill -x MacOSUsageWidgets 2>/dev/null || true
rm -rf "$HOME/Applications/MacOSUsageWidgets.app"
cp -R "$APP" "$HOME/Applications/MacOSUsageWidgets.app"
pluginkit -r "$EXT" 2>/dev/null || true
pluginkit -a "$HOME/Applications/MacOSUsageWidgets.app/Contents/PlugIns/MacOSUsageWidgetsExtension.appex"
open "$HOME/Applications/MacOSUsageWidgets.app"
