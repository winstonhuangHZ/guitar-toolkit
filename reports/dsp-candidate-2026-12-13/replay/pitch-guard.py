"""Compare a named Software Revision using a5194f4 calibration and GuitarSet protocols."""
import concurrent.futures, csv, io, json, sys, zipfile
from pathlib import Path
import numpy as np
import calibration as cal
import acoustic as ac
import public_tuner as public


def save(path, obj):
    path.write_text(json.dumps(obj,indent=2,sort_keys=True,allow_nan=False)+"\n")


def pitch_guard(exe, name, folder, jobs, scope):
    with zipfile.ZipFile("annotation.zip") as labels, zipfile.ZipFile("audio_mono-mic.zip") as audio:
        names = sorted(Path(f).stem for f in labels.namelist() if f.endswith("_solo.jams") and
                       (scope == "all" or Path(f).stem[:2] in ("04","05")))
        assert len(names) == (180 if scope == "all" else 60)
        def one(clip):
            samples = public.pcm(audio.read(clip + "_mic.wav"))
            data = public.replay(samples, "chromatic", {name:exe})[name]
            public.csv_out(folder, clip + ".csv.gz", data)
            return list(ac.pitch_rows(json.loads(labels.read(clip + ".jams"))["annotations"], data, clip))
        with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
            frames=[row for group in pool.map(one, names) for row in group]
    result={"overall":ac.pitch_stats(frames),
            "validation":ac.pitch_stats([r for r in frames if r[0][:2] in ("04","05")]),
            "player":{k:ac.pitch_stats([r for r in frames if r[0][:2] == k])
                    for k in sorted({r[0][:2] for r in frames})},
            "strings":{k:ac.pitch_stats([r for r in frames if r[1]==k]) for k in range(1,7)}}
    save(folder/"pitch-guard.json",result)
    print(result["overall"],flush=True)


def calibration(exe,name,folder,jobs):
    # Only alter the build label and remove the unrelated September run.
    source=Path(cal.__file__).read_text()
    old='replay = {"v0.9.0":a.current.resolve(),"255e1a2":a.september.resolve()}'
    assert source.count(old)==1
    source=source.replace(old,'replay = {'+repr(name)+':a.current.resolve()}')
    sys.argv=[cal.__file__,str(exe),str(exe),str(folder),"--jobs",str(jobs)]
    exec(compile(source,cal.__file__,'exec'),{'__name__':'__main__'})
    saved=Path("frozen/reports/acoustic-2026-12-13/precision/calibration-manifest.csv")
    assert (folder/"calibration-manifest.csv").read_bytes()==saved.read_bytes()


if __name__=='__main__':
    mode, exe, name, location, jobs=sys.argv[1:]
    folder=Path(location)
    exe=Path(exe).resolve()
    folder.mkdir(parents=True,exist_ok=True)
    if mode=="cal":
        calibration(exe,name,folder,int(jobs))
    elif mode=="idmt":
        result=public.idmt(Path('../precision-public-2026-12-13/idmt-local-sparse.zip'), {name:exe}, folder, int(jobs))
        save(folder/"idmt.json",result)
    elif mode in ("all","validation"):
        pitch_guard(exe,name,folder,int(jobs),mode)
    else:
        raise ValueError(mode)
