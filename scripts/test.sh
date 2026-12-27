#!/bin/bash
# Compiles and runs the logic checks in tests/. They touch no window and no saved data.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build.noindex
swiftc -swift-version 5 src/app/{Screens,Model,WindowServer,Contents,Engine,Desktops,Inside}.swift tests/main.swift -o build.noindex/tests
build.noindex/tests
