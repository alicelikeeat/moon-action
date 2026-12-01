# Audio generators

- `lines.py` — every fighter's voice and script (written for Moon Action).
- `batch.py` — renders the lines with the Kokoro-82M TTS model (Apache-2.0) via `kokoro-onnx` (MIT):
  `pip install kokoro-onnx soundfile`, download `kokoro-v1.0.int8.onnx` + `voices-v1.0.bin` from the kokoro-onnx
  GitHub release `model-files-v1.0`, then `python batch.py <dir-with-model-and-lines.py> <raw-out>`.
  Post-process to `MoonAction/Sounds/vo_<id>_<line>.wav` with ffmpeg: trim silence, compress shouts, loudnorm −15 LUFS,
  44.1 kHz mono.
- `elsfx.py` — synthesizes the element hit layers `sfx_el<Name>_<n>.wav` (numpy): `python elsfx.py MoonAction/Sounds`.
