"""Original music loop and sound effects. Run: python make_audio.py <out_dir>  (needs numpy, ffmpeg)."""
import os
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
    return np.arange(int(round(sec * SR))) / SR


def env(x, sec, attack, release):
    """Smooth fade in and out, so no note starts or ends with a click."""
    a = np.clip(x / attack, 0, 1)
    r = np.clip((sec - x) / release, 0, 1)
    return np.sin(a * np.pi / 2) ** 2 * np.sin(r * np.pi / 2) ** 2


# ---- instruments (all additive, so nothing aliases) ----

def pad(midi, sec, detune):
    """Warm string-like pad: soft harmonics, slow swell. `detune` differs per ear."""
    x = t(sec)
    f = hz(midi)
    s = 0
    for d in (1 - detune, 1.0, 1 + detune * 1.3):
        phase = rng.uniform(0, 2 * np.pi)
        for k in range(1, 7):
            if f * k < 2600:
                s = s + np.sin(2 * np.pi * f * d * k * x + phase * k) / k ** 1.9
    return s / 3 * env(x, sec, 1.1, 1.4)


def kalimba(midi, sec=2.6):
    x = t(sec)
    f = hz(midi)
    s = (np.sin(2 * np.pi * f * x) * np.exp(-x * 2.1)
         + 0.28 * np.sin(2 * np.pi * f * 2 * x) * np.exp(-x * 4.5)
         + 0.10 * np.sin(2 * np.pi * f * 3 * x) * np.exp(-x * 7)
         + 0.06 * np.sin(2 * np.pi * f * 5.4 * x) * np.exp(-x * 18))
    return s * env(x, sec, 0.008, 0.4)


def flute(midi, sec):
    x = t(sec)
    f = hz(midi)
    vib = 0.0035 * np.clip((x - 0.3) / 0.5, 0, 1) * np.sin(2 * np.pi * 4.8 * x)
    phase = 2 * np.pi * f * (x + np.cumsum(vib) / SR)
    s = np.sin(phase) + 0.16 * np.sin(2 * phase) + 0.05 * np.sin(3 * phase)
    breath = np.convolve(rng.standard_normal(len(x)), np.ones(12) / 12, mode="same")
    return (s + 0.035 * breath) * env(x, sec, 0.09, min(0.35, sec / 2))


def bell(midi, sec=3.0):
    """Celesta-like bell."""
    x = t(sec)
    f = hz(midi)
    s = (np.sin(2 * np.pi * f * x) * np.exp(-x * 2.4)
         + 0.22 * np.sin(2 * np.pi * f * 2.76 * x) * np.exp(-x * 6)
         + 0.07 * np.sin(2 * np.pi * f * 4.07 * x) * np.exp(-x * 9))
    return s * env(x, sec, 0.006, 0.5)


def bass(midi, sec):
    x = t(sec)
    f = hz(midi)
    s = np.sin(2 * np.pi * f * x) + 0.22 * np.sin(4 * np.pi * f * x) * np.exp(-x * 2)
    return s * np.exp(-x * 0.35) * env(x, sec, 0.06, 0.5)


# ---- mixing ----

def add(buf, sound, at, vol, pan=0.0):
    """Mix a mono sound into a stereo buffer. Wraps around, so a loop stays seamless."""
    n = buf.shape[1]
    idx = (np.arange(len(sound)) + int(round(at * SR))) % n
    a = (pan + 1) * np.pi / 4
    buf[0, idx] += sound * vol * np.cos(a)
    buf[1, idx] += sound * vol * np.sin(a)


def shape(x, low, high):
    """Zero-phase high-pass at `low` and low-pass at `high`. Circular, like the loop itself."""
    n = x.shape[-1]
    f = np.fft.rfftfreq(n, 1 / SR)
    gain = (f / low) ** 2 / (1 + (f / low) ** 2) / np.sqrt(1 + (f / high) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * gain, n)


def impulse(sec, decay):
    """Synthetic hall: two unrelated noise tails (one per ear), darker than the dry sound."""
    x = t(sec)
    ir = rng.standard_normal((2, len(x))) * np.exp(-x * decay) * np.clip(x / 0.02, 0, 1)
    ir = shape(ir, 250, 3800) * env(x, sec, 0.001, 0.3)
    ir[:, :int(0.018 * SR)] = 0  # pre-delay
    return ir / np.sqrt((ir ** 2).sum(axis=1, keepdims=True))


