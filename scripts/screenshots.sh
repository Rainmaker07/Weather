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
for tab in today radar days warnings settings; do shot "$1" "$tab" --tab "$tab"; done
for page in sources compare notifications widgets places cards; do shot "$1" "page-$page" --tab settings --page "$page"; done
shot "$1" detail-day --detail day
shot "$1" detail-chart --detail chart
shot "$1" detail-pollen --detail pollen
shot "$1" app-icons --tab settings --app-icons
shot "$1" backgrounds --tab settings --backgrounds
shot "$1" bg-plain -background plain
shot "$1" bg-sky-rain -background sky -sampleCode 63
shot "$1" bg-sky-clear -background sky -sampleCode 0
shot "$1" bg-sky-storm -background sky -sampleCode 95 -still YES
shot "$1" bg-sky-snow-night -background sky -sampleCode 73 -sampleNight YES
shot "$1" bg-hills-rain -background hills -sampleCode 65
shot "$1" bg-hills-clear-night -background hills -sampleCode 0 -sampleNight YES
shot "$1" bg-window-rain -background window -sampleCode 63
shot "$1" bg-window-snow -background window -sampleCode 75
shot "$1" bg-window-fog -background window -sampleCode 45
shot "$1" bg-lines-rain -background lines -sampleCode 63
shot "$1" bg-lines-storm -background lines -sampleCode 96
shot "$1" bg-lines-snow -background lines -sampleCode 73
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
shot "$1" tiles-1 --cards tile:airQuality,pollen,sun,moon
shot "$1" tiles-2 --cards tile:uv,humidity,pressure,wind,temperature,precipitation
shot "$1" tiles-3 --cards tile:cloudCover,visibility,tides,stargazing,wind
shot "$1" sky-1 --cards details:sun,moon
shot "$1" pollen --cards details:pollen
shot "$1" sky-2 --cards details:photography,stargazing,activities
shot "$1" sky-compact --cards compact:sun,moon,photography,stargazing,activities
shot "$1" records-1 --cards verticalChart:tides,history
shot "$1" monthly-vertical --cards verticalChart:monthly
shot "$1" monthly-horizontal --cards horizontalChart:monthly
shot "$1" records-compact --cards compact:tides,history,monthly
for style in tallBars shortBars line text; do shot "$1" "rain-$style" --cards "$style:rain"; done
shot "$1" rain-compact --cards compact:rain
shot "$1" rain-map --cards tallBars:rain --radar-map
shot "$1" compact-3 --cards compact:airQuality,pollen,daily,hourly
