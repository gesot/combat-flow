"""Synthesises the demo's sound effects.

Usage: python tools/make_demo_sounds.py csharp/demo/assets
Needs NumPy. Only needed to change the sounds.
"""
import math
import sys
import wave
from pathlib import Path

import numpy as np

OUT = Path(sys.argv[1])
RATE = 44100


def sound(name, seconds, make, volume=0.8):
    t = np.arange(int(RATE * seconds)) / RATE
    data = make(t)
    data = data / np.max(np.abs(data)) * volume
    fade = np.minimum(1, np.minimum(np.arange(len(t)) / 60, np.arange(len(t))[::-1] / 400))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((data * fade * 32767).astype("<i2").tobytes())


def sounds():
    rng = np.random.default_rng(7)

    def noise(t, width):
        return np.convolve(rng.standard_normal(len(t)), np.ones(width) / width, "same") * math.sqrt(width)

    def sweep(t, start, end, speed):
        return np.sin(2 * np.pi * np.cumsum(end + (start - end) * np.exp(-t * speed)) / RATE)

    sound("swing", 0.16, lambda t: noise(t, 9) * np.sin(np.pi * np.clip(t / 0.16, 0, 1)) ** 2, 0.35)
    sound("hit", 0.18, lambda t: sweep(t, 340, 90, 40) * np.exp(-t * 26) + 0.6 * noise(t, 4) * np.exp(-t * 60))
    sound("heavy", 0.42, lambda t: 1.3 * sweep(t, 240, 42, 22) * np.exp(-t * 9) + 0.7 * noise(t, 8) * np.exp(-t * 28), 0.95)
    sound("hurt", 0.25, lambda t: np.sign(sweep(t, 420, 130, 12)) * np.exp(-t * 14) + 0.4 * noise(t, 6) * np.exp(-t * 30), 0.45)
    sound("jump", 0.16, lambda t: np.sin(2 * np.pi * np.cumsum(240 + 1700 * t) / RATE) * np.exp(-t * 16), 0.3)
    sound("break", 0.35, lambda t: noise(t, 5) * np.exp(-t * 14) * (1 + (np.sin(2 * np.pi * 34 * t) > 0.3)), 0.6)


sounds()
