#!/bin/bash

# Reset accessibility permissions for MacDock
# Run this after rebuilding if minimize stops working

echo "============================================"
echo "MacDock Permission Reset Tool"
echo "============================================"
echo ""

# Kill MacDock if running
pkill -9 MacDock 2>/dev/null
echo "✓ Stopped MacDock"

# Get the app path
APP_PATH="$(cd "$(dirname "$0")" && pwd)/.build/MacDock.app"

if [ ! -d "$APP_PATH" ]; then
    echo "❌ MacDock.app not found at $APP_PATH"
    echo "   Run ./build_app.sh first"
    exit 1
fi

echo "✓ Found MacDock.app at: $APP_PATH"
echo ""

# Try to reset TCC database for this app (requires sudo)
echo "Attempting to reset accessibility permission..."
echo "(This may ask for your password)"
echo ""

# Get the bundle identifier
BUNDLE_ID=$(defaults read "$APP_PATH/Contents/Info.plist" CFBundleIdentifier 2>/dev/null)
echo "Bundle ID: $BUNDLE_ID"

# Remove from TCC database (if possible)
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
    "DELETE FROM access WHERE client='$BUNDLE_ID' AND service='kTCCServiceAccessibility'" 2>/dev/null

if [ $? -eq 0 ]; then
    echo "✓ Removed old permission entry"
else
    echo "⚠ Could not modify TCC database (this is normal on newer macOS)"
fi

echo ""
echo "============================================"
echo "MANUAL STEPS REQUIRED:"
echo "============================================"
echo ""
echo "1. Open System Settings → Privacy & Security → Accessibility"
echo ""
echo "2. Look for 'MacDock' in the list:"
echo "   - If it's there, REMOVE it (click -, or select and delete)"
echo "   - Then click '+' to add it again"
echo ""
echo "3. Navigate to: $APP_PATH"
echo "   - Select MacDock.app and click Open"
echo ""
echo "4. Make sure the checkbox next to MacDock is ENABLED"
echo ""
echo "5. Run MacDock again: open $APP_PATH"
echo ""
echo "============================================"
echo ""

# Open accessibility settings
read -p "Press Enter to open Accessibility settings..." 
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
