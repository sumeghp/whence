#!/bin/bash
# Makes Whence.dmg for sharing: one app for Apple silicon and Intel Macs.
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Whence.app"
rm -rf build Whence.dmg; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset
for arch in arm64 x86_64; do
  echo "==> Building for $arch"
  xcrun swiftc -O -swift-version 5 -module-name Whence -target "$arch-apple-macosx14.0" -o "build/Whence-$arch" Sources/*.swift
done
lipo -create build/Whence-arm64 build/Whence-x86_64 -output "$APP/Contents/MacOS/Whence"
for s in 16 32 128 256 512; do
  sips -z $s $s Assets/AppIcon.png --out "build/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Assets/AppIcon.png --out "build/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Info.plist "$APP/Contents/Info.plist"; cp LICENSE "$APP/Contents/Resources/"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict "$APP"

echo "==> Making Whence.dmg"
mkdir build/dmg; cp -R "$APP" build/dmg/; ln -s /Applications build/dmg/Applications
hdiutil create -ov -quiet -volname Whence -srcfolder build/dmg -format UDZO Whence.dmg
rm -rf build; ls -lh Whence.dmg
