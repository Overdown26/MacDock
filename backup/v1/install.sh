#!/bin/bash

# Install MacDock to Applications folder

echo "📦 Installing MacDock..."

# Check if MacDock.app exists
if [ ! -d ".build/MacDock.app" ]; then
    echo "❌ MacDock.app not found. Run ./build_app.sh first."
    exit 1
fi

# Kill running MacDock
pkill -9 MacDock 2>/dev/null || true

# Remove old version
if [ -d "/Applications/MacDock.app" ]; then
    echo "🗑️  Removing old version..."
    rm -rf /Applications/MacDock.app
fi

# Copy new version
echo "📥 Installing to /Applications..."
cp -r .build/MacDock.app /Applications/

echo "✅ MacDock installed successfully!"
echo ""
echo "You can now:"
echo "  - Open MacDock from Launchpad or Applications folder"
echo "  - Enable 'Launch at Login' in MacDock Settings"
echo ""
echo "To run now:"
echo "  open /Applications/MacDock.app"
