#!/usr/bin/env bash
# Syntax check of every Luau file in src/ (catches typos before you open Studio).
# Usage: tools/check-syntax.sh        (run from anywhere; downloads the Luau compiler once into .tools/)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="0.749"
BIN=".tools/luau/luau-compile"

if [ ! -x "$BIN" ]; then
  case "$(uname -s)" in
    Darwin) ASSET="luau-macos.zip" ;;
    Linux) ASSET="luau-ubuntu.zip" ;;
    *) echo "Unsupported system: $(uname -s). Download Luau from https://github.com/luau-lang/luau/releases" >&2; exit 2 ;;
  esac
  mkdir -p .tools
  echo "Downloading Luau $VERSION ($ASSET)..."
  curl -fsSL -o ".tools/$ASSET" "https://github.com/luau-lang/luau/releases/download/$VERSION/$ASSET"
  unzip -oq ".tools/$ASSET" -d .tools/luau
  chmod +x .tools/luau/* 2>/dev/null || true
fi

failed=0
total=0
while IFS= read -r -d '' file; do
  total=$((total + 1))
  if ! output="$("$BIN" --text "$file" 2>&1 >/dev/null)"; then
    echo "SYNTAX ERROR in $file"
    echo "$output" | head -3
    failed=$((failed + 1))
  fi
done < <(find src -name '*.lua' -print0)

if [ "$failed" -gt 0 ]; then
  echo "FAILED: $failed of $total files have syntax errors."
  exit 1
fi
echo "OK: $total files, no syntax errors."
