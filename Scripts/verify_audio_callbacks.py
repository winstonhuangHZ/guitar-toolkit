"""Fail closed on unrecognised Apple otool output, or an isolated realtime closure."""
from pathlib import Path
import re
import sys

LABEL = re.compile(r"^\s*(\S.*?):\s*$")
INSTRUCTION = re.compile(r"^\s*[0-9a-fA-F]{8,16}\s+\S")
ISOLATION = re.compile(r"isCurrentExecutor|checkIsolated|reportUnexpectedExecutor|dispatch_assert_queue")
FACTORIES = ("makeTapHandler", "makeInputProbeHandler")


def callbacks(lines):
    current = None
    for line in lines:
        if match := LABEL.fullmatch(line):
            if current:
                yield current
            name = match[1]
            # Debug symbols in otool may be Swift-mangled (…cfU_) or demangled.
            # Merely returning an AVAudioPCMBuffer is not a realtime callback.
            closure = "closure #" in name or "cfU" in name or "cfu_" in name
            audio = any(part in name for part in (*FACTORIES, "AVAudioPCMBuffer", "AudioBufferList", "didPlay"))
            current = (name, []) if closure and audio else None
        elif current and INSTRUCTION.match(line):
            current[1].append(line.rstrip())
    if current:
        yield current


def verify(lines):
    checked = list(callbacks(lines))
    if not checked:
        raise ValueError("No recognised audio callback symbols; check the debug binary and parser.")
    for name, body in checked:
        if not body:
            raise ValueError(f"Empty callback disassembly: {name}")
        for line in body:
            if ISOLATION.search(line):
                raise ValueError(f"Actor-isolation check in {name}: {line}")
    for factory in FACTORIES:
        if not any(factory in name for name, _ in checked):
            raise ValueError(f"Missing callback for {factory}; do not silently skip this tap.")
    return len(checked)


if __name__ == "__main__":
    try:
        with Path(sys.argv[1]).open(errors="replace") as source:
            print(f"Verified {verify(source)} audio closures: no emitted isolation checks.")
    except (OSError, ValueError) as exc:
        sys.exit(str(exc))
