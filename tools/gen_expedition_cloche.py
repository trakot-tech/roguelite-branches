#!/usr/bin/env python3
"""Synthèse originale du tintement : aucun échantillon ni dépendance externe."""
import argparse
import io
import math
from pathlib import Path
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "audio/expedition_cloche.wav"
RATE = 24_000
FRAMES = RATE * 27 // 10
# Fréquence, poids initial et amortissement des résonances.
MODES = ((193, 1.0, 1.95), (294, 0.78, 2.10), (430, 0.56, 3.80),
         (617, 0.39, 4.65), (814, 0.19, 5.50))


def render():
    samples = []
    for frame in range(FRAMES):
        t = frame / RATE
        attack = 1.0 - math.exp(-t / 0.006)
        stop = min(1.0, (FRAMES - 1 - frame) / (RATE * 0.16))
        sound = sum(weight * math.sin(math.tau * hz * t) * math.exp(-decay * t)
                    for hz, weight, decay in MODES)
        samples.append(attack * stop * sound)
    scale = 20_472 / max(map(abs, samples))
    raw = struct.pack(f"<{FRAMES}h", *(round(sample * scale) for sample in samples))
    blob = io.BytesIO()
    with wave.open(blob, "wb") as wav:
        wav.setparams((1, 2, RATE, FRAMES, "NONE", "not compressed"))
        wav.writeframes(raw)
    return blob.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--out", type=Path, default=OUT)
    options = parser.parse_args()
    output = render()
    if options.check:
        if not options.out.is_file() or options.out.read_bytes() != output:
            parser.exit(1, "Tintement à régénérer.\n")
    else:
        options.out.write_bytes(output)


if __name__ == "__main__":
    main()
