#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Exercise the real archive codec without building the iOS access layer.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Only the config fields are needed. The native conversion depends on the app's bridging header.
sed -n '/^struct StatusBarConfig/,/    func toNative/ {
    /    func toNative/!p
}' Sources/Core/StatusBarStore.swift > "$work/Config.swift"
echo '}' >> "$work/Config.swift"

xcrun swiftc Sources/Core/BinaryPlist.swift Sources/Core/StatusBarArchive.swift \
    "$work/Config.swift" Tests/StatusBarArchiveTests.swift -o "$work/check"
"$work/check"
