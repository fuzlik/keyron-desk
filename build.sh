#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
# Keep Finder metadata from a synced Documents folder out of the signed bundle.
stage=$(mktemp -d "${TMPDIR:-/tmp}/KeyronBuild.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Keyron Desk.app"
mkdir -p "$app/Contents/"{MacOS,Resources,Helpers,Library/LaunchAgents}
cp Info.plist "$app/Contents/Info.plist"
plutil -lint Resources/local.keyron.desk.agent.plist
cp Resources/local.keyron.desk.agent.plist "$app/Contents/Library/LaunchAgents/"
clang -fobjc-arc -fblocks -O2 -Wall -mmacosx-version-min=14.0 -c Sources/HID.m -o build/HID.o
common=(-target arm64-apple-macosx14.0 -import-objc-header Sources/HID.h Sources/Model.swift Sources/SettingsFile.swift Sources/Scout.swift Sources/Rules.swift Sources/Mouse.swift build/HID.o -framework IOKit)
if [[ "${1:-}" == "--release" ]]; then common+=(-O); fi
swiftc "${common[@]}" Sources/Agent.swift -o build/KeyronProfile
swiftc "${common[@]}" Sources/{App,Store,Response,QuickActions,Views,Glass,Studio3D,Models3D,Sheets,Tray,Transfer,Saturn,Board,KeyEditor,MouseViews,Artwork,RulesView,AppFocus,KeyRuntime}.swift -o "$app/Contents/MacOS/KeyronDesk"
swift Icon.swift
iconutil -c icns build/Desk.iconset -o "$app/Contents/Resources/Desk.icns"
codesign --force --sign - --identifier local.keyron.desk.agent build/KeyronProfile
ditto --noextattr --norsrc build/KeyronProfile "$app/Contents/Helpers/KeyronProfile"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto --noextattr --norsrc "$app" 'build/Keyron Desk.app'
# Synced folders may attach FinderInfo immediately after ditto.
# Strict verification runs above and again on the mounted release image.
codesign --verify --deep 'build/Keyron Desk.app'
