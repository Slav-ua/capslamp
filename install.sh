#!/bin/bash
# Installs or updates CapsLamp:
#   curl -fsSL https://raw.githubusercontent.com/Slav-ua/capslamp/main/install.sh | bash
# After ./build.sh, "./install.sh build/CapsLamp.zip" installs your own build instead.
set -euo pipefail

install_capslamp() {
  local zip=${1:-} apps=${CAPSLAMP_APPS:-/Applications}
  local app="$apps/CapsLamp.app"
  [ "$(uname -s)" = Darwin ] || { echo "CapsLamp needs a Mac." >&2; return 1; }
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || { echo "CapsLamp needs macOS 13 or later." >&2; return 1; }

  if [ -z "$zip" ]; then
    zip="$work/CapsLamp.zip"
    curl -fL --progress-bar -o "$zip" https://github.com/Slav-ua/capslamp/releases/latest/download/CapsLamp.zip
  fi
  ditto -x -k "$zip" "$work/new"
  codesign --verify --strict "$work/new/CapsLamp.app"

  # macOS forgets "Start at login" when the app is replaced, so it is set again below.
  local login=""
  if [ -x "$app/Contents/MacOS/CapsLamp" ]; then login=$("$app/Contents/MacOS/CapsLamp" --login status || true); fi

  # Quits only the copy that is about to be replaced. It resets the light first.
  if pkill -TERM -f "^$app/Contents/MacOS/CapsLamp"; then sleep 1.5; fi
  if [ -e "$app" ]; then mv "$app" "$work/old.app"; fi
  if ! ditto "$work/new/CapsLamp.app" "$app"; then
    rm -rf "$app"
    if [ -e "$work/old.app" ]; then mv "$work/old.app" "$app"; fi
    echo "CapsLamp could not be copied to $apps." >&2
    return 1
  fi
  echo "Installed $app"
  case "$login" in *": on") "$app/Contents/MacOS/CapsLamp" --login on ;; esac
  if [ -z "${CAPSLAMP_APPS:-}" ]; then
    open "$app"
    echo "Click the Caps Lock icon in the menu bar, then Connect to Claude Code."
  fi
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
install_capslamp "$@"
