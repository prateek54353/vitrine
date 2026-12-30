#!/bin/sh
set -eu
cd "$(dirname "$0")"
SRC=${SRC:-../../tweak/Sources}
SDK=$(xcrun --sdk macosx --show-sdk-path)
mkdir -p build
xcrun clang -target arm64-apple-ios26.0-macabi -isysroot "$SDK" -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" \
    -fobjc-arc -I"$SRC" main.m "$SRC/Shared/AnimatedCovers/SGCoverProcessor.m" \
    -framework UIKit -framework Foundation -framework AVFoundation -framework CoreMedia -framework CoreVideo \
    -framework ImageIO -framework CoreGraphics -o build/media
build/media
