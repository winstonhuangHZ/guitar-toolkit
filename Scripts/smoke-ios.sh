#!/usr/bin/env bash
# This uses only a simulator, never a connected personal device. The caller
# generates Platforms/iOS/GuitarTuner.xcodeproj with XcodeGen first.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
udid="$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
choices = [(tuple(map(int, runtime.rsplit("iOS-", 1)[1].split("-"))), device["udid"])
           for runtime, entries in devices.items() if "iOS-" in runtime
           for device in entries if device["name"].startswith("iPhone") and device["isAvailable"]]
if not choices:
    sys.exit("No available iPhone simulator runtime")
print(max(choices)[1])')"
xcrun simctl bootstatus "$udid" -b
derived="$PWD/build/ios-derived"
xcodebuild -project Platforms/iOS/GuitarTuner.xcodeproj -scheme GuitarTuner \
  -configuration Debug -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$derived" build
app="$derived/Build/Products/Debug-iphonesimulator/Guitar Toolkit.app"
identifier="$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")"
xcrun simctl install "$udid" "$app"
result="$(xcrun simctl launch --terminate-running-process "$udid" "$identifier")"
echo "$result"
pid="$(echo "$result" | awk -v expected="$identifier:" '$1 == expected && $2 ~ /^[0-9]+$/ {print $2}')"
test -n "$pid"
# simctl launch can succeed immediately before a launch crash.
sleep 5
kill -0 "$pid"
xcrun simctl io "$udid" screenshot build/simulator-launch.png
test -s build/simulator-launch.png
xcrun simctl terminate "$udid" "$identifier"

# Exercise the actual Practice navigation, worksheet and storage on this simulator.
# Leave manual launch smoke runs unchanged unless the UI pass is requested.
if [[ "${RUN_SETUP_UI:-0}" == 1 ]]; then
  results="$(mktemp -d "$PWD/build/setup-ui.XXXXXX")/Setup.xcresult"
  status=0
  xcodebuild -project Platforms/iOS/GuitarTuner.xcodeproj -scheme GuitarTuner \
    -configuration Debug -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$derived" \
    -parallel-testing-enabled NO -only-testing:GuitarSetupUITests -resultBundlePath "$results" test || status=$?
  xcrun xcresulttool export attachments --path "$results" --output-path "$(dirname "$results")/screens"
  find "$(dirname "$results")/screens" -type f | grep -Ei '\.(png|jpg|jpeg|heic)$'
  exit "$status"
fi
