"""Original music loop and sound effects. Run: python make_audio.py <out_dir>  (needs numpy, ffmpeg)."""
import subprocess
import sys
import wave

import numpy as np

SR = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(3)


def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def bell(midi, sec, vol):
    x = t(sec)
    f = hz(midi)
    s = np.sin(2 * np.pi * f * x) + 0.35 * np.sin(2 * np.pi * f * 2.76 * x) * np.exp(-x * 6)
    return vol * s * np.exp(-x * 2.6) * np.minimum(1, x / 0.004)


def pad(midi, sec, vol):
    x = t(sec)
    s = sum(np.sin(2 * np.pi * hz(midi) * d * x) + 0.2 * np.sin(4 * np.pi * hz(midi) * d * x) for d in (0.997, 1.0, 1.004))
    return vol * s / 3 * np.minimum(1, x / 2.0) * np.minimum(1, (sec - x) / 2.0)


def add(buf, sound, at):
    i = int(at * SR) % len(buf)
    idx = (np.arange(len(sound)) + i) % len(buf)  # wraps, so the loop is seamless
    buf[idx] += sound


def save(name, x):
    x = x / max(1e-9, np.abs(x).max()) * 0.8
    path = f"{OUT}/{name}.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", "5", f"{OUT}/{name}.ogg"], check=True)
    subprocess.run(["rm", path], check=True)


# 96 second loop: D dorian, slow chords, sparse bells.
BAR = 6.0
chords = [[50, 57, 65], [46, 53, 62], [53, 57, 64], [48, 55, 64]] * 4
music = np.zeros(int(len(chords) * BAR * SR))
for bar, chord in enumerate(chords):
    for n in chord:
        add(music, pad(n, BAR + 2.0, 0.13), bar * BAR)
    add(music, pad(chord[0] - 12, BAR + 2.0, 0.16), bar * BAR)
    for step in range(8):
        if rng.random() < (0.3 if bar < 8 else 0.55):
            note = int(rng.choice(chord)) + 12 + (12 if rng.random() < 0.25 else 0)
            add(music, bell(note, 3.0, 0.14), bar * BAR + step * BAR / 8)
for delay, gain in ((0.37, 0.28), (0.74, 0.14)):
    music += gain * np.roll(music, int(delay * SR))
save("winter_walk", music)

x = t(0.5)
crackle = np.diff(rng.standard_normal(len(x) + 1)) * np.exp(-x * 28) * 0.25
save("freeze", crackle + bell(86, 0.5, 0.5))

x = t(1.4)
noise = np.convolve(rng.standard_normal(len(x)), np.ones(40) / 40, mode="same")
whoosh = noise * np.sin(np.pi * np.minimum(1, x / 1.4)) ** 2 * 3
for k, n in enumerate((74, 81, 86, 93)):
    y = bell(n, 1.0, 0.25)
    i = int(k * 0.07 * SR)
    whoosh[i:i + len(y)] += y[: len(whoosh) - i]
save("cold_snap", whoosh)
