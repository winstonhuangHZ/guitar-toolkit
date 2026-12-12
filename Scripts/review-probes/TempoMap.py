#!/usr/bin/env python3
"""Synthetic tempo-map regression. Supply the repo root; mido 1.3.3 required."""
import io, pathlib, sys
root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
sys.path.insert(0, str(root / "Scripts" / "benchmarks"))
from score_pitch import extract_notes
import mido

for bpm in (90,120,150,180):
    midi = mido.MidiFile(type=1, ticks_per_beat=480)
    track = mido.MidiTrack()
    midi.tracks.append(track)
    track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm), time=0))
    track.append(mido.Message("note_on", note=60, velocity=90, time=0))
    track.append(mido.Message("note_off", note=60, velocity=0, time=1920))
    out = io.BytesIO()
    midi.save(file=out)
    events, meta = extract_notes(out.getvalue())
    expected = 4*mido.bpm2tempo(bpm)/1e6
    print(f"MIDI BPM={bpm} expected={expected:.6f} parsed={events[0]['end']:.6f} mido={meta['midi_length']:.6f} diff={events[0]['end']-expected:.6f}")
