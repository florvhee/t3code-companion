#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -swift-version 5 Sources/{Activity,ActivityPanel,LocalStatus,Status,Fox,Motion,Pet}.swift Tests/Checks.swift -o .build/checks
.build/checks
