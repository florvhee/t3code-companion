#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -swift-version 5 Sources/{Activity,ActivityPanel,LocalStatus,Status,PetArt,Motion,Gestures,Playback,Pet}.swift Tests/Checks.swift -o .build/checks
.build/checks