def reverb(dry, send, ir, wet):
    """Circular convolution: in a loop the tail of the last bar lands on the first one."""
    n = dry.shape[1]
    tail = np.fft.irfft(np.fft.rfft(send, n) * np.fft.rfft(ir, n), n)
    return dry + wet * tail


def save(name, x, peak_db):
    x = x * (10 ** (peak_db / 20) / np.abs(x).max())
    channels = 1 if x.ndim == 1 else x.shape[0]
    pcm = np.round(x.T * 32767).astype(np.int16)
    path = f"{OUT}/{name}.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", "5",
                    "-fflags", "+bitexact", f"{OUT}/{name}.ogg"], check=True)
    os.remove(path)


# ---- music: D major meadow, 32 bars of 4/4 at 76 bpm (about 101 s) ----

BEAT = round(SR * 60 / 76) / SR
BAR = 4 * BEAT
CHORDS = {
    "D": (38, [57, 62, 64, 66]), "Bm": (35, [54, 59, 62, 66]), "G": (43, [55, 59, 62, 66]),
    "A": (45, [57, 61, 64, 69]), "Asus": (45, [57, 62, 64, 69]), "Fsm": (42, [54, 57, 61, 64]),
    "Em": (40, [55, 59, 62, 64]), "Gm": (43, [55, 58, 62, 64]),
}
PROGRESSION = [
    "D", "Bm", "G", "Asus", "D", "Fsm", "G", "A",
    "D", "Bm", "G", "A", "Fsm", "Bm", "Em", "A",
    "Bm", "G", "D", "A", "Em", "G", "Gm", "Asus",
    "D", "Bm", "G", "Asus", "D", "Fsm", "Gm", "A",
]
# The motif, "snow lifting off the grass": up to a high A, a small turn, then settle.
# Each bar is a list of (beat, midi, length in beats).
MOTIF = [
    [(0, 66, .5), (.5, 69, .5), (1, 76, 1.5), (2.5, 74, 1.5)],
    [(0, 71, 1), (1, 74, .5), (1.5, 73, .5), (2, 66, 2)],
    [(0, 67, .5), (.5, 71, .5), (1, 78, 1.5), (2.5, 76, 1.5)],
    [(0, 74, 1), (1, 76, 3)],
    [(0, 66, .5), (.5, 69, .5), (1, 76, 1.5), (2.5, 74, 1.5)],
    [(0, 73, 1), (1, 76, .5), (1.5, 81, .5), (2, 78, 2)],
    [(0, 74, 1.5), (1.5, 71, .5), (2, 69, 1), (3, 71, 1)],
    [(0, 69, 3.5)],
]
BRIDGE = [
    [(0, 74, 2), (2, 78, 2)], [(0, 79, 3), (3, 78, 1)], [(0, 76, 1), (1, 78, 3)], [(0, 73, 4)],
    [(0, 71, 2), (2, 76, 2)], [(0, 74, 2), (2, 79, 2)], [(0, 77, 3), (3, 74, 1)], [(0, 76, 4)],
]


