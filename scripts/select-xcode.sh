#!/bin/bash
# Uses the newest release of Xcode on a GitHub runner for the rest of the job.
# Apple only accepts uploads built with Xcode 26 or later, and macos-15 defaults to an older one.
set -euo pipefail
app=$(ls -d /Applications/Xcode_*.app | grep -vi -E 'beta|candidate' | sort -V | tail -1)
export DEVELOPER_DIR="$app/Contents/Developer"
version=$(xcodebuild -version | awk 'NR == 1 { print $2 }')
echo "Using Xcode $version from $app"
[ "${version%%.*}" -ge 26 ] || { echo "::error::Xcode 26 or later is needed, but the newest here is $version."; exit 1; }
echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"
