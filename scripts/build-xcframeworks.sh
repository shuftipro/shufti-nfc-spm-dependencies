#!/bin/bash
# Rebuilds everything under Frameworks/ and Resources/ from the CocoaPods cache.
#
# Google ships ML Kit only as CocoaPods (no official SPM), so this script converts the
# exact pod versions the ShuftiPro NFC SDK was built with into SPM-friendly xcframeworks:
#   - ML Kit 7.0.0 (GoogleMLKit/TextRecognition) vendored static frameworks
#   - GoogleToolboxForMac 4.2.1 (no official SPM package; GTMLogger is non-ARC so it is precompiled)
#   - LatinOCRResources.bundle (ML Kit text-recognition models)
#
# Prerequisite: the pods must be in the local CocoaPods cache. If they are not, run
# `pod install` once in any project with `pod 'GoogleMLKit/TextRecognition', '7.0.0'`.
#
# Usage: ./scripts/build-xcframeworks.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="${COCOAPODS_CACHE:-$HOME/Library/Caches/CocoaPods/Pods/Release}"
OUT="$ROOT/Frameworks"
RES="$ROOT/Resources"
LIC="$ROOT/Licenses"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

MIN_IOS="15.5"
MLKIT_PODS=(
    "MLKitTextRecognition:5.0.0"
    "MLKitTextRecognitionCommon:4.0.0"
    "MLKitVision:8.0.0"
    "MLKitCommon:12.0.0"
    "MLImage:1.0.0-beta6"
)
GTM_VERSION="4.2.1"

pod_dir() {
    local dir
    dir="$(ls -d "$CACHE/$1/$2"-* 2>/dev/null | head -1 || true)"
    [ -n "$dir" ] || { echo "error: $1 $2 not found in $CACHE (run pod install once)" >&2; exit 1; }
    echo "$dir"
}

# Extracts one architecture from a fat binary as a static archive.
# Some ML Kit slices are a single Mach-O object instead of an ar archive; wrap those with libtool.
thin_static() {
    local fat="$1" arch="$2" out="$3"
    lipo "$fat" -thin "$arch" -output "$out.tmp"
    if file "$out.tmp" | grep -q "ar archive"; then
        mv "$out.tmp" "$out"
    else
        libtool -static -o "$out" "$out.tmp" 2>/dev/null
        rm -f "$out.tmp"
    fi
}

rm -rf "$OUT" "$RES" "$LIC"
mkdir -p "$OUT" "$RES" "$LIC"

# 1. ML Kit: fat static frameworks (device arm64 + simulator x86_64) -> xcframeworks.
#    ML Kit has no arm64 simulator slice, so Apple Silicon simulators are not supported.
for entry in "${MLKIT_PODS[@]}"; do
    name="${entry%%:*}"
    version="${entry##*:}"
    src="$(pod_dir "$name" "$version")"
    framework="$src/Frameworks/$name.framework"
    echo "==> $name $version"

    # Assembled by hand: some ML Kit objects carry no LC_BUILD_VERSION, which makes
    # `xcodebuild -create-xcframework` reject them even though they link fine.
    xcf="$OUT/$name.xcframework"
    for slice in ios-arm64:arm64 ios-x86_64-simulator:x86_64; do
        identifier="${slice%%:*}"
        arch="${slice##*:}"
        mkdir -p "$xcf/$identifier"
        cp -R "$framework" "$xcf/$identifier/"
        thin_static "$framework/$name" "$arch" "$xcf/$identifier/$name.framework/$name"
    done
    cat > "$xcf/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>AvailableLibraries</key>
    <array>
        <dict>
            <key>BinaryPath</key>
            <string>$name.framework/$name</string>
            <key>LibraryIdentifier</key>
            <string>ios-arm64</string>
            <key>LibraryPath</key>
            <string>$name.framework</string>
            <key>SupportedArchitectures</key>
            <array>
                <string>arm64</string>
            </array>
            <key>SupportedPlatform</key>
            <string>ios</string>
        </dict>
        <dict>
            <key>BinaryPath</key>
            <string>$name.framework/$name</string>
            <key>LibraryIdentifier</key>
            <string>ios-x86_64-simulator</string>
            <key>LibraryPath</key>
            <string>$name.framework</string>
            <key>SupportedArchitectures</key>
            <array>
                <string>x86_64</string>
            </array>
            <key>SupportedPlatform</key>
            <string>ios</string>
            <key>SupportedPlatformVariant</key>
            <string>simulator</string>
        </dict>
    </array>
    <key>CFBundlePackageType</key>
    <string>XFWK</string>
    <key>XCFrameworkFormatVersion</key>
    <string>1.0</string>
