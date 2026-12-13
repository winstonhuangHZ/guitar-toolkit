"""Instrument ONLY a disposable copy of the v0.10.0 source. No selection rule changes."""
from pathlib import Path
import shutil,sys
source,precision,tmp=map(Path,sys.argv[1:])
tmp.mkdir(parents=True,exist_ok=False)
kit="Sources/GuitarTunerKit"
shutil.copytree(source/kit/"Analysis",tmp/kit/"Analysis")
(tmp/kit/"Audio").mkdir()
shutil.copy2(source/kit/"Audio/AudioInputMode.swift",tmp/kit/"Audio")
pd=tmp/kit/"Analysis/PitchDetector.swift"
s=pd.read_text()
def patch(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
patch("    private var peaks:",'''    private(set) var traceFirst = 0
    private(set) var traceTallest = 0
    private(set) var traceSelected = 0
    private(set) var traceFine = false
    private(set) var traceInterpolatedHz = 0.0
    var tracePeaks: String { peaks.map { "\\($0.index):\\($0.value)" }.joined(separator: "|") }
    private var peaks:''')
patch("        let config = configuration\n        let effectiveGate","        traceFirst = 0; traceTallest = 0; traceSelected = 0; traceFine = false; traceInterpolatedHz = 0\n        let config = configuration\n        let effectiveGate")
patch("        guard peak.value >=", "        traceSelected = peak.index\n        guard peak.value >=")
patch("        if let lag = PitchFineRefinement", "        traceInterpolatedHz = frequency\n        if let lag = PitchFineRefinement")
patch("            return (sampleRate / lag, Double(peak.value), lag)", "            traceFine = true\n            return (sampleRate / lag, Double(peak.value), lag)")
patch("        let first = peaks.first { $0.value >= required } ?? tallest","        let first = peaks.first { $0.value >= required } ?? tallest\n        traceFirst = first.index; traceTallest = tallest.index")
pd.write_text(s)
s=(precision/'PrecisionReplay.swift').read_text()
patch('gate,clarity")','gate,clarity,first,tallest,selected,fine,interpolated_hz,peaks")')
patch("            print(fields.joined",'''            fields += [String(detector.traceFirst), String(detector.traceTallest), String(detector.traceSelected)]
            fields += [String(detector.traceFine), String(detector.traceInterpolatedHz), detector.tracePeaks]
            print(fields.joined''')
(tmp/'PrecisionReplay.swift').write_text(s)
shutil.copy2(precision/"build-precision.sh",tmp)
