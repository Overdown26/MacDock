#!/bin/bash
pkill -9 MacDock
cd "$(dirname "$0")"
swift build -c release
if [ $? -eq 0 ]; then
    ./.build/release/MacDock > debug_log.txt 2>&1 &
    echo "✅ MacDock started! Logs are in debug_log.txt"
else
    echo "❌ Build failed!"
fi
