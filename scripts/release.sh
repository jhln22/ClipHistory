#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=jhln22/ClipHistory
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
base="dist/ClipHistory-$version-$(uname -m)"
[[ "$(git remote get-url origin)" == "https://github.com/$repo.git" ]]
[[ "$(git branch --show-current)" == main && -z "$(git status --porcelain)" ]]
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]]
swift test
scripts/make-dmg.sh
gh release create "v$version" --repo "$repo" --target "$(git rev-parse HEAD)" --draft \
  --title "ClipHistory $version" --notes-file "docs/releases/$version.md" \
  "$base.dmg" "$base.zip" dist/SHA256SUMS.txt
