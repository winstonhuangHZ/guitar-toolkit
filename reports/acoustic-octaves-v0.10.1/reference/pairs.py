"""Specificity check: pair each event's first octave in each direction with
the nearest fresh, correct (within 50 cents) instant of that same annotated
event. Descriptive only: windows can overlap and many events cannot be paired.
Run from the archive directory, with eligible.py and acoustic.py on PYTHONPATH.
"""
from collections import Counter, defaultdict
from pathlib import Path
import csv
import sys
import zipfile
import eligible
import reference


def pair(replays, dest):
    events = defaultdict(list)
    for frame in eligible.all_data(replays):
        events[frame['event']].append(frame)
    rows = []
    with zipfile.ZipFile('audio_mono-mic.zip') as mic:
        last = None
        for event, frames in events.items():
            clean = [r for r in frames if r['stable_err'] is not None and abs(r['stable_err']) <= 50]
            for direction in ('up', 'down'):
                errors = [r for r in frames if r['direction'] == direction]
                if not errors:
                    continue
                row = dict(event=event, direction=direction, first=errors[0]['time'], other='',
                           first_H1_db='', first_low_db='', other_H1_db='', other_low_db='')
                rows.append(row)
                if not clean:
                    continue
                clip = errors[0]['clip']
                if last != clip:
                    last = clip
                    pcm = reference.audio(mic.read(clip+'_mic.wav'), ())
                # Integer hop index avoids floating point tie-break artefacts.
                other = min(clean, key=lambda r: (abs(round((r['time']-row['first'])*20)), r['time']))
                row['other'] = other['time']
                for key, r in (('first', errors[0]), ('other', other)):
                    end = round(r['time']*reference.RATE)
                    pairs = reference.agreement(pcm[end-6615:end])
                    h1, low = reference.components(pairs, r['ref_hz'])
                    for label, p in [('H1', h1), ('low', low)]:
                        if p:
                            row[f'{key}_{label}_db'] = round(p[2], 2)
    if rows:
        eligible.write(dest, rows)
    for direction in ('up', 'down'):
        cases = [r for r in rows if r['direction'] == direction]
        matched = [r for r in cases if r['other'] != '']
        print(direction, len(cases), 'matched', len(matched))
        for label in ('H1', 'low'):
            print(label, 'visible on error vs control:')
            print(Counter(tuple(r[f'{k}_{label}_db'] != '' for k in ('first', 'other'))
                          for r in matched))


if __name__ == '__main__':
    pair(*map(Path, sys.argv[1:]))
