#!/bin/zsh
# Builds dist/AirPods Fix.app (ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="dist/AirPods Fix.app"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/AirPodsFix "$APP/Contents/MacOS/AirPodsFix"
cp scripts/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"
