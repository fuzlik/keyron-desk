#!/bin/bash
# Run after ./build.sh --release and ./test.sh.
set -euo pipefail
cd "$(dirname "$0")"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
name="Keyron-Desk-$version-arm64.dmg"
stage=$(mktemp -d "${TMPDIR:-/tmp}/KeyronPackage.XXXXXXXX")
volume="$stage/volume"
mount="$stage/mount"
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$mount" -quiet || return; fi
    rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$volume" "$mount"
app="Keyron Desk.app"
agent="Contents/Library/LaunchAgents/local.keyron.desk.agent.plist"
ditto --noextattr --norsrc --noacl "build/$app" "$volume/$app"
cmp Info.plist "$volume/$app/Contents/Info.plist"
cmp Resources/local.keyron.desk.agent.plist "$volume/$app/$agent"
cmp build/KeyronProfile "$volume/$app/Contents/Helpers/KeyronProfile"
codesign --verify --strict --deep "$volume/$app"
ln -s /Applications "$volume/Applications"
hdiutil create -quiet -volname "Keyron Desk" -srcfolder "$volume" -fs HFS+ -format UDZO "$stage/$name"
hdiutil verify -quiet "$stage/$name"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$stage/$name"
mounted=true
test "$(readlink "$mount/Applications")" = /Applications
codesign --verify --strict --deep "$mount/$app"
program=$(plutil -extract BundleProgram raw "$mount/$app/$agent")
test "$program" = Contents/Helpers/KeyronProfile
test "$(lipo -archs "$mount/$app/$program")" = arm64
test "$(lipo -archs "$mount/$app/Contents/MacOS/KeyronDesk")" = arm64
test "$("$mount/$app/Contents/MacOS/KeyronDesk" --version)" = "Keyron Desk $version"
test "$("$mount/$app/$program" --version)" = "KeyronProfile $version"
hdiutil detach -quiet "$mount"
mounted=false
mv -f "$stage/$name" "build/$name"
(cd build && shasum -a 256 "$name" | tee "$name.sha256")
