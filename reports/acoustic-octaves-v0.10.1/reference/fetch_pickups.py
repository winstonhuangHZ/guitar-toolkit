"""Optional GuitarSet 1.1.0 witnesses. Read only nine original six-channel ZIP
members, about 71 MB total. Each decompressed WAV is SHA-256 checked. This does
not verify the rest of the archive. Never check the download directory into git.
"""
import argparse
import binascii
import hashlib
from pathlib import Path
import struct
import subprocess
import zlib

URL = 'https://zenodo.org/records/3371780/files/audio_hex-pickup_original.zip?download=1'
MANIFEST = Path(__file__).with_name('pickup-manifest.txt')


def witnesses():
    for line in MANIFEST.read_text().splitlines():
        name, start, end, crc, digest = line.split()
        if Path(name).name != name or not name.endswith('_hex.wav'):
            raise ValueError('Invalid WAV name')
        yield name, int(start), int(end), int(crc, 16), digest


def unpack(data, name, crc):
    # Standard ZIP local file header. These published members use raw DEFLATE.
    magic, _, flags, method, _, _, _, _, _, n, m = struct.unpack_from('<4s5H3I2H', data)
    if (magic != b'PK\x03\x04' or flags & 1 or method != 8
            or data[30:30+n] != name.encode()):
        raise ValueError(f'Unexpected ZIP member: {name}')
    raw = zlib.decompress(data[30+n+m:], -15)
    if binascii.crc32(raw) != crc:
        raise ValueError(f'Bad CRC: {name}')
    return raw


def fetch(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for name, start, end, crc, digest in witnesses():
        target = folder / name
        if target.exists():
            if hashlib.sha256(target.read_bytes()).hexdigest() == digest:
                continue
            raise FileExistsError(target)
        data = subprocess.check_output([
            'curl', '-fsSL', '--retry', '2', '--max-filesize', str(end-start),
            '-r', f'{start}-{end-1}', '--max-time', '120', URL])
        if len(data) != end-start:
            raise ValueError(f'Missing byte range for {name}')
        raw = unpack(data, name, crc)
        if hashlib.sha256(raw).hexdigest() != digest:
            raise ValueError(f'Unexpected digest: {name}')
        with target.open('xb') as f:
            f.write(raw)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('out', type=Path)
    fetch(parser.parse_args().out)
