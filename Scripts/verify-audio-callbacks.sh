#!/usr/bin/env bash
#
# Regression guard for the crash that killed the app the moment the microphone was
# granted:
#
#   closure #1 in TunerController.startEngine()  ->  dispatch_assert_queue_fail  ->  SIGILL
#
# Cause: a closure literal written inside a `@MainActor` method inherits main-actor
# isolation when the Objective-C block type is not `@Sendable` — `AVAudioNodeTapBlock` and
# `AVAudioSourceNodeRenderBlock` are both unannotated. AVFAudio then calls the block on
# its realtime thread and the Swift runtime's isolation check traps.
#
# Fix: build those closures in a `nonisolated` function (see TunerController.makeTapHandler).
#
# This script proves the fix at the codegen level by disassembling the built binary and
# asserting that no callback which receives an AVAudioPCMBuffer performs an actor-isolation
# check. Run it after changing anything in the audio graph:
#
#   swift build && ./Scripts/verify-audio-callbacks.sh
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
if [[ $# -gt 0 ]]; then
  BIN="$1"
else
  BIN="$(swift build -c debug --show-bin-path)/GuitarTunerMac"
fi
if [[ ! -f "$BIN" || ! -x "$BIN" ]]; then
  echo "Missing executable: $BIN. Run swift build -c debug first." >&2
  exit 1
fi
TMP="$(mktemp -d "${TMPDIR:-/tmp}/guitar-callbacks.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
otool -tV "$BIN" > "$TMP/disassembly"
[[ -s "$TMP/disassembly" ]] || { echo "Empty disassembly" >&2; exit 1; }
python3 "$ROOT/Scripts/verify_audio_callbacks.py" "$TMP/disassembly"
