#!/bin/bash
# The scroll test in the iPhone's Safari (needs a Mac with Xcode, xcodegen and ffmpeg).
#   scripts/scroll/run.sh <folder of the site> <path, e.g. /> <small|current> <output folder>
set -euo pipefail
site=$1 path=$2 size=$3 out=$4 here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out" && out=$(cd "$out" && pwd)

if [ "$size" = small ]; then
  # The newest iOS on the smallest iPhone that still gets it.
  ios=$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys; print(max((r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS"), key=lambda r: [int(n) for n in r["version"].split(".")])["identifier"])')
  phone=$(xcrun simctl create "Small iPhone" com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation "$ios")
else
  phone=$(xcrun simctl list devices available -j | python3 "$here/../pick_simulator.py")
fi

python3 "$here/server.py" "$site" "$out" & server=$!
trap 'kill $server 2>/dev/null || true' EXIT
(cd "$here" && xcodegen generate -q)
xcrun simctl boot "$phone" || true
xcodebuild build-for-testing -project "$here/Scroll.xcodeproj" -scheme Scroll -destination "id=$phone" -derivedDataPath /tmp/scroll \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO > /tmp/build.log 2>&1 || { grep error: /tmp/build.log | sort -u; tail -20 /tmp/build.log; exit 1; }
xcrun simctl bootstatus "$phone" -b
# The very first start of Safari is slow; that is not what is tested here.
xcrun simctl openurl "$phone" "http://127.0.0.1:8080/__plain" || true
sleep 45

fail=0
run() { # name, look, path
  xcrun simctl ui "$phone" appearance "$2"
  curl -s "http://127.0.0.1:8080/__run?name=$1" > /dev/null
  xcrun simctl io "$phone" recordVideo --codec h264 --force "/tmp/$1.mp4" 2> /tmp/video.log & local video=$!
  for _ in $(seq 100); do grep -q started /tmp/video.log && break; sleep .1; done
  echo "{\"video\": $(python3 -c 'import time; print(round(time.time() * 1000))')}" >> "$out/$1.jsonl"
  TEST_RUNNER_PAGE=$3 xcodebuild test-without-building -project "$here/Scroll.xcodeproj" -scheme Scroll -destination "id=$phone" -derivedDataPath /tmp/scroll \
    > "$out/$1.log" 2>&1 & local test=$!
  # Xcode goes on for a minute after the last swipe. Nobody waits for that.
  while kill -0 $test 2>/dev/null && ! grep -q "Test Suite 'All tests' [pf]" "$out/$1.log"; do sleep 1; done
  kill -INT $video; wait $video || true
  kill $test 2>/dev/null || true; wait $test || true
  grep -q "Test Suite 'All tests' passed" "$out/$1.log" || { fail=1; echo "$1 failed"; grep -E "error:|failed" "$out/$1.log" | head || true; }
  ffprobe -v error -select_streams v -show_entries packet=pts_time -of csv=p=0 "/tmp/$1.mp4" | tr -d , | sort -n > "$out/$1.pts" || true
  ffmpeg -v error -y -i "/tmp/$1.mp4" -vf scale=402:-2 -fps_mode passthrough -c:v libx264 -crf 30 -preset superfast -pix_fmt yuv420p "$out/$1.mp4" || true
}
date
run "$size-plain" light /__plain
date
run "$size-day" light "$path"
date
run "$size-night" dark "$path"
date
for f in "$out"/*/*.png; do sips -Z 1300 -s format jpeg "$f" --out "${f%.png}.jpg" > /dev/null && rm "$f"; done
exit $fail
