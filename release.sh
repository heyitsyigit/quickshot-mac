#!/bin/bash
# Creates the universal build/Quickshot-<version>.zip for a GitHub release.
set -euo pipefail
cd "$(dirname "$0")"

ARCHS="arm64 x86_64" ./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
ZIP="build/Quickshot-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent build/Quickshot.app "$ZIP"
shasum -a 256 "$ZIP"
