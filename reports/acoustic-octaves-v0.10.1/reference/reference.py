"""Independent input audit for a GuitarSet error census. Never alters the score.

Requires Python 3.10+, NumPy and SciPy. Input: CSV from eligible.py, official
GuitarSet 1.1.0 annotation.zip and audio_mono-mic.zip. Optional raw pickup
witnesses from fetch_pickups.py. No clip names or annotation information are
passed into the app. The two trailing windows overlap; agreement is a sensitivity
check, NOT an independent trial. Evidence categories are not causal labels.
"""
import argparse
from bisect import bisect_left
from collections import Counter
import csv
import hashlib
import io
import json
from math import log2
from pathlib import Path
import zipfile

import numpy as np
from scipy.io.wavfile import read as wav
from scipy.signal import find_peaks

from fetch_pickups import witnesses

RATE = 44100
FFT = 65536
BINS = np.fft.rfftfreq(FFT, 1/RATE)


def cents(x, y):
    return 1200 * log2(x/y)


def audio(raw, channels):
    rate, pcm = wav(io.BytesIO(raw))
    if rate != RATE or pcm.dtype != np.int16 or pcm.shape[1:] != channels:
        raise ValueError('Unexpected source format')
    return pcm


def spectrum(x):
    x = x.astype(float)
    win = np.hanning(len(x))
    transformed = np.fft.rfft((x-x.mean(axis=0)).T * win, FFT)
    return 20*np.log10(np.maximum(abs(transformed), 1e-10))


def peaks(x):
    db = spectrum(x)
    pk = find_peaks(db, prominence=6)[0]
    pk = pk[(BINS[pk] >= 45) & (BINS[pk] < 4000)]
    if not len(pk):
        return []
    top = db[pk].max()
    return sorted([(BINS[k], db[k]-top) for k in pk], key=lambda p: -p[1])


def agreement(x):
    # One reproducible threshold, chosen for diagnosis rather than performance.
    # Hann sidelobes start below -30 dB, and a 24 dB cut preserves faint H1.
    short, long = peaks(x[-4096:]), peaks(x)
    pairs = []
    for hz, db in short:
        for freq, level in long:
            if min(db, level) >= -24 and abs(hz-freq) <= max(3, hz*0.015):
                pairs.append((hz, freq, db, level))
                break
    return pairs


def context(annotations, row):
    t, source = float(row['time']), 6-int(row['string'])
    other, central = 0, []
    for s, data in annotations.items():
        times = data['time']
        start, end = ((float(row['onset']), float(row['offset'])) if s == source
                      else (t-4096/RATE, t))
        i, j = bisect_left(times, start), bisect_left(times, end)
        hz = [a['frequency'] for a in data['value'][i:j] if a['voiced'] and a['frequency'] > 0]
        if s != source:
            other += bool(hz)
        else:
            central = hz
    return other, float(np.median(central))


def witness(x, string, f):
    # Raw hex includes bleed; only corroborate peaks separately visible on a
    # different channel. Never infer whether intentionally plucked or ringing.
    levels = spectrum(x)
    band = (BINS >= 45) & (BINS < 4000)
    top = levels[:, band].max()
    strongest = [round(float(BINS[band][np.argmax(v)]), 2) for v in levels[:, band]]
    result = dict(hex_peaks_6_to_1='|'.join(map(str, strongest)),
                  other_string='', other_hz='', other_db='', other_advantage_db='')
    if f is None:
        return result
    candidates = []
    for i, chan in enumerate(levels):
        if i == 6-string:
            continue
        keys = find_peaks(chan, prominence=6)[0]
        for k in keys[abs(BINS[keys]-f) <= max(3, f*.015)]:
            diff = chan[k]-levels[6-string, k]
            if chan[k] >= top-30 and diff >= 6:
                candidates.append((chan[k]-top, 6-i, BINS[k], diff))
    if candidates:
        db, s, hz, diff = max(candidates)
        result.update(other_string=s, other_hz=round(hz, 2), other_db=round(db, 2),
                      other_advantage_db=round(diff, 2))
    return result


