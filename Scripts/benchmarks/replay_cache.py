"""Content-address replay *pairs*. Only certify complete, matching output files."""
from functools import lru_cache
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


@lru_cache(maxsize=4)
def revision(binary):
    return dict(commit=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                binary=sha256(binary), scorer=sha256(Path(__file__).with_name("score_pitch.py")),
                schema=1)


def fingerprint(binary, audio, midi_bytes, flags):
    return dict(**revision(binary), audio=sha256(audio), midi=hashlib.sha256(midi_bytes).hexdigest(),
                flags=list(flags), baseline=os.environ.get("GUITAR_TUNER_BENCHMARK_BASELINE", "0"))


def valid(frames, scores, key):
    try:
        marker = json.loads(frames.with_suffix(".replay-key").read_text())
        return marker == dict(inputs=key, frames=sha256(frames), scores=sha256(scores))
    except (OSError, ValueError):
        return False


def certify(frames, scores, key):
    marker = dict(inputs=key, frames=sha256(frames), scores=sha256(scores))
    with tempfile.NamedTemporaryFile("w", dir=frames.parent, delete=False) as out:
        json.dump(marker, out, sort_keys=True)
    Path(out.name).replace(frames.with_suffix(".replay-key"))
