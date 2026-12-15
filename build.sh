#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
build_dir="$PWD/dist"
app="$build_dir/Світлочас.app"
dmg="$build_dir/Svitlochas.dmg"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
    xcrun swiftc -module-cache-path "$staging/module-cache" -O -target "$arch-apple-macosx13.0" Sources/*.swift -o "$staging/Svitlo-$arch"
done
xcrun lipo -create "$staging/Svitlo-arm64" "$staging/Svitlo-x86_64" -output "$app/Contents/MacOS/Svitlo"
codesign --force --sign - "$app"

mkdir "$staging/image"
ditto "$app" "$staging/image/$(basename "$app")"
ln -s /Applications "$staging/image/Applications"
hdiutil create -ov -volname "Світлочас" -srcfolder "$staging/image" -format UDZO "$dmg"
