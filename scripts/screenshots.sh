#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp scripts/Screenshots.swift "$tmp/main.swift"
swiftc -swift-version 5 Sources/ClipHistory/{App/AppSettings,Core/{ClipItem,ClipboardStore,ImageUtil},Views/{HistoryView,SearchField,SettingsView},Panels/{PanelModel,SidePanels}}.swift "$tmp/main.swift" -o "$tmp/shots"
"$tmp/shots" "$tmp"
