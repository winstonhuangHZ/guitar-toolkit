# Source ledger

| Source | Role |
| --- | --- |
| `83f2309af701725fc952d01a6c5bc7921a466c8c` | Tagged v0.10.0, original score and census |
| `2eb184b1b7c5262d0d9af8ea51e56833c6776953` | Odd-partial evidence with phase veto, isolated development candidate |
| `b9481a9e4a6bb13a803301eac3df7ee6f2430570` | Measured alternate for weak downward transitions, isolated development candidate |
| `721e2586a79f84cee52da5e2089ba518faa87df9` | Neighbouring-fret re-centre, isolated development candidate |
| `b891c8dfc189bfdda9a01107c89f4ca2be7a4473` | Frozen paired test of all three changes |

[Source archive](source-history.bundle) preserves the exact tested and original commit objects, not just their short hashes. In a Git clone containing the tagged release, run `git bundle verify reports/acoustic-octaves-v0.10.1/source-history.bundle`. The bundle refs are for provenance, not public product tags. [Paired results](runs/paired.json) and [original and introduced octave outcomes](runs/octave-outcomes.csv) are append-only evidence here.
