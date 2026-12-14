"""Make a reproducible virtual mic fixture; not a recorded guitar benchmark."""
from __future__ import annotations

import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 48_000


def write_fixture(path: Path) -> None:
    rng = random.Random(5918)
    # C x32010 followed by Dm xx0231, two ordinary guitar shapes.
    events = [(0.30, [48, 52, 55, 60, 64]), (4.10, [50, 57, 62, 65])]
    samples = [0.0] * (RATE * 8)
    for start, notes in events:
        for i, midi in enumerate(notes):
            frequency = 440 * 2 ** ((midi - 69) / 12)
            start_sample = int((start + i * 0.011) * RATE)
            phase = rng.uniform(0, 2 * math.pi)
            for j in range(2 * RATE):
                t = j / RATE
                amp = 0.079 * min(1, t / 0.006) * math.exp(-2.6 * t)
                samples[start_sample + j] += amp * (
                    math.sin(2 * math.pi * frequency * t + phase)
                    + 0.37 * math.sin(2 * math.pi * 2 * frequency * t + phase) * math.exp(-1.4 * t)
                    + 0.20 * math.sin(2 * math.pi * 3 * frequency * t + phase) * math.exp(-2.1 * t)
                )
    with wave.open(str(path), 'wb') as wav:
        wav.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        wav.writeframes(b''.join(struct.pack('<h', round(32767 * max(-1, min(1, s)))) for s in samples))


if __name__ == '__main__':
    write_fixture(Path(sys.argv[1]))
