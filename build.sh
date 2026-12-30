#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/Pico.app"
icons=".build/Pico.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
export MACOSX_DEPLOYMENT_TARGET=13.0
swiftc -swift-version 5 -O Sources/*.swift -o "$app/Contents/MacOS/Pico"
swiftc -swift-version 5 Sources/{PetArt,AppKitDrawing,Motion,Status,Gestures}.swift Tests/Artwork.swift -o .build/artwork
for size in 16 32 128 256 512; do
    .build/artwork "$icons/icon_${size}x${size}.png" "$size"
    .build/artwork "$icons/icon_${size}x${size}@2x.png" "$((size*2))"
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/Pico.icns"
cp Info.plist "$app/Contents/Info.plist"
cp LICENSE "$app/Contents/Resources/LICENSE"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
.build/artwork .build/fox.png
echo "$app"