def components(pairs, ref):
    fundamental = next((p for p in pairs if all(abs(cents(f, ref)) <= 50 for f in p[:2])), None)
    # Up: does the actual lower fundamental survive both windows?
    # Down: is there a different, strong component below the reference?
    low = next((p for p in pairs if max(p[:2]) < .85*ref and min(p[2:]) >= -18), None)
    return fundamental, low


def analyse(r, annotations, pcm, pickup):
    t, ref = float(r['time']), float(r['ref_hz'])
    end = round(t*RATE)
    pairs = agreement(pcm[end-6615:end])
    other, centre = context(annotations, r)
    fundamental, low = components(pairs, ref)
    conflict = abs(abs(cents(ref, centre))-1200) <= 50
    if conflict:
        mode = 'contour_register_conflict'
    elif r['direction'] == 'up':
        mode = 'up_H1_visible' if fundamental else 'up_H1_unresolved'
    elif low is None:
        mode = 'down_no_strong_low'
    elif all(abs(cents(f, ref/2)) <= 50 for f in low[:2]):
        mode = 'down_strong_near_half'
    else:
        mode = 'down_strong_other_low'
    result = {k: r[k] for k in ('clip', 'time', 'event', 'direction', 'ref_hz')}
    result.update(evidence=mode, event_contour_median_hz=round(centre, 3),
                  other_voiced_strings=other)
    for name, p in [('h1', fundamental), ('low', low)]:
        for tag, v in zip(('hz_93', 'hz_150', 'db_93', 'db_150'), p or ('',)*4):
            result[f'{name}_{tag}'] = round(v, 2) if v != '' else ''
    if pickup is not None:
        result.update(witness(pickup[end-6615:end], int(r['string']), low[1] if low else None))
    return result


def audit(args):
    with args.census.open() as f:
        rows = list(csv.DictReader(f))
    if not rows:
        raise ValueError('No errors to audit')
    if len(set((r['clip'], r['time']) for r in rows)) != len(rows):
        raise ValueError('Duplicate clip/time')
    hashes = {name: digest for name, _, _, _, digest in witnesses()} if args.pickups else {}
    result = []
    with zipfile.ZipFile(args.dataset / 'audio_mono-mic.zip') as mic, \
            zipfile.ZipFile(args.dataset / 'annotation.zip') as labels:
        last = None
        for r in rows:
            if r['clip'] != last:
                last = r['clip']
                pcm = audio(mic.read(last+'_mic.wav'), ())
                ann = json.loads(labels.read(last+'.jams'))['annotations']
                annotations = {int(a['annotation_metadata']['data_source']): a['data']
                               for a in ann if a['namespace'] == 'pitch_contour'}
                pickup = None
                name = last+'_hex.wav'
                if name in hashes:
                    raw = (args.pickups/name).read_bytes()
                    if hashlib.sha256(raw).hexdigest() != hashes[name]:
                        raise ValueError(f'Unexpected pickup digest: {name}')
                    pickup = audio(raw, (6,))
                    if len(pickup) != len(pcm):
                        raise ValueError('Witness length mismatch')
            result.append(analyse(r, annotations, pcm, pickup))
    keys = list(dict.fromkeys(k for item in result for k in item))
    with args.output.open('w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=keys, lineterminator='\n')
        writer.writeheader()
        writer.writerows(result)
    print('evidence: frames, distinct note events, distinct clips (not additive)')
    for kind, n in sorted(Counter(item['evidence'] for item in result).items()):
        subset = [item for item in result if item['evidence'] == kind]
        print(kind, n, len({r['event'] for r in subset}), len({r['clip'] for r in subset}))
    print('Other annotated strings voiced:', sum(bool(r['other_voiced_strings']) for r in result))
    captured = [r for r in result if 'hex_peaks_6_to_1' in r]
    print('Hex frames, strong low in mic, corroborated by another channel:',
          len(captured), sum(bool(r['low_hz_150']) for r in captured),
          sum(bool(r['other_string']) for r in captured))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('census', type=Path)
    parser.add_argument('dataset', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--pickups', type=Path)
    audit(parser.parse_args())
