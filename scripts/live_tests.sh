#!/usr/bin/env bash
# Run the opt-in probes: a public DoT resolver, a public DoQ resolver, the GeoIP
# service and the local Wi-Fi radio. Each of those tests skips unless its gate is
# set.
#
# The gate has to reach the XCTest host as `TEST_RUNNER_<NAME>`: xcodebuild
# strips that prefix and hands the variable to the test process, while a plain
# shell variable (`LANFI_LIVE_TESTS=1 xcodebuild test …`) never arrives there and
# every probe silently skips. That is why this script exists.
#
# Usage: ./scripts/live_tests.sh                      # the four probes
#        ./scripts/live_tests.sh -only-testing:LanFiTests/DoTClientTests
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [ ! -d LanFi.xcodeproj ]; then
    xcodegen generate
fi

if [ $# -eq 0 ]; then
    set -- \
        -only-testing:LanFiTests/DoTClientTests/testLiveDoTLookup \
        -only-testing:LanFiTests/DoQClientTests/testLiveDoQLookup \
        -only-testing:LanFiTests/DNSAddressAnnotationTests/testLiveAnnotationForAPublicAddress \
        -only-testing:LanFiTests/ScanModePlanTests/testHardwareCapabilitySmoke
fi

TEST_RUNNER_LANFI_LIVE_TESTS=1 \
TEST_RUNNER_LANFI_HARDWARE_SMOKE=1 \
    xcodebuild test \
    -project LanFi.xcodeproj \
    -scheme LanFi \
    -destination 'platform=macOS' \
    CODE_SIGNING_ALLOWED=NO \
    "$@"
