#!/bin/bash
# Builds build/CapsLamp.app for Intel and Apple silicon, and a zip of it.
# Needs only Apple's Command Line Tools: xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"
shared=Sources/shared
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for arch in x86_64 arm64; do
  options=(-O -target "$arch-apple-macos13.0")
  swiftc "${options[@]}" $shared/{Session,HookInput,HookEvent}.swift Sources/hook/main.swift -o "$work/hook-$arch" &
  hook=$!
  swiftc "${options[@]}" $shared/{Session,Board,Transcript}.swift Sources/app/*.swift -o "$work/app-$arch"
  wait $hook
done

app=build/CapsLamp.app
rm -rf "$app" build/CapsLamp.zip
mkdir -p "$app/Contents/MacOS"
lipo -create "$work"/app-* -output "$app/Contents/MacOS/CapsLamp"
lipo -create "$work"/hook-* -output "$app/Contents/MacOS/capslamp-hook"
cp Info.plist "$app/Contents/"
cp -R Resources "$app/Contents/Resources"
cp LICENSE THIRD-PARTY.md "$app/Contents/Resources/"
codesign --force --sign - "$app/Contents/MacOS/capslamp-hook" 2>/dev/null
codesign --force --sign - "$app" 2>/dev/null
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" build/CapsLamp.zip
echo "Built $app ($(lipo -archs "$app/Contents/MacOS/CapsLamp"))"