def music():
    n = int(round(32 * BAR * SR))
    dry, send = np.zeros((2, n)), np.zeros((2, n))

    def play(sound, at, vol, pan, wet):
        add(dry, sound, at, vol, pan)
        add(send, sound, at, vol * wet, pan)

    for bar, name in enumerate(PROGRESSION):
        at = bar * BAR
        root, notes = CHORDS[name]
        section = bar // 8
        for i, note in enumerate(notes):
            for ear, detune in ((-1, .0022), (1, .0031)):
                play(pad(note, BAR + 1.3, detune), at - .2, .052, ear * (.35 + .12 * i), .7)
        play(bass(root, BAR + .3), at, .17, 0, .15)
        if section in (1, 2):  # gentle footsteps of arpeggio under the tune
            order = [0, 1, 2, 3, 2, 1, 3, 1]
            for step, k in enumerate(order):
                if section == 2 and step % 2:
                    continue
                play(kalimba(notes[k], 1.6), at + step * BEAT / 2 + rng.uniform(0, .012),
                     .045 if step % 4 else .062, -.4 + .1 * k, .5)
        melody = (BRIDGE if section == 2 else MOTIF)[bar % 8]
        for beat, note, length in melody:
            when = at + beat * BEAT + rng.uniform(0, .014)
            touch = rng.uniform(.9, 1.05)
            if section == 0:
                play(kalimba(note), when, .20 * touch, .12, .7)
            elif section == 1:
                play(flute(note, length * BEAT + .12), when, .14 * touch, -.1, .8)
                if beat == 0:
                    play(bell(note + 12), when, .030, .5, 1.0)
            elif section == 2:
                play(flute(note, length * BEAT + .15), when, .13 * touch, .05, .9)
            else:
                play(kalimba(note), when, .17 * touch, -.15, .7)
                play(bell(note + 12), when, .050 * touch, .35, 1.0)
        if bar % 4 == 3:  # snowflake glints at the end of a phrase
            for k, note in enumerate(notes[1:]):
                play(bell(note + 24, 2.5), at + (2.5 + .33 * k) * BEAT, .018, -.6 + .6 * k, 1.2)

    # A very quiet breeze; its swells fit the loop a whole number of times.
    x = np.arange(n) / n
    wind = shape(rng.standard_normal((2, n)), 250, 900)
    wind /= np.sqrt((wind ** 2).mean())
    wind *= .0045 * (1 + .6 * np.sin(2 * np.pi * (7 * x + np.array([[0], [.23]]))))

    mix = reverb(dry, send, impulse(3.2, 2.1), .55) + wind
    return shape(mix, 45, 7500)


save("winter_walk", music(), -2.5)


# ---- effects (mono) ----

def effect(seconds, parts, room=0.0, decay=6.0):
    """parts: (sound, start, volume). Adds a small reverb and fades the tail to silence."""
    buf = np.zeros(int(round(seconds * SR)))
    for sound, at, vol in parts:
        i = int(round(at * SR))
        end = min(len(buf), i + len(sound))
        buf[i:end] += sound[:end - i] * vol
    if room:
        ir = impulse(min(1.6, seconds), decay)[0]
        size = len(buf) + len(ir)  # padded, so this convolution does not wrap
        buf = buf + room * np.fft.irfft(np.fft.rfft(buf, size) * np.fft.rfft(ir, size), size)[:len(buf)]
    x = t(len(buf) / SR)
    return buf * env(x, len(buf) / SR, .002, min(.25, seconds / 3))


# freeze doubles as the collect ping and is pitched up in game, so it stays short and nearly dry.
x = t(0.5)
crackle = shape(np.diff(rng.standard_normal(len(x) + 1)) * np.exp(-x * 30), 1500, 9000)
save("freeze", effect(0.5, [(crackle, 0, .16), (bell(86, .5), 0, .55), (kalimba(74, .5), 0, .25)], room=.12, decay=9), -2.5)

x = t(1.4)
noise = shape(rng.standard_normal(len(x)), 300, 3000)
whoosh = noise / np.abs(noise).max() * np.sin(np.pi * x / 1.4) ** 2
save("cold_snap", effect(2.0, [(whoosh, 0, .8)] + [(bell(m, 1.5), k * .07, .22) for k, m in enumerate((74, 81, 86, 93))],
                         room=.35, decay=4), -2.5)

# buy: soft rising chime, D major.
save("buy", effect(1.2, [(kalimba(m, 1.0), k * .085, .5) for k, m in enumerate((74, 78, 81, 86))]
                   + [(bell(93, .9), .26, .12)], room=.22, decay=5), -3.0)

# complete: the meadow motif quickened, landing on a bright D chord.
tune = [(66, 0), (69, .16), (76, .32), (74, .64), (78, .82), (81, 1.02)]
save("complete", effect(3.8, [(kalimba(m + 12, 1.6), at, .30) for m, at in tune]
                        + [(bell(m + 12, 1.8), at, .12) for m, at in tune]
                        + [(flute(m, 1.9), 1.02, .16) for m in (66, 69, 74)]
                        + [(pad(m, 2.6, .003), .9, .22) for m in (50, 57, 62, 66)]
                        + [(bass(38, 2.4), 1.02, .22)]
                        + [(bell(m, 2.0), 1.3 + .11 * k, .09) for k, m in enumerate((86, 90, 93, 98))],
                        room=.3, decay=2.6), -2.5)
