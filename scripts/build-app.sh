#!/bin/bash
# Build ClipHistory and assemble a standalone ClipHistory.app bundle.
#
# Usage:  ./scripts/build-app.sh
# Output: ./ClipHistory.app   (drag to /Applications, or run `open ClipHistory.app`)
set -euo pipefail

cd "$(dirname "$0")/.."

APP="ClipHistory.app"
BIN_NAME="ClipHistory"

echo "[1/3] Compiling (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${BIN_NAME}"

echo "[2/3] Assembling ${APP}..."
if [ -e "${APP}" ]; then
    mv "${APP}" "$(mktemp -d)/${APP}"
fi
mkdir -p "${APP}/Contents/MacOS"
mkdir -p "${APP}/Contents/Resources"
cp "${BIN_PATH}" "${APP}/Contents/MacOS/${BIN_NAME}"
cp Info.plist "${APP}/Contents/Info.plist"
cp Resources/ClipHistory.icns "${APP}/Contents/Resources/"

cp LICENSE NOTICE "${APP}/Contents/Resources/"
cp -R LICENSES "${APP}/Contents/Resources/"
# Public builds default to ad-hoc signing. Local identities must be explicit.
IDENTITY="${CODE_SIGN_IDENTITY:--}"
echo "[3/3] Signing..."
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --strict "${APP}"
echo "Built $APP"
