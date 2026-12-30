import soundfile as sf, sys
from kokoro_onnx import Kokoro
k = Kokoro("/tmp/kk/kokoro.onnx", "/tmp/kk/voices.bin")
txt = "I made dinner for my friends last night, and honestly it was the best thing I've cooked all year. We laughed, we ate way too much, and everyone wanted the recipe."
for v in sys.argv[1:]:
    a, sr = k.create(txt, voice=v, speed=1.0, lang="en-us" if not v.startswith("b") else "en-gb"); sf.write(f"ref_{v}.wav", a, sr); print(v, len(a)/sr)
