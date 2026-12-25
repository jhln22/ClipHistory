#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
base="ClipHistory-$version-$(uname -m)"
scripts/build-app.sh
mkdir -p dist
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto ClipHistory.app "$tmp/ClipHistory.app"
ln -s /Applications "$tmp/Applications"
hdiutil create -volname ClipHistory -srcfolder "$tmp" -fs HFS+ -format UDZO -ov "dist/$base.dmg"
ditto -c -k --keepParent ClipHistory.app "dist/$base.zip"
cd dist
shasum -a 256 "$base.dmg" "$base.zip" > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
