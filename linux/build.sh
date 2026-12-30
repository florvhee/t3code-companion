#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-.build/debian}
arch=$(dpkg --print-architecture)
case "$arch" in amd64|arm64) ;; *) echo "Use amd64 or arm64" >&2; exit 1 ;; esac
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
root="$temp/pkg"
extension="$root/usr/share/gnome-shell/extensions/pico@florvhee.github.io"
doc="$root/usr/share/doc/t3code-companion"
mkdir -p "$extension" "$doc" "$root/DEBIAN" "$out"
sources=(Sources/{Activity,LocalStatus,DesktopCache,LinkedMachines,Status,PetArt,Motion,Gestures}.swift linux/bridge/{CairoDrawing,Frames,Monitor}.swift)
swiftc -swift-version 5 -I linux/modules "${sources[@]}" Tests/Checks.swift linux/tests/LinuxChecks.swift -o "$temp/checks"
"$temp/checks"
cp -R linux/extension/. "$extension/"
glib-compile-schemas --strict "$extension/schemas"
swiftc -swift-version 5 -O -static-stdlib -I linux/modules "${sources[@]}" linux/bridge/main.swift -o "$extension/pico"
strip "$extension/pico"
"$extension/pico" --portraits "$extension"
cp LICENSE "$doc/copyright"
cp "$(dirname "$(command -v swiftc)")/../share/swift/LICENSE.txt" "$doc/Swift-LICENSE.txt"
cat > "$root/DEBIAN/control" <<CONTROL
Package: t3code-companion
Version: 0.4.2-1~gnome1
Architecture: $arch
Maintainer: florvhee <15875518+florvhee@users.noreply.github.com>
Depends: gnome-shell (>= 48), gnome-shell (<< 49), libc6 (>= 2.39), libsqlite3-0, libcairo2, libstdc++6, libgcc-s1, fonts-dejavu-core
Description: Pico and Moka desktop companions for T3 Code on GNOME
 Animated mascots and a local, read-only view of agent activity.
CONTROL
dpkg-deb --root-owner-group -Zxz -z3 --build "$root" "$out/"
