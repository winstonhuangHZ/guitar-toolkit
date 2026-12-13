#!/usr/bin/env bash
# Usage: bash build.sh PATH_TO_CHECKOUT OUTPUT_EXECUTABLE
set -eu
export SWIFT_MODULECACHE_PATH="${SWIFT_MODULECACHE_PATH:-${TMPDIR:-/tmp}/gt-replay-module-cache}"
kit="$1/Sources/GuitarTunerKit"
here="$(cd "$(dirname "$0")" && pwd)"
files=()
for f in "$kit"/{Analysis,Chords,Practice,Scales,Settings}/*.swift "$kit"/Audio/{AnalysisPipeline,AudioInputMode,AudioSampleRingBuffer,InputLevelProbe,ToneSynthesizer,TunerLog}.swift; do
    if [[ "$f" != */SpectralTransform.swift ]]; then files+=("$f"); fi
done
case "$(uname)" in
Darwin) files+=("$kit/Analysis/SpectralTransform.swift") ;;
Linux)
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/SpectralTransform.swift"; rmdir "$tmp"' EXIT
    python3 - "$kit/Analysis/SpectralTransform.swift" "$tmp/SpectralTransform.swift" <<'PY'
from pathlib import Path
import sys
src = Path(sys.argv[1]).read_text()
assert src.count("        #else\n        return []\n") == 1
assert src.count("        #else\n        return false\n") == 1
src = src.replace('        #else\n        return false\n', '        #else\n        return true\n')
src = src.replace('        #else\n        return []\n', '''        #else
        // Portable, unnormalised forward radix-2 DFT. Keep the kit's Hann window.
        precondition(size.nonzeroBitCount == 1)
        var j = 0
        for i in 1..<size {
            var mask = size >> 1
            while j & mask != 0 { j ^= mask; mask >>= 1 }
            j ^= mask
            if i < j { realInput.swapAt(i, j) }
        }
        var half = 1
        while half < size {
            for k in 0..<half {
                let angle = -Double.pi * Double(k) / Double(half)
                let c = Float(cos(angle)), s = Float(sin(angle))
                for i in stride(from: k, to: size, by: half * 2) {
                    let b = i + half
                    let x = realInput[b] * c - imagInput[b] * s
                    let y = realInput[b] * s + imagInput[b] * c
                    realInput[b] = realInput[i] - x; imagInput[b] = imagInput[i] - y
                    realInput[i] += x; imagInput[i] += y
                }
            }
            half *= 2
        }
        for i in magnitudes.indices { magnitudes[i] = hypot(realInput[i], imagInput[i]) }
''')
Path(sys.argv[2]).write_text(src)
PY
    files+=("$tmp/SpectralTransform.swift" "-use-ld=lld") ;;
*) echo "Expected Linux or macOS" >&2; exit 2 ;;
esac
swiftc -module-cache-path "$SWIFT_MODULECACHE_PATH" -swift-version 6 -O -whole-module-optimization "${files[@]}" "$here/main.swift" -o "$2"
