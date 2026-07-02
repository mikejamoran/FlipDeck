#!/bin/bash
# Installs XcodeGen if needed and generates MacDeck.xcodeproj.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
    if command -v brew >/dev/null 2>&1; then
        echo "Installing XcodeGen via Homebrew…"
        brew install xcodegen
    else
        echo "error: XcodeGen not found and Homebrew is not installed." >&2
        echo "Install Homebrew (https://brew.sh) or XcodeGen manually, then re-run." >&2
        exit 1
    fi
fi

xcodegen generate
echo "Generated MacDeck.xcodeproj"
