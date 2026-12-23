#!/bin/bash
# Takes a screenshot of each tab, with sample data. Usage: screenshots.sh <simulator id> <path to .app>
set -euo pipefail
mkdir -p build/screenshots
xcrun simctl bootstatus "$1" -b
xcrun simctl install "$1" "$2"
shot() {  # name, then launch arguments
  name=$2
  xcrun simctl launch --terminate-running-process "$1" com.rainmaker07.weathervane --sample "${@:3}"
  sleep 6
  xcrun simctl io "$1" screenshot "build/screenshots/$name.png"
}
for tab in today days warnings settings; do shot "$1" "$tab" --tab "$tab"; done
for style in details chart icons compact; do
  shot "$1" "$style-1" --cards "$style:temperature,precipitation,wind"
  shot "$1" "$style-2" --cards "$style:uv,humidity,pressure"
done
shot "$1" details-3 --cards details:cloudCover,visibility,dataGrid
shot "$1" chart-3 --cards chart:cloudCover,visibility

for kind in hourly daily; do
  for style in horizontalStack horizontalChart verticalChart verticalStack; do
    shot "$1" "$kind-$style" --cards "$style:$kind"
  done
done
for style in systemCard redCard justified centred; do shot "$1" "alerts-$style" --cards "$style:alerts,airQuality,pollen"; done
shot "$1" compact-3 --cards compact:airQuality,pollen,daily,hourly
