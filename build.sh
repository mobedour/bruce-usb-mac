#!/bin/bash
set -eu
cd "$(dirname "$0")"
work="$(mktemp -d)"
app="$work/Bruce USB.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.bruce.usb</string>
<key>CFBundleName</key><string>Bruce USB</string>
<key>CFBundleExecutable</key><string>BruceUSB</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Shark.icns</string>
<key>CFBundleVersion</key><string>3</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
mkdir -p "$app/Contents/Resources"
icons="$work/Shark.iconset"
mkdir "$icons"
for n in 16 32 128 256 512; do
    sips -z "$n" "$n" Shark.png --out "$icons/icon_${n}x${n}.png" >/dev/null
    sips -z "$((2*n))" "$((2*n))" Shark.png --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/Shark.icns"
cp FontLicense.txt "$app/Contents/Resources/"
swiftc -parse-as-library Bruce.swift Mirror.swift Font.swift -o "$app/Contents/MacOS/BruceUSB"
xattr -cr "$app"
codesign --force --sign - "$app"
ditto --norsrc "$app" "Bruce USB.app"
app="$PWD/Bruce USB.app"
xattr -cr "$app"
xattr -d com.apple.FinderInfo "$app" 2>/dev/null || true
codesign --verify "$app"
touch "$app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" || true
