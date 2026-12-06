#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/build/MAC灵动岛.app"
bundle="$root/Resources"
config="${MAC_DYNAMIC_ISLAND_CONFIGURATION:-release}"
if [[ -n "${MAC_DYNAMIC_ISLAND_BINARY:-}" ]]; then
    binary="$MAC_DYNAMIC_ISLAND_BINARY"
else
    swift build --package-path "$root" -c "$config" --product MacDynamicIsland
    binary="$(swift build --package-path "$root" -c "$config" --show-bin-path)/MacDynamicIsland"
fi

scratch="$(mktemp -d "${TMPDIR:-/tmp}/mac-dynamic-island.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
contents="$scratch/MAC灵动岛.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources/Licenses"
cp "$binary" "$contents/MacOS/MacDynamicIsland"
cp "$bundle/Info.plist" "$contents/Info.plist"
cp "$root/LICENSE" "$root/THIRD_PARTY_NOTICES.md" "$contents/Resources/Licenses/"
for localization in "$bundle"/*.lproj; do
    ditto --norsrc --noextattr "$localization" "$contents/Resources/${localization##*/}"
done

iconset="$scratch/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$bundle/AppIcon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    twice=$(( size * 2 ))
    sips -z "$twice" "$twice" "$bundle/AppIcon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
xcrun swift -disable-sandbox -module-cache-path "$scratch/modules" \
    "$root/Scripts/PackIcon.swift" "$iconset" "$contents/Resources/AppIcon.icns"

arch="$(lipo -archs "$contents/MacOS/MacDynamicIsland")"
arch_options=()
for item in $arch; do arch_options+=(-arch "$item"); done
xcrun clang -dynamiclib -fobjc-arc -O2 "${arch_options[@]}" -mmacosx-version-min=15.0 \
    -framework Foundation -framework ImageIO -framework CoreGraphics \
    -o "$contents/Resources/libmacdynamicislandmedia.dylib" \
    "$root/Sources/MacDynamicIslandMediaHelper/helper.m"

# A separately configured repository can supply update and issue links.
if [[ -n "${MAC_DYNAMIC_ISLAND_REPOSITORY:-}" ]]; then
    [[ "$MAC_DYNAMIC_ISLAND_REPOSITORY" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]
    plutil -insert MacDynamicIslandRepository -string "$MAC_DYNAMIC_ISLAND_REPOSITORY" "$contents/Info.plist"
fi

if [[ -f "$root/Scripts/build-intents.sh" ]]; then
    MAC_DYNAMIC_ISLAND_ROOT="$root" bash "$root/Scripts/build-intents.sh" "$contents/Resources" "$scratch/intents"
fi
xattr -dr com.apple.FinderInfo "$scratch/MAC灵动岛.app" 2>/dev/null || true
codesign --force --sign - "$contents/Resources/libmacdynamicislandmedia.dylib"
codesign --force --sign - --options runtime --entitlements "$bundle/MacDynamicIsland.entitlements" "$scratch/MAC灵动岛.app"
codesign --verify --strict --deep "$scratch/MAC灵动岛.app"
mkdir -p "$root/build"
if [[ -e "$app" ]]; then
    mv "$app" "$scratch/previous.app"
fi
if ! mv "$scratch/MAC灵动岛.app" "$app"; then
    if [[ -e "$scratch/previous.app" ]]; then mv "$scratch/previous.app" "$app"; fi
    exit 1
fi
printf '%s\n' "$app"
