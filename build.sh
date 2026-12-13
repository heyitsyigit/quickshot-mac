#!/bin/bash
# Builds and signs build/Quickshot.app
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Quickshot.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# Builds for this Mac by default; set ARCHS="arm64 x86_64" for a universal app.
BINARIES=()
for ARCH in ${ARCHS:-$(uname -m)}; do
    swiftc -O -swift-version 5 -target "$ARCH-apple-macosx14.0" \
        Sources/*.swift -o "build/Quickshot-$ARCH"
    BINARIES+=("build/Quickshot-$ARCH")
done
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/Quickshot"
rm "${BINARIES[@]}"

# A stable signature keeps the Screen Recording permission across rebuilds.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built: $APP"
