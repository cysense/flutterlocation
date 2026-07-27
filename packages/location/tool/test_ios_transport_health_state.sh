#!/usr/bin/env bash
set -euo pipefail

package_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output="$(mktemp "${TMPDIR:-/tmp}/location-transport-health-tests.XXXXXX")"
trap 'rm -f "$output"' EXIT

xcrun clang \
  -fobjc-arc \
  -framework Foundation \
  -I"$package_dir/ios/Classes" \
  "$package_dir/ios/Classes/RouteTrackerLocationTransportHealthState.m" \
  "$package_dir/ios/Tests/RouteTrackerLocationTransportHealthStateTests.m" \
  -o "$output"

"$output"
