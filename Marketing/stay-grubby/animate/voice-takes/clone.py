# Chatterbox (MIT) in a new voice: the timbre comes from a Kokoro (Apache-2.0) reference clip, the delivery from Chatterbox.
import sys, numpy as np, torch, torchaudio as ta, perth
class _NoMark:
    def apply_watermark(self, w, sample_rate=None): return w
perth.PerthImplicitWatermarker = _NoMark
from chatterbox.tts import ChatterboxTTS
m = ChatterboxTTS.from_pretrained(device="cpu")
lines = ["What's your best dish?", "Let's find out.", "Snap a photo, give it a name, then just pick which one tastes better.", "And your top three? Those are your Signature Dishes."]
for ref in sys.argv[1:]:
    torch.manual_seed(11); parts = []
    for t in lines:
        w = m.generate(t, audio_prompt_path=f"ref_{ref}.wav", exaggeration=0.6, cfg_weight=0.4).squeeze(0).numpy()
        nz = np.where(np.abs(w) > .01)[0]; w = w[max(0, nz[0]-400):nz[-1]+2400]; parts += [w, np.zeros(int(.35*m.sr))]
    ta.save(f"sample_{ref}.wav", torch.tensor(np.concatenate(parts)).unsqueeze(0).float(), m.sr); print("done", ref)
