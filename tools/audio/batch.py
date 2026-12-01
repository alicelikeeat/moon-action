import sys, soundfile as sf
sys.path.insert(0, sys.argv[1])
from lines import F
from kokoro_onnx import Kokoro
k = Kokoro(sys.argv[1] + "/kokoro.onnx", sys.argv[1] + "/voices.bin")
out = sys.argv[2]
for fid, (voice, lines) in F.items():
    for key, text in lines.items():
        shout = text.endswith("!") and key not in ("intro", "win", "tag")
        speed = 1.12 if shout else (0.95 if key in ("ko",) else 1.02)
        s, sr = k.create(text, voice=voice, speed=speed, lang="en-us" if voice[0] == "a" else "en-gb")
        sf.write(f"{out}/{fid}_{key}.wav", s, sr)
print("done")
