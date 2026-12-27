#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
clang -fobjc-arc -fblocks -mmacosx-version-min=14.0 -c Tests/Sim.m -o build/PreviewSim.o
swiftc -D PREVIEW -D DESK_TEST -target arm64-apple-macosx14.0 -import-objc-header Tests/Sim.h Sources/{Model,SettingsFile,Scout,Mouse,Rules,RulesView,Store,Response,QuickActions,Views,Glass,Studio3D,Models3D,Sheets,Tray,Transfer,Saturn,Board,KeyEditor,MouseViews,Artwork}.swift Tests/Preview.swift build/PreviewSim.o -o build/Preview
build/Preview
