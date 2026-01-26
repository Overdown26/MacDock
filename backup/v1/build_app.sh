#!/bin/bash

# Build MacDock.app

set -e

echo "🏗️  Building MacDock.app..."

# Clean previous builds
rm -rf .build/MacDock.app

# Build the executable (DEBUG MODE for now)
swift build

# Create app bundle structure
mkdir -p .build/MacDock.app/Contents/MacOS
mkdir -p .build/MacDock.app/Contents/Resources

# Copy executable (USE DEBUG VERSION)
cp .build/debug/MacDock .build/MacDock.app/Contents/MacOS/MacDock

# Copy Info.plist
cp Sources/Info.plist .build/MacDock.app/Contents/Info.plist

# Create PkgInfo
echo "APPL????" > .build/MacDock.app/Contents/PkgInfo

# Set permissions
chmod +x .build/MacDock.app/Contents/MacOS/MacDock

# Code sign (ad-hoc signature)
codesign --force --deep --sign - .build/MacDock.app

echo "✅ MacDock.app built successfully (DEBUG VERSION)!"
echo "📦 Location: .build/MacDock.app"
echo ""
echo "To install:"
echo "  cp -r .build/MacDock.app /Applications/"
echo ""
echo "To run:"
echo "  open .build/MacDock.app"
