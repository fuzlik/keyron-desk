#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
clang -fobjc-arc -fblocks -mmacosx-version-min=14.0 -c Tests/Sim.m -o build/Sim.o
swiftc -D DESK_TEST -target arm64-apple-macosx14.0 -import-objc-header Tests/Sim.h Sources/{Model,SettingsFile,Scout,Mouse,Rules,Store,Response,Models3D,Studio3D,Artwork,QuickActions,AppFocus,KeyRuntime}.swift Tests/Integration.swift Tests/RulesTest.swift Tests/MouseTests.swift Tests/ScoutTests.swift Tests/QuickTests.swift Tests/TransferTests.swift Tests/GlassTests.swift build/Sim.o -o build/Integration
build/Integration
