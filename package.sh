#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/image"
cp build.sh *.swift FontLicense.txt Shark.png "$work/"
BRUCE_PACKAGE=1 bash "$work/build.sh"
mv "$work/Bruce USB.app" "$work/image/"
ln -s /Applications "$work/image/Applications"
dmg="Bruce-USB-1.0.0-universal.dmg"
hdiutil create -volname "Bruce USB" -srcfolder "$work/image" -fs HFS+ -format UDZO "$work/$dmg"
hdiutil verify "$work/$dmg" >/dev/null
mv "$work/$dmg" .
shasum -a 256 "$dmg" > "$dmg.sha256"
