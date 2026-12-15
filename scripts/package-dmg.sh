#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
version=${1:?Usage: scripts/package-dmg.sh vMAJOR.MINOR.PATCH}
if ! printf '%s\n' "$version" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$'; then
    printf 'Expected a version such as v4.0.1.\n' >&2
    exit 1
fi
test "$(uname -m)" = arm64

./scripts/package-macos.sh
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT

app="$staging/Stillwater Koi.app"
ditto "dist/Stillwater Koi.app" "$app"
plutil -replace CFBundleShortVersionString -string "${version#v}" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${version#v}" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
test "$(lipo -archs "$app/Contents/MacOS/stillwater-koi")" = arm64
ln -s /Applications "$staging/Applications"

asset="Stillwater-Koi-$version-macOS-arm64.dmg"
hdiutil create -ov -volname "Stillwater Koi" -fs HFS+ -srcfolder "$staging" -format UDZO "dist/$asset"
hdiutil verify "dist/$asset"
cd dist
shasum -a 256 "$asset" > "$asset.sha256"
shasum -a 256 -c "$asset.sha256"
