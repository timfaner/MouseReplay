#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/self-tests"
mkdir -p "$BUILD_DIR"

CLANG_MODULE_CACHE_PATH="$ROOT_DIR/.build/ModuleCache" swiftc \
  "$ROOT_DIR/Sources/MouseReplay/Models/MouseReplayModels.swift" \
  "$ROOT_DIR/Sources/MouseReplay/Models/HotKeyModels.swift" \
  "$ROOT_DIR/Sources/MouseReplay/Support/Formatters.swift" \
  "$ROOT_DIR/Sources/MouseReplay/Services/ScriptStore.swift" \
  "$ROOT_DIR/Sources/MouseReplay/Services/PlaybackService.swift" \
  "$ROOT_DIR/Tests/MouseReplaySelfTests/main.swift" \
  -o "$BUILD_DIR/MouseReplaySelfTests"

"$BUILD_DIR/MouseReplaySelfTests"