</dict>
</plist>
PLIST

    [ -f "$src/NOTICES" ] && cp "$src/NOTICES" "$LIC/$name-NOTICES"
done

# 2. ML Kit text-recognition models, packaged the same way CocoaPods' resource_bundles does.
recognition="$(pod_dir MLKitTextRecognition 5.0.0)"
bundle="$RES/LatinOCRResources.bundle"
mkdir -p "$bundle"
cp -R "$recognition/Resources/LatinOCRResources/." "$bundle/"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleIdentifier</key>
    <string>org.cocoapods.LatinOCRResources</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>LatinOCRResources</string>
    <key>CFBundlePackageType</key>
    <string>BNDL</string>
    <key>CFBundleShortVersionString</key>
    <string>5.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
</dict>
</plist>
PLIST

# 3. GoogleToolboxForMac (Defines + Logger + NSData+zlib subspecs) -> static library xcframework.
#    GTMLogger.m is manual reference counting; GTMNSData+zlib.m is ARC (matches the podspec).
gtm="$(pod_dir GoogleToolboxForMac "$GTM_VERSION")"
echo "==> GoogleToolboxForMac $GTM_VERSION"
headers="$WORK/gtm-headers"
mkdir -p "$headers"
cp "$gtm/GTMDefines.h" "$gtm/Foundation/GTMLogger.h" "$gtm/Foundation/GTMNSData+zlib.h" "$headers/"
cat > "$headers/module.modulemap" <<'MODULEMAP'
module GoogleToolboxForMac {
    header "GTMDefines.h"
    header "GTMLogger.h"
    header "GTMNSData+zlib.h"
    export *
}
MODULEMAP

build_gtm() {
    local sdk="$1" dir="$WORK/gtm-$1"
    shift
    mkdir -p "$dir"
    local libs=()
    for target in "$@"; do
        local objs="$dir/$target"
        mkdir -p "$objs"
        local flags=(-isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" -target "$target" -Os -DNDEBUG=1 -I "$gtm" -I "$gtm/Foundation")
        xcrun --sdk "$sdk" clang "${flags[@]}" -fno-objc-arc -c "$gtm/Foundation/GTMLogger.m" -o "$objs/GTMLogger.o"
        xcrun --sdk "$sdk" clang "${flags[@]}" -fobjc-arc -c "$gtm/Foundation/GTMNSData+zlib.m" -o "$objs/GTMNSData+zlib.o"
        libtool -static -o "$objs/libGoogleToolboxForMac.a" "$objs"/*.o
        libs+=("$objs/libGoogleToolboxForMac.a")
    done
    lipo -create "${libs[@]}" -output "$dir/libGoogleToolboxForMac.a"
}

build_gtm iphoneos "arm64-apple-ios$MIN_IOS"
build_gtm iphonesimulator "arm64-apple-ios$MIN_IOS-simulator" "x86_64-apple-ios$MIN_IOS-simulator"

xcodebuild -create-xcframework \
    -library "$WORK/gtm-iphoneos/libGoogleToolboxForMac.a" -headers "$headers" \
    -library "$WORK/gtm-iphonesimulator/libGoogleToolboxForMac.a" -headers "$headers" \
    -output "$OUT/GoogleToolboxForMac.xcframework" >/dev/null
cp "$gtm/LICENSE" "$LIC/GoogleToolboxForMac-LICENSE"

echo "Done. Frameworks:"
du -sh "$OUT"/*.xcframework "$bundle"
