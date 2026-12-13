#!/bin/bash
# Builds and signs build/Quickshot.app
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Quickshot.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
    Sources/*.swift -o "$APP/Contents/MacOS/Quickshot"

# A stable signature keeps the Screen Recording permission across rebuilds.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built: $APP"
