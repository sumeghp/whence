#!/bin/bash
# Builds Whence and puts it in ~/Applications. Needs only Apple's Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
ID="in.sumegh.whence"; DEST="$HOME/Applications/Whence.app"; APP="build/Whence.app"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  xcode-select --install || true
  echo "Finish the installer window that opened, then run this again."; exit 1
fi

echo "==> Building Whence"
rm -rf build; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset
xcrun swiftc -O -swift-version 5 -module-name Whence -suppress-warnings -target "$(uname -m)-apple-macosx14.0" \
  -o "$APP/Contents/MacOS/Whence" Sources/*.swift
for s in 16 32 128 256 512; do
  sips -z $s $s Assets/AppIcon.png --out "build/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Assets/AppIcon.png --out "build/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP"

echo "==> Installing"
pkill -x Whence 2>/dev/null || true; sleep 0.5
mkdir -p "$HOME/Applications"; rm -rf "$DEST"; cp -R "$APP" "$DEST"; rm -rf build
# Every build has a new signature, so macOS has to ask for Accessibility again.
tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
defaults delete "$ID" asked >/dev/null 2>&1 || true
open "$DEST"
echo; echo "Done. Allow Accessibility when macOS asks, copy some text, then press Control-Option-C."
