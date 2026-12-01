#!/usr/bin/env python3
"""Generate the four original TomatoTimer alerts as mono PCM WAV (no dependencies)."""
import math
import struct
import wave
from pathlib import Path

RATE = 32_000
OUTPUT = Path(__file__).resolve().parents[1] / "TomatoTimer" / "Resources" / "Sounds"


def tone(frequency, t):
    return math.sin(math.tau * frequency * t)


def note(t, length, decay, wave_shape):
    if not 0 <= t < length:
        return 0.0
    envelope = min(1.0, t / 0.012, (length - t) / 0.04)
    return wave_shape(t) * envelope * math.exp(-decay * t)


def alarm(t):
    return sum(
        note(t - start, 0.15, 2.2, lambda u: tone(880, u) + 0.3 * tone(1760, u))
        for start in (0.0, 0.21, 0.42)
    ) * 0.61


def kitchen_ding(t):
    return note(t, 0.88, 5.8, lambda u: tone(1109, u) + 0.28 * tone(2218, u)) * 0.55


def soft_chime(t):
    return sum(
        note(t - start, 0.62, 4.5, lambda u: tone(freq, u) + 0.11 * tone(3 * freq, u))
        for start, freq in ((0.0, 523.25), (0.16, 659.25), (0.33, 783.99))
    ) * 0.32


def birdsong(t):
    return sum(
        note(t - start, 0.17, 4, lambda u: math.sin(math.tau * (base * u + 2400 * u * u)))
        for start, base in ((0.0, 1450), (0.22, 1950), (0.43, 1610))
    ) * 0.41


def write_wav(name, duration, synthesize):
    pcm = bytearray()
    for i in range(round(duration * RATE)):
        sample = max(-1.0, min(1.0, synthesize(i / RATE)))
        pcm.extend(struct.pack("<h", round(32767 * sample)))
    with wave.open(str(OUTPUT / f"{name}.wav"), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes(pcm)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for entry in (
        ("alarm", 1.1, alarm),
        ("kitchen-ding", 1.25, kitchen_ding),
        ("soft-chime", 1.2, soft_chime),
        ("birdsong", 1.05, birdsong),
    ):
        write_wav(*entry)
