#!/bin/bash
# Takes a screenshot of each tab, with sample data. Usage: screenshots.sh <simulator id> <path to .app>
set -euo pipefail
mkdir -p build/screenshots
xcrun simctl bootstatus "$1" -b
xcrun simctl install "$1" "$2"
for tab in today days warnings settings; do
  xcrun simctl launch --terminate-running-process "$1" com.rainmaker07.weathervane --sample --tab "$tab"
  sleep 6
  xcrun simctl io "$1" screenshot "build/screenshots/$tab.png"
done
