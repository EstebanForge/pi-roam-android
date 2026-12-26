#!/usr/bin/env bash
# Builds PiRoamTsnet.xcframework (tsnet node + loopback proxy) for iOS.
# Needs macOS with Xcode installed; gomobile refuses iOS targets elsewhere.
set -euo pipefail
cd "$(dirname "$0")/../tsnet"
go mod tidy
gomobile bind -target=ios -tags ios -o ../Frameworks/PiRoamTsnet.xcframework .
echo "built ios/Frameworks/PiRoamTsnet.xcframework"
