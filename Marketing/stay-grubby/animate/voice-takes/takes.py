# Builds expressive takes of one script: each phrase is generated on its own with its own speed, then joined with real pauses.
import json, sys, numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
k = Kokoro("kokoro.onnx", "voices.bin")
script = json.load(open(sys.argv[1])); voice = sys.argv[2]; out = sys.argv[3]
SR = 24000; parts = []; marks = []; t = 0.0
for seg in script:  # each seg: {"at": start time (s) or null, "phrases": [[text, speed, pause_after], ...]}
    if seg.get("at") is not None and seg["at"] > t:
        parts.append(np.zeros(int((seg["at"] - t) * SR))); t = seg["at"]
    marks.append(round(t, 2))
    for text, speed, pause in seg["phrases"]:
        s, sr = k.create(text, voice=voice, speed=speed, lang="en-us")
        nz = np.where(np.abs(s) > .01)[0]; s = s[max(0, nz[0] - 200):nz[-1] + 1200] if len(nz) else s
        parts.append(s); t += len(s) / SR
        parts.append(np.zeros(int(pause * SR))); t += pause
sf.write(out, np.concatenate(parts), SR); print(voice, "segments start", marks, "ends", round(t, 2))
