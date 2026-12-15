#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
cargo build --release --locked

app="dist/Stillwater Koi.app"
install -d "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 target/release/stillwater-koi "$app/Contents/MacOS/stillwater-koi"
install -m 644 packaging/macos/Info.plist "$app/Contents/Info.plist"
install -m 644 packaging/macos/Pond.icns "$app/Contents/Resources/Pond.icns"
install -m 644 raylib-LICENSE.txt "$app/Contents/Resources/raylib-LICENSE.txt"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
printf 'Built %s\n' "$app"
