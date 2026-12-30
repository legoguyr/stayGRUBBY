# Chatterbox (Resemble AI, MIT) takes of the R01 script, phrase by phrase with real pauses, placed at the same times as the Kokoro takes.
import json, sys, numpy as np, torch, torchaudio as ta
import perth
class _NoMark:
    def apply_watermark(self, w, sample_rate=None): return w
perth.PerthImplicitWatermarker = _NoMark
from chatterbox.tts import ChatterboxTTS
m = ChatterboxTTS.from_pretrained(device="cpu")
script = json.load(open(sys.argv[1])); exag = float(sys.argv[2]); out = sys.argv[3]
ref = sys.argv[4] if len(sys.argv) > 4 else None  # optional voice reference clip (voice-takes/refs/)
SR = m.sr; parts = []; t = 0.0
torch.manual_seed(11)
for seg in script:
    if seg["at"] > t: parts.append(np.zeros(int((seg["at"] - t) * SR))); t = seg["at"]
    for text, _speed, pause in seg["phrases"]:
        w = m.generate(text, exaggeration=exag, cfg_weight=0.4, **({'audio_prompt_path': ref} if ref else {})).squeeze(0).numpy()
        nz = np.where(np.abs(w) > .01)[0]; w = w[max(0, nz[0] - 400):nz[-1] + 2400] if len(nz) else w
        parts.append(w); t += len(w) / SR; parts.append(np.zeros(int(pause * SR))); t += pause
ta.save(out, torch.tensor(np.concatenate(parts)).unsqueeze(0).float(), SR); print("ends", round(t, 2))
