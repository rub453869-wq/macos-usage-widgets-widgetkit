#!/bin/bash
# Generate and build the native app + WidgetKit extension.
set -euo pipefail
cd "$(dirname "$0")"

if [ "${REGENERATE_PROJECT:-0}" = "1" ]; then
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "REGENERATE_PROJECT=1 requires XcodeGen. Install it with: brew install xcodegen" >&2
    exit 1
  fi
  xcodegen generate --spec project.yml
elif [ ! -d MacOSUsageWidgets.xcodeproj ]; then
  echo "XcodeGen is required to generate the project. Install it with: brew install xcodegen" >&2
  exit 1
fi

SIGNING_ALLOWED="${CODE_SIGNING_ALLOWED:-NO}"
for arg in "$@"; do
  case "$arg" in
    CODE_SIGNING_ALLOWED=*) SIGNING_ALLOWED="${arg#*=}" ;;
  esac
done

xcodebuild \
  -project MacOSUsageWidgets.xcodeproj \
  -scheme MacOSUsageWidgets \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  "$@" CODE_SIGNING_ALLOWED="$SIGNING_ALLOWED" build
