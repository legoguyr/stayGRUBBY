"""Build one animated Reel: silent video (render.js) plus a sound version (sound.py + voice).
Usage: python3 make.py R02   (needs NODE_PATH for playwright; the sound step runs in the venv given by $SOUND_PY)
Voice clips: voice/NN.wav (Guy's recording, cut per numbered line) wins over the placeholder /tmp/kk/lineNN.wav.
"""
import json, os, subprocess, sys, tempfile
from pathlib import Path
HERE = Path(__file__).resolve().parent; REELS = HERE.parent / "reels"
rid = sys.argv[1]; p = json.loads((HERE / "plans.json").read_text())[rid]
def clip(n):
    n = str(n)
    if n.endswith('.wav'): return str(HERE / n)
    key = f"{int(n):02d}" if n.isdigit() else n
    mine = HERE / "voice" / f"{key}.wav"
    return str(mine) if mine.is_file() else f"/tmp/kk/line{key}.wav" if n.isdigit() else f"/tmp/kk/vo_{n[-1]}.wav"
silent = REELS / f"{rid}.mp4"
subprocess.run(["node", str(HERE / "render.js"), str(HERE / p["page"]), str(silent), "30"] + ([p["query"]] if p.get("query") else []), check=True)
with tempfile.TemporaryDirectory() as d:
    plan = dict(p, voice=[[t, clip(n)] for t, n in p.get("voice", [])]); (Path(d) / "plan.json").write_text(json.dumps(plan))
    wav = Path(d) / "mix.wav"
    subprocess.run([os.environ.get("SOUND_PY", "python3"), str(HERE / "sound.py"), str(Path(d) / "plan.json"), str(wav)], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(silent), "-i", str(wav), "-c:v", "copy", "-af", "loudnorm=I=-14:TP=-1.5:LRA=11",
                    "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-shortest", "-movflags", "+faststart", str(REELS / f"{rid}-sound.mp4")], check=True)
print("built", silent.name, f"{rid}-sound.mp4")
