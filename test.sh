#!/bin/bash
# Runs all checks that need no keyboard.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Every text in the menu must exist in both languages.
for language in en uk; do
  plutil -lint -s "Resources/$language.lproj/Localizable.strings"
  sed -E 's/^"(.*)" = ".*$/\1/' "Resources/$language.lproj/Localizable.strings" | sort > "$work/$language"
done
diff "$work/en" "$work/uk"
{ grep -oE '(tr|entry)\("[^"]+"' Sources/app/Controller.swift | sed -E 's/^[a-z]+\("(.*)"$/\1/'
  grep -oE 'tr\(connecting \? "[^"]+" : "[^"]+"' Sources/app/Controller.swift | grep -oE '"[^"]+"' | tr -d '"'; } | sort -u > "$work/used"
diff "$work/used" "$work/en" && echo "Both languages are complete"

swiftc Sources/shared/*.swift Sources/app/{Score,ClaudeSettings}.swift Tests/main.swift -o "$work/tests"
"$work/tests"
