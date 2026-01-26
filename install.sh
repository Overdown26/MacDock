#!/bin/bash

# MacDock Installation Script

APP_NAME="MacDock.app"
BUILD_PATH=".build/$APP_NAME"
INSTALL_PATH="/Applications/$APP_NAME"

echo "🔨 Building MacDock..."
./build_app.sh

if [ ! -d "$BUILD_PATH" ]; then
    echo "❌ Build failed!"
    exit 1
fi

echo ""
echo "📦 Installing to Applications folder..."

# Kill running instance
pkill -x MacDock 2>/dev/null
sleep 1

# Remove old installation if exists
if [ -d "$INSTALL_PATH" ]; then
    echo "   Removing old version..."
    rm -rf "$INSTALL_PATH"
fi

# Copy new version
cp -R "$BUILD_PATH" "$INSTALL_PATH"

if [ -d "$INSTALL_PATH" ]; then
    echo "✅ MacDock installed to $INSTALL_PATH"
    echo ""
    echo "🚀 Starting MacDock..."
    open "$INSTALL_PATH"
    echo ""
    echo "📝 Notes:"
    echo "   - Use /Applications/MacDock.app from now on"
    echo "   - The .build/ version is for development only"
    echo "   - 'Launch at Login' will use the Applications version"
else
    echo "❌ Installation failed!"
    exit 1
fi
