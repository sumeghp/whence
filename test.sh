#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -swift-version 5 Sources/Clip.swift Tests/main.swift -o "$T/run" && "$T/run"
