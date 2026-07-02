#!/bin/bash
# Compile-checks everything without needing signing set up:
#   1. MacDeckKit unit tests (protocol round-trips)
#   2. MacDeckServer (macOS app)
#   3. MacDeckClient (iOS app, generic device, signing disabled)
# This is the loop command for fixing compile errors. Signing/team setup
# is only needed later, to actually run on devices (see docs/BUILD.md).
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d MacDeck.xcodeproj ]; then
    ./scripts/bootstrap.sh
fi

echo "==> MacDeckKit tests"
(cd Packages/MacDeckKit && swift test)

echo "==> MacDeckServer (macOS)"
xcodebuild -project MacDeck.xcodeproj -scheme MacDeckServer \
    -configuration Debug \
    CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" \
    build

echo "==> MacDeckClient (iOS)"
xcodebuild -project MacDeck.xcodeproj -scheme MacDeckClient \
    -configuration Debug \
    -destination 'generic/platform=iOS' \
    CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" \
    build

echo "All targets built clean."
