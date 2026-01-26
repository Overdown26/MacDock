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

# Copy Language files
if [ -d Resources/Languages ]; then
    mkdir -p .build/MacDock.app/Contents/Resources/Languages
    cp Resources/Languages/*.json .build/MacDock.app/Contents/Resources/Languages/
fi

# Copy entitlements if exists
if [ -f MacDock.entitlements ]; then
    cp MacDock.entitlements .build/MacDock.app/Contents/
fi

# Create PkgInfo
echo "APPL????" > .build/MacDock.app/Contents/PkgInfo

# Set permissions
chmod +x .build/MacDock.app/Contents/MacOS/MacDock

# Code sign with entitlements (ad-hoc but with consistent identifier)
if [ -f MacDock.entitlements ]; then
    codesign --force --deep --sign - --entitlements MacDock.entitlements --identifier "com.macdock.app" .build/MacDock.app
else
    codesign --force --deep --sign - --identifier "com.macdock.app" .build/MacDock.app
fi

echo "✅ MacDock.app built successfully!"
echo "📦 Location: .build/MacDock.app"
echo ""
echo "⚠️  IMPORTANT: Grant Accessibility Permission!"
echo "   1. System Settings → Privacy & Security → Accessibility"
echo "   2. Click '+' and add: $(pwd)/.build/MacDock.app"
echo "   3. Make sure it's enabled (checkbox ON)"
echo ""
echo "To install to /Applications:"
echo "  ./install.sh"
echo ""
echo "To run:"
echo "  open .build/MacDock.app"
