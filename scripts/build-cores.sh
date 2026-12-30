#!/usr/bin/env bash
set -euo pipefail

# Unified entrypoint for RetroBoxCore multi-platform builds.
# Usage:
#   scripts/build-cores.sh <macos|linux|windows|android|source|auto> [args...]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-auto}"
if [[ $# -gt 0 ]]; then
  shift
fi

if [[ "$TARGET" == "auto" ]]; then
  case "$(uname -s)" in
    Darwin) TARGET="macos" ;;
    Linux)  TARGET="linux" ;;
    MINGW*|MSYS*|CYGWIN*) TARGET="windows" ;;
    *) echo "Unsupported host OS: $(uname -s)" >&2; exit 2 ;;
  esac
fi

case "$TARGET" in
  macos)
    exec bash "$SCRIPT_DIR/build-cores-macos.sh" "${1:-all}"
    ;;
  linux)
    exec bash "$SCRIPT_DIR/build-cores-linux.sh" "${1:-all}"
    ;;
  windows)
    exec pwsh -File "$SCRIPT_DIR/build-cores-windows.ps1" "$@"
    ;;
  android)
    ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
    if [[ $# -ge 2 ]]; then
      exec bash "$SCRIPT_DIR/build-cores-android.sh" "$@"
    else
      exec bash "$SCRIPT_DIR/build-cores-android.sh" "$ROOT/dist/android/jniLibs" "$ROOT/dist/android/assets" "$@"
    fi
    ;;
  source)
    exec bash "$SCRIPT_DIR/build-cores-source.sh" "$@"
    ;;
  *)
    echo "Usage: $0 <macos|linux|windows|android|source|auto> [args...]" >&2
    exit 2
    ;;
esac
