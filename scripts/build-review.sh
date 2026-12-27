#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
base="${1:-${TMPDIR:-/tmp}}"
output="$(mktemp -d "$base/FilamentLabReview.XXXXXXXX")"
app="$output/Filament Lab Review.app"
cache="$root/.build"
mkdir -p "$cache/clang-cache" "$app/Contents/MacOS" "$app/Contents/Resources"
export CLANG_MODULE_CACHE_PATH="$cache/clang-cache"

options=(--build-system native --disable-sandbox --cache-path "$cache/swiftpm-cache"
         --config-path "$cache/swiftpm-config" --security-path "$cache/swiftpm-security"
         --arch arm64 -c release)
swift build "${options[@]}"
bin="$(swift build "${options[@]}" --show-bin-path)"
install -m 755 "$bin/FilamentLab" "$app/Contents/MacOS/FilamentLab"
install -m 644 config/review.Info.plist "$app/Contents/Info.plist"
install -m 644 Sources/FilamentLab/Resources/app.config.json "$app/Contents/Resources/app.config.json"
install -m 644 Sources/FilamentLabPublishing/Resources/blog-logo.png "$app/Contents/Resources/blog-logo.png"
install -m 644 Sources/FilamentLabPublishing/Resources/theme.css "$app/Contents/Resources/theme.css"
install -m 644 LICENSE "$app/Contents/Resources/LICENSE"
install -m 644 NOTICE "$app/Contents/Resources/NOTICE"
version="$(cat VERSION)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $version" "$app/Contents/Info.plist"

iconwork="$(mktemp -d "$cache/icon.XXXXXXXX")"
mkdir -p "$iconwork/FilamentLab.iconset"
swift scripts/draw-review-icon.swift "$iconwork/FilamentLab.iconset"
iconutil -c icns "$iconwork/FilamentLab.iconset" -o "$app/Contents/Resources/FilamentLab.icns"

codesign --force --sign - --entitlements config/review.entitlements "$app"
codesign --verify --strict --verbose=2 "$app"
stem="Filament-Lab-Review-$version-arm64"
ditto -c -k --norsrc --keepParent "$app" "$output/$stem.zip"
diskroot="$output/disk"
mkdir "$diskroot"
ditto --norsrc --noextattr "$app" "$diskroot/$(basename "$app")"
codesign --verify --strict "$diskroot/$(basename "$app")"
hdiutil create -quiet -fs APFS -format UDZO -volname "Filament Lab Review" \
  -srcfolder "$diskroot" "$output/$stem.dmg"
rm -r "$diskroot"
(cd "$output" && shasum -a 256 "$stem.zip" "$stem.dmg" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
printf '%s\n' "$output"
