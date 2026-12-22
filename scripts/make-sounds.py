"""Makes the game's own sound file: footsteps for every kind of ground, thunder,
the rocket launch and everything the buttons and windows say. Nothing is recorded or downloaded, so nobody else holds rights to it.

    pip install numpy
    python scripts/make-sounds.py        (also needs ffmpeg)

Writes meshes/sounds/World.ogg, one file with every sound in a row, because
Roblox limits how many sounds an account may upload per month. Where each sound
starts and stops goes in src/shared/SoundRegions.luau. Add new sounds at the end,
so the regions of the older ones still fit a file that was uploaded before.

A footstep is a heel and then a toe. Each is built from what really makes the
noise: a dull thump from the weight, grains that crunch or swish, and, for wood
and metal, the notes the board or plate rings with.
"""

import subprocess
import tempfile
import wave
import zlib
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "meshes" / "sounds" / "World.ogg"
REGIONS = REPO / "src" / "shared" / "SoundRegions.luau"
RATE = 44100
STEPS = 6  # versions of each footstep, so walking never sounds like a loop
STEP_TIME = 0.55
GAP = 0.12


def seconds(length):
    return np.arange(int(length * RATE)) / RATE


def band(noise, low, high, soft=0.35):
    """Keeps the frequencies between low and high, with soft edges."""
    spectrum = np.fft.rfft(noise)
    f = np.fft.rfftfreq(len(noise), 1 / RATE) + 1e-6
    octaves_low, octaves_high = np.log2(f / low), np.log2(high / f)
    gain = 1 / (1 + np.exp(-octaves_low / soft * 4)) / (1 + np.exp(-octaves_high / soft * 4))
    return np.fft.irfft(spectrum * gain, len(noise))


def bump(t, start, rise, fall):
    """Swells over `rise` seconds, then dies away over about `fall` seconds."""
    x = t - start
    up = np.clip(x / rise, 0, 1)
    return np.where(x < 0, 0, up * up * (3 - 2 * up) * np.exp(-np.clip(x - rise, 0, None) / fall))


def thump(t, start, pitch, fall):
    """The weight landing: a low note that drops as it fades."""
    x = np.clip(t - start, 0, None)
    drop = pitch * (1 + 0.8 * np.exp(-x / 0.012))
    return np.sin(2 * np.pi * np.cumsum(drop) / RATE) * bump(t, start, 0.003, fall)


def grains(rng, t, start, length, count, low, high, size):
    """Lots of tiny crunches, thickest just after the foot lands."""
    out = np.zeros(len(t))
    for _ in range(count):
        at = start + length * rng.beta(1.4, 2.6)
        i = int(at * RATE)
        n = int(RATE * size * rng.uniform(0.4, 1.6))
        if i + n >= len(t):
            continue
        shape = np.exp(-np.arange(n) / (n / 5))
        out[i : i + n] += rng.normal(0, 1, n) * shape * rng.uniform(0.2, 1) ** 2
    return band(out, low, high)


def swish(rng, t, start, rise, fall, low, high):
    flutter = 0.55 + 0.45 * np.abs(band(rng.normal(0, 1, len(t)), 12, 70)) * 14
    return band(rng.normal(0, 1, len(t)), low, high) * bump(t, start, rise, fall) * np.clip(flutter, 0, 2)


def ring(rng, t, start, notes):
    """The notes a board or plate makes when it is struck: (pitch, loudness, fade)."""
    x = np.clip(t - start, 0, None)
    out = np.zeros(len(t))
    for pitch, loud, fall in notes:
        pitch *= rng.uniform(0.96, 1.04)
        out += loud * rng.uniform(0.6, 1) * np.sin(2 * np.pi * pitch * x + rng.uniform(0, 6)) * bump(t, start, 0.001, fall)
    return out


def even(sound):
    """Scales to a loudness of 1, so sounds can be mixed by simple numbers."""
    return sound / (np.sqrt(np.mean(sound**2)) * np.sqrt(len(sound) / RATE / 0.1) + 1e-9)


def footstep(kind, rng):
    t = seconds(STEP_TIME)
    out = np.zeros(len(t))
    # Close behind the heel and much softer, or a run sounds like twice as many steps.
    toe_at = rng.uniform(0.032, 0.05)
    for start, weight in ((0.004, 1.0), (toe_at, rng.uniform(0.22, 0.34))):
        n = lambda low, high: int(rng.uniform(low, high) * (0.5 + weight / 2))  # noqa: E731
        if kind == "Grass":
            part = 0.55 * even(thump(t, start, 85, 0.028))
            part += 0.8 * even(swish(rng, t, start, 0.022, 0.05, 1800, 7500))
            part += 0.35 * even(grains(rng, t, start, 0.13, n(30, 45), 1500, 6000, 0.004))
        elif kind == "Dirt":
            part = 0.95 * even(thump(t, start, 95, 0.03))
            part += 0.5 * even(grains(rng, t, start, 0.09, n(35, 55), 700, 4200, 0.004))
            part += 0.25 * even(swish(rng, t, start, 0.008, 0.03, 500, 2600))
        elif kind == "Sand":
            part = 0.4 * even(thump(t, start, 75, 0.03))
            part += 0.7 * even(swish(rng, t, start, 0.03, 0.06, 1400, 6500))
            part += 0.6 * even(grains(rng, t, start, 0.17, n(160, 220), 1800, 8000, 0.002))
        elif kind == "Stone":
            part = 0.6 * even(thump(t, start, 150, 0.014))
            part += 0.75 * even(band(rng.normal(0, 1, len(t)), 900, 4200) * bump(t, start, 0.001, 0.009))
            part += 0.2 * even(grains(rng, t, start + 0.01, 0.07, n(14, 24), 2000, 7000, 0.003))
        elif kind == "Wood":
            notes = [(118, 1, 0.05), (196, 0.8, 0.045), (287, 0.6, 0.035), (463, 0.35, 0.022), (741, 0.18, 0.012)]
            part = 1.0 * even(ring(rng, t, start, notes))
            part += 0.35 * even(band(rng.normal(0, 1, len(t)), 500, 2600) * bump(t, start, 0.001, 0.008))
        elif kind == "Metal":
            notes = [(172, 1, 0.05), (311, 0.6, 0.075), (524, 0.42, 0.09), (873, 0.3, 0.08), (1385, 0.18, 0.06)]
            notes += [(2130, 0.1, 0.045), (3270, 0.06, 0.03)]
            part = 0.85 * even(ring(rng, t, start, notes))
            part += 0.4 * even(band(rng.normal(0, 1, len(t)), 1200, 5200) * bump(t, start, 0.001, 0.006))
            part += 0.4 * even(thump(t, start, 105, 0.02))
        elif kind == "Snow":
            part = 0.35 * even(thump(t, start, 80, 0.03))
            part += 0.9 * even(grains(rng, t, start, 0.2, n(240, 320), 600, 3600, 0.003))
            part += 0.3 * even(swish(rng, t, start, 0.05, 0.05, 700, 3000))
        else:  # Water
            part = 0.35 * even(thump(t, start, 90, 0.03))
            part += 0.75 * even(swish(rng, t, start, 0.014, 0.075, 500, 5200))
            drops = np.zeros(len(t))
            for _ in range(n(12, 20)):
                at, pitch = start + 0.02 + 0.25 * rng.beta(1.3, 2.5), rng.uniform(420, 1700)
                x = np.clip(t - at, 0, None)
                # A bubble's note rises as it shrinks.
                rising = pitch * x * (1 + 7 * x)
                drops += np.sin(2 * np.pi * rising) * bump(t, at, 0.002, rng.uniform(0.006, 0.02)) * rng.uniform(0.2, 1)
            part += 0.45 * even(drops)
        out += part * weight
    return out


def thunder(rng, length, close):
    """A crack, then rolls that arrive from farther and farther along the bolt."""
    t = seconds(length)
    out = np.zeros(len(t))
    for i in range(9 if close else 7):
        at = 0.02 if i == 0 else rng.uniform(0.15, length * 0.5)
        loud = 1 if i == 0 else rng.uniform(0.3, 0.8) * (1 - at / length)
        top = rng.uniform(150, 420) * (1.6 if close and at < 0.8 else 0.7)
        roll = band(rng.normal(0, 1, len(t)), 28, top)
        out += loud * even(roll * bump(t, at, 0.03 if close else 0.35, rng.uniform(0.35, 1.1)))
    if close:
        for _ in range(5):
            crack = band(rng.normal(0, 1, len(t)), 500, 5000) * bump(t, rng.uniform(0, 0.16), 0.002, 0.045)
            out += 0.22 * even(crack)
    return out * np.clip((length - t) / 1.2, 0, 1)


def beep(length, pitch):
    """One count of the countdown."""
    t = seconds(length)
    tone = np.sin(2 * np.pi * pitch * t) + 0.25 * np.sin(4 * np.pi * pitch * t)
    return tone * np.clip(t / 0.006, 0, 1) * np.clip((length - t) / 0.08, 0, 1)


def steam(rng, length):
    """Cold gas venting from the rocket's side."""
    t = seconds(length)
    noise = rng.normal(0, 1, len(t))
    out = band(noise, 1400, 9000) + 0.5 * band(noise, 300, 1200)
    return out * np.clip(t / 0.25, 0, 1) * np.clip((length - t) / 1.6, 0, 1) ** 2


def launch(rng, length):
    """The engines: a thump as they light, then a deep roar that crackles, and
    fades as the rocket climbs away."""
    t = seconds(length)
    slow = 1 + 0.25 * even(band(rng.normal(0, 1, len(t)), 0.6, 5))
    roar = 1.0 * even(band(rng.normal(0, 1, len(t)), 26, 130))
    roar += 0.8 * even(band(rng.normal(0, 1, len(t)), 110, 700))
    roar += 0.22 * even(band(rng.normal(0, 1, len(t)), 700, 4200))
    # Crackle: thousands of tiny pops, some loud and most soft.
    pops = np.zeros(len(t))
    at = rng.integers(0, len(t), int(length * 260))
    pops[at] = rng.normal(0, 1, len(at)) * rng.pareto(2.6, len(at)).clip(0, 9)
    roar = (roar * slow + 0.42 * even(band(pops, 200, 5200))) / 3
    build = 0.35 + 0.65 * np.clip(t / 2.2, 0, 1) ** 1.5
    away = np.exp(-np.clip(t - length * 0.55, 0, None) / (length * 0.2))
    out = even(roar * build * away * np.clip(t / 0.05, 0, 1) * np.clip((length - t) / 2, 0, 1))
    boom = even(band(rng.normal(0, 1, len(t)), 24, 260) * bump(t, 0.0, 0.03, 0.4))
    return out + 0.22 * boom


def clunk(rng, length):
    """Heavy steel letting go: clamps, the bridge and the split in space."""
    t = seconds(length)
    notes = [(74, 1, 0.16), (131, 0.7, 0.2), (233, 0.45, 0.24), (377, 0.28, 0.2), (612, 0.14, 0.12)]
    out = even(ring(rng, t, 0.01, notes))
    out += 0.5 * even(thump(t, 0.01, 62, 0.09))
    out += 0.35 * even(band(rng.normal(0, 1, len(t)), 700, 3800) * bump(t, 0.01, 0.001, 0.02))
    out += 0.35 * even(ring(rng, t, 0.26, notes))
    return out


def space(rng, length):
    """Slow, soft notes for the quiet after the engines stop."""
    t = seconds(length)
    out = np.zeros(len(t))
    chord = [(55, 0.9, 0), (110, 0.7, 0), (164.8, 0.55, 0.5), (220, 0.4, 1.2), (277.2, 0.32, 2.2), (329.6, 0.24, 3.4)]
    for pitch, loud, start in chord:
        swell = np.clip((t - start) / 2.5, 0, 1) ** 2
        for drift in (-0.35, 0, 0.35):
            out += loud * swell * np.sin(2 * np.pi * (pitch + drift) * t + rng.uniform(0, 6))
    out += 0.5 * even(band(rng.normal(0, 1, len(t)), 200, 900))
    return out * np.clip((length - t) / 2.5, 0, 1)


def buy(length):
    """Two bright coin notes, the second higher, with a soft pop in front."""
    t = seconds(length)
    out = 0.5 * thump(t, 0.004, 330, 0.018)
    for start, pitch, fall in ((0.02, 1046.5, 0.07), (0.105, 1568.0, 0.17)):
        x = np.clip(t - start, 0, None)
        # The higher notes of a small bell fade sooner than the main one.
        for times, loud in ((1, 1), (2, 0.32), (2.76, 0.16), (5.4, 0.05)):
            out += loud * np.sin(2 * np.pi * pitch * times * x) * bump(t, start, 0.002, fall / times**0.7)
    return out


def place(rng, length):
    """A crate set down on a solid floor: short and dull, with nothing like a blast."""
    t = seconds(length)
    out = 0.8 * even(thump(t, 0.004, 105, 0.035))
    out += 0.7 * even(ring(rng, t, 0.004, [(164, 1, 0.05), (262, 0.6, 0.045), (431, 0.35, 0.03), (690, 0.15, 0.02)]))
    out += 0.12 * even(band(rng.normal(0, 1, len(t)), 500, 2200) * bump(t, 0.004, 0.001, 0.008))
    return out


def bells(length, notes):
    """Small bright bells: (start, pitch, loudness, fade)."""
    t = seconds(length)
    out = np.zeros(len(t))
    for start, pitch, loud, fall in notes:
        x = np.clip(t - start, 0, None)
        for times, part in ((1, 1), (2, 0.3), (2.76, 0.14), (5.4, 0.04)):
            out += loud * part * np.sin(2 * np.pi * pitch * times * x) * bump(t, start, 0.002, fall / times**0.7)
    return out


def rush(rng, length):
    """The stars turn into lines: a rising roar with a glassy whistle, cut off at the end."""
    t = seconds(length)
    k = t / length
    noise = rng.normal(0, 1, len(t))
    air = sum(even(band(noise, 90 * 2**n, 200 * 2**n)) * np.clip(1.2 - np.abs(k * 5 - n) * 0.6, 0, 1) for n in range(6))
    pitch = 90 * 2 ** (k * 2.4)
    tone = sum(np.sin(2 * np.pi * np.cumsum(pitch * m) / RATE) / m for m in (1, 1.5, 2, 3))
    return (0.6 * air + 0.5 * tone) * k**1.3 * np.clip((length - t) / 0.12, 0, 1)


def entry(rng, length):
    """Falling through the air of a planet: a deep, shaking roar with hissing on top."""
    t = seconds(length)
    shake = 0.7 + 0.3 * even(band(rng.normal(0, 1, len(t)), 5, 16))
    low = even(band(rng.normal(0, 1, len(t)), 40, 170))
    mid = even(band(rng.normal(0, 1, len(t)), 170, 900))
    hiss = even(band(rng.normal(0, 1, len(t)), 2200, 7000))
    swell = np.clip(t / 0.5, 0, 1) * np.clip((length - t) / 0.9, 0, 1)
    return (low + 0.6 * mid * shake + 0.12 * hiss) * np.clip(shake, 0, 2) * swell


def touchdown(rng, length):
    """Four heavy feet on a metal deck, the springs give in, and a last sigh of gas."""
    t = seconds(length)
    out = np.zeros(len(t))
    for start, loud in ((0.01, 1), (0.05, 0.7), (0.09, 0.8), (0.16, 0.5)):
        out += loud * even(thump(t, start, 62, 0.16))
        out += 0.3 * loud * even(ring(rng, t, start, [(118, 1, 0.3), (203, 0.6, 0.22), (347, 0.4, 0.14), (611, 0.2, 0.08)]))
    out += 0.3 * even(swish(rng, t, 0.25, 0.1, 0.5, 900, 5000))
    return out


def journey(moments, length):
    """The music of the trip to Vesper. `moments` are the film's, from Shared/Launch."""
    t = seconds(length)
    out = np.zeros(len(t))

    def note(midi):
        return 440 * 2 ** ((midi - 69) / 12)

    def add(sound, start, loud):
        i = int(start * RATE)
        n = min(len(sound), len(out) - i)
        out[i : i + n] += sound[:n] * loud

    def pad(chord, start, long, loud, bright=1.0):  # soft strings: a few voices, each a bit out of tune
        x = seconds(long + 1.6)
        shape = np.clip(x / 0.9, 0, 1) ** 1.5 * np.clip((long + 1.6 - x) / 1.6, 0, 1)
        sound = np.zeros(len(x))
        for midi in chord:
            for off in (-0.09, 0.0, 0.08):
                for m in range(1, 7):
                    tune = note(midi + off) * m
                    sound += np.sin(2 * np.pi * tune * x + m + off * 40) / m ** (2.2 - 0.6 * bright)
        add(sound * shape / len(chord) / 3, start, loud)

    def pluck(midi, start, loud, fall=0.35):
        x = seconds(fall * 5)
        sound = sum(np.sin(2 * np.pi * note(midi) * m * x) * np.exp(-x * (1 + m * 0.6) / fall) / m for m in (1, 2, 3, 4))
        add(sound * np.clip(x / 0.004, 0, 1), start, loud)

    def drum(start, loud):
        x = seconds(1.1)
        sound = np.sin(2 * np.pi * np.cumsum(48 * (1 + 1.6 * np.exp(-x / 0.03))) / RATE) * np.exp(-x / 0.24)
        add(sound, start, loud)

    lift, top, land, touch = moments
    d, b, g, a, high = (50, 57, 62, 66), (47, 54, 62, 66), (43, 55, 62, 67), (45, 57, 61, 64), (50, 62, 66, 69, 74)
    # Walking in and the countdown: quiet, then a pulse that grows.
    pad(b, 0.2, 3.8, 0.5, 0.4)
    pad(g, 3.9, 3.4, 0.55, 0.5)
    pad(a, 7.2, lift - 7.4, 0.7, 0.8)
    for k in range(int((lift - 3.3) / 0.25)):
        start = 3.3 + k * 0.25
        pluck((47, 59, 54, 59)[k % 4] + (0 if start < 7.2 else -2), start, 0.12 + 0.02 * k**0.75, 0.16)
    # The climb: big chords, drums and a running figure.
    beat = (top - lift) / 16
    for k, chord in enumerate((d, a, b, g)):
        pad((chord[0] - 12, *chord, chord[-1] + 5 if k != 1 else 69), lift + k * 4 * beat, 4 * beat - 0.3, 1.1, 1.2)
        for n in range(16):
            tune = (chord[1], chord[2], chord[3], chord[2] + 12)[n % 4] + 12
            pluck(tune, lift + (k * 4 + n / 4) * beat, 0.3 if n % 4 else 0.42, 0.2)
        for n in (0, 1.5, 2, 3, 3.5):
            drum(lift + (k * 4 + n) * beat, 1.1 if n == 0 else 0.6)
    # Space: hardly anything, and small bells.
    pad((38, 57, 64, 69), top + 0.2, 5.2, 0.6, 0.3)
    for k, midi in enumerate((81, 78, 76, 85, 83, 78)):
        pluck(midi, top + 0.8 + k * 0.82, 0.2, 0.9)
    pad((45, 57, 62, 64, 69), top + 5.6, 3, 0.8, 1)  # the crossing
    pad((43, 55, 62, 66, 71), top + 9, 3.2, 1.0, 0.9)  # there it is
    for k, midi in enumerate((74, 78, 83, 81, 86)):
        pluck(midi, top + 9.1 + k * 0.36, 0.26, 0.9)
    # Down through the fire, braking, and home on the last chord.
    pad((35, 47, 54, 59), land, 3, 1.1, 1.2)
    for k in range(14):
        drum(land + 0.1 + k * 0.58, 0.5 + 0.03 * k)
    pad((43, 55, 59, 62), land + 3.3, 2.2, 0.9, 1)
    pad((45, 57, 61, 64, 69), land + 5.7, 2.4, 1.0, 1.1)
    pad((38, *high), touch, length - touch - 2.4, 1.1, 1)
    drum(touch, 1.2)
    for k, midi in enumerate((74, 78, 81, 86, 81, 85, 90)):
        pluck(midi, touch + 0.7 + k * 0.42, 0.28, 0.9)
    # A little room around it all.
    for late, loud in ((0.089, 0.28), (0.163, 0.22), (0.271, 0.16), (0.397, 0.1)):
        n = int(late * RATE)
        out[n:] += loud * out[:-n]
    return out * np.clip((length - t) / 1.8, 0, 1)


def steel(rng, t, start, pitch, fall, tap=0.35):
    """A small steel plate that is struck. `tap` is how much of the strike itself you hear."""
    notes = [(pitch, 1, fall), (pitch * 1.58, 0.5, fall * 0.8), (pitch * 2.24, 0.34, fall * 0.6)]
    notes += [(pitch * 2.92, 0.2, fall * 0.45), (pitch * 4.1, 0.1, fall * 0.3)]
    x = np.clip(t - start, 0, None)
    out = sum(loud * np.sin(2 * np.pi * p * x) * bump(t, start, 0.001, f) for p, loud, f in notes)
    strike = band(rng.normal(0, 1, len(t)), 1400, 6000) * bump(t, start, 0.0006, 0.004)
    return out + tap * strike / np.abs(strike).max()


def slide(rng, t, start, length, low, high):
    """A steel hatch running along its rail, from one brightness to another."""
    k = np.clip((t - start) / length, 0, 1)
    noise = rng.normal(0, 1, len(t))
    steps = np.geomspace(low, high, 6)
    out = sum(even(band(noise, f * 0.75, f * 1.35)) * np.clip(1 - np.abs(k * 5 - n), 0, 1) for n, f in enumerate(steps))
    return out * np.sin(np.pi * k) * (0.75 + 0.25 * np.sin(2 * np.pi * 46 * t))


# The buttons and windows (client/UiSound). All of it is steel and stone, so it belongs to
# the same mine, and the direction tells the meaning: up is open, on and yes, down is
# closed, off and no. The notes fit the coin notes of a purchase, which are in C.


def hover(rng, length):
    t = seconds(length)
    return steel(rng, t, 0.002, 2350, 0.009, 0.15)


def press(rng, length):
    """A machine's button: down with a click, and a softer one when it springs back."""
    t = seconds(length)
    pitch = 523 * rng.uniform(0.98, 1.02)
    out = steel(rng, t, 0.002, pitch, 0.022, 0.6) + 0.4 * thump(t, 0.002, 190, 0.02)
    return out + 0.3 * steel(rng, t, 0.052, pitch * 1.5, 0.014, 0.4)


def pick(rng, length):
    """One notch of a ratchet, for choosing one thing out of several."""
    t = seconds(length)
    pitch = 880 * rng.uniform(0.98, 1.02)
    return 0.45 * steel(rng, t, 0.002, pitch * 0.75, 0.012, 0.7) + steel(rng, t, 0.03, pitch, 0.032, 0.45)


def step(rng, length):
    t = seconds(length)
    return steel(rng, t, 0.002, 698, 0.045, 0.3)


def switch(rng, length, on):
    """A big lever: two clacks, the second higher for on and lower for off."""
    t = seconds(length)
    first, second = (440, 784) if on else (784, 392)
    return 0.7 * steel(rng, t, 0.002, first, 0.02, 0.6) + steel(rng, t, 0.085, second, 0.05, 0.5)


def hatch(rng, length, opening):
    """A steel hatch: it slides up and catches, or slides down and shuts."""
    t = seconds(length)
    if opening:
        out = 0.4 * slide(rng, t, 0, 0.17, 700, 3600)
        return out + 1.5 * steel(rng, t, 0.15, 587, 0.05, 0.4) + 1.2 * steel(rng, t, 0.2, 880, 0.07, 0.2)
    out = 0.36 * slide(rng, t, 0, 0.13, 3000, 500)
    return out + 1.7 * steel(rng, t, 0.115, 330, 0.045, 0.5) + 1.2 * thump(t, 0.115, 150, 0.04)


def nope(rng, length):
    """A pickaxe that bounces off rock that is too hard: two dull knocks, going down."""
    t = seconds(length)
    out = np.zeros(len(t))
    for start, pitch, loud in ((0.002, 311, 0.85), (0.125, 220, 1)):
        x = np.clip(t - start, 0, None)
        for times, part in ((1, 1), (2, 0.6), (3, 0.4), (4.2, 0.16)):  # low notes need these on a phone
            out += loud * part * np.sin(2 * np.pi * pitch * times * x) * bump(t, start, 0.002, 0.055 / times**0.4)
        rock = band(rng.normal(0, 1, len(t)), 600, 2400) * bump(t, start, 0.001, 0.012)
        out += 0.7 * loud * rock / np.abs(rock).max()
    return out


def equip(rng, length):
    """A tool drawn along steel, then it rings in your hand."""
    t = seconds(length)
    return 0.35 * slide(rng, t, 0, 0.12, 2200, 6500) + 1.4 * steel(rng, t, 0.1, 1174.7, 0.13, 0.3)


def pour(rng, length):
    """A backpack of ore tipped into a steel hopper."""
    t = seconds(length)
    out = np.zeros(len(t))
    for _ in range(26):
        at = 0.004 + (length - 0.25) * rng.beta(1.3, 2.4)
        loud = rng.uniform(0.35, 1) * (1 - 0.6 * at / length)
        out += loud * steel(rng, t, at, rng.uniform(330, 900), rng.uniform(0.012, 0.03), 0.7)
    return out + 0.7 * even(grains(rng, t, 0, length * 0.8, 170, 700, 4200, 0.005))


def collect(length):
    """A handful of coins landing in your hand, each a bit higher."""
    scale = (783.99, 880, 1046.5, 1174.7, 1318.5, 1568, 1760, 2093)
    notes = [(0.004 + 0.052 * k, pitch, 0.55 + 0.05 * k, 0.07) for k, pitch in enumerate(scale)]
    return bells(length, [*notes, (0.45, 1568, 0.8, 0.2), (0.45, 2093, 1, 0.24)])


def rebirth(rng, length):
    """A great gong that swells, with a ladder of bells climbing out of it."""
    t = seconds(length)
    out = np.zeros(len(t))
    for pitch, loud, fall in ((130.8, 1, 0.9), (196, 0.8, 0.9), (261.6, 0.8, 0.8), (392, 0.55, 0.7), (523.3, 0.4, 0.6)):
        for drift in (-0.7, 0.8):
            out += loud * np.sin(2 * np.pi * (pitch + drift) * t + rng.uniform(0, 6)) * bump(t, 0, 0.3, fall)
    ladder = (523.3, 659.3, 784, 1046.5, 1318.5, 1568, 2093)
    climb = [(0.3 + 0.11 * k, pitch, 0.7 + 0.06 * k, 0.24) for k, pitch in enumerate(ladder)]
    climb += [(1.12, pitch, 0.7, 0.5) for pitch in (1046.5, 1568, 2093)]
    return even(out) + 1.6 * even(bells(length, climb))


def finish(sound, level):
    """Fades the ends and brings every sound to the same loudness."""
    fade = int(0.004 * RATE)
    sound[:fade] *= np.linspace(0, 1, fade)
    sound[-fade * 6 :] *= np.linspace(1, 0, fade * 6)
    # Ears barely notice deep bass, so it doesn't count for the loudness.
    heard = band(sound, 250, 9000)
    window = int(0.05 * RATE)
    power = np.convolve(heard**2, np.ones(window) / window, "same")
    sound = sound * (level / np.sqrt(power.max()))
    return np.tanh(sound * 1.1) / 1.1


def main():
    pieces, regions, at = [], {}, 0.0

    def put(name, sound):
        nonlocal at
        length = len(sound) / RATE
        regions.setdefault(name, []).append((at, at + length))
        pieces.extend([sound, np.zeros(int(GAP * RATE))])
        at += length + int(GAP * RATE) / RATE

    for kind in ("Grass", "Dirt", "Sand", "Stone", "Wood", "Metal", "Snow", "Water"):
        for k in range(STEPS):
            rng = np.random.default_rng(zlib.crc32(f"{kind}{k}".encode()))
            put(kind, finish(footstep(kind, rng), 0.16))
    for k in range(2):
        put("ThunderNear", finish(thunder(np.random.default_rng(40 + k), 7.0, True), 0.3))
        put("ThunderFar", finish(thunder(np.random.default_rng(60 + k), 8.0, False), 0.14))

    rng = np.random.default_rng(80)
    put("CountBeep", finish(beep(0.3, 740), 0.12))
    put("LiftoffBeep", finish(beep(0.9, 1110), 0.12))
    put("Steam", finish(steam(rng, 5.0), 0.1))
    put("Launch", finish(launch(rng, 18.0), 0.32))
    put("Clunk", finish(clunk(rng, 1.4), 0.3))
    put("Space", finish(space(rng, 9.0), 0.12))

    put("Buy", finish(buy(0.8), 0.14))
    for k in range(3):
        put("Place", finish(place(np.random.default_rng(90 + k), 0.45), 0.16))

    # A lucky hit, a finished quest and a new find for the book.
    put("Lucky", finish(bells(0.7, [(0.004, 1318.5, 0.8, 0.09), (0.06, 1975.5, 1, 0.16)]), 0.13))
    win = [(0.004, 523.3, 1, 0.16), (0.12, 659.3, 1, 0.16), (0.24, 784.0, 1, 0.16)]
    win += [(0.38, pitch, 0.6, 0.42) for pitch in (523.3, 784.0, 1046.5, 1318.5)]
    put("Win", finish(bells(2.0, win), 0.15))
    find = [(0.004 + 0.07 * k, pitch, 1 - 0.1 * k, 0.2) for k, pitch in enumerate((1046.5, 1318.5, 1568.0, 2093.0))]
    put("Find", finish(bells(1.2, find), 0.12))

    # The trip to Vesper (LaunchController). The music follows Config.Rocket.Launch:
    # lift-off, space, Vesper's sky, touchdown and the end, in seconds.
    rng = np.random.default_rng(110)
    put("Rush", finish(rush(rng, 3.6), 0.2))
    put("Entry", finish(entry(rng, 4.2), 0.26))
    put("Touchdown", finish(touchdown(rng, 2.2), 0.26))
    put("Journey", finish(journey((10.8, 20.6, 33.0, 41.2), 47.0), 0.16))

    # The buttons and windows.
    put("Hover", finish(hover(np.random.default_rng(120), 0.09), 0.08))
    for k in range(3):
        put("Press", finish(press(np.random.default_rng(130 + k), 0.18), 0.13))
    for k in range(3):
        put("Pick", finish(pick(np.random.default_rng(140 + k), 0.2), 0.12))
    put("Step", finish(step(np.random.default_rng(150), 0.24), 0.12))
    put("SwitchOn", finish(switch(np.random.default_rng(151), 0.34, True), 0.13))
    put("SwitchOff", finish(switch(np.random.default_rng(152), 0.34, False), 0.13))
    put("Open", finish(hatch(np.random.default_rng(153), 0.55, True), 0.13))
    put("Close", finish(hatch(np.random.default_rng(154), 0.4, False), 0.13))
    put("Info", finish(bells(0.6, [(0.004, 880, 1, 0.13)]), 0.1))
    put("Good", finish(bells(0.8, [(0.004, 523.3, 0.8, 0.1), (0.1, 784, 1, 0.19)]), 0.13))
    put("Bad", finish(nope(np.random.default_rng(155), 0.42), 0.15))
    put("Equip", finish(equip(np.random.default_rng(156), 0.65), 0.13))
    for k in range(2):
        put("Deposit", finish(pour(np.random.default_rng(160 + k), 0.8), 0.14))
    put("Collect", finish(collect(1.3), 0.14))
    put("Rebirth", finish(rebirth(np.random.default_rng(170), 3.2), 0.17))

    data = np.clip(np.concatenate(pieces), -0.98, 0.98)
    with tempfile.TemporaryDirectory() as folder:
        raw = Path(folder) / "world.wav"
        with wave.open(str(raw), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes((data * 32767).astype("<i2").tobytes())
        OUT.parent.mkdir(parents=True, exist_ok=True)
        flags = ["-c:a", "libvorbis", "-q:a", "5", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact"]
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(raw), *flags, str(OUT)], check=True)

    lines = [
        "--!strict",
        "-- Written by scripts/make-sounds.py. Don't edit by hand.",
        "-- Where each sound starts and stops in meshes/sounds/World.ogg, in seconds.",
        "",
        "return {",
    ]
    for name, spans in regions.items():
        lines.append(f"\t{name} = {{")
        lines += [f"\t\tNumberRange.new({a:.3f}, {b:.3f})," for a, b in spans]
        lines.append("\t},")
    lines.append("} :: { [string]: { NumberRange } }")
    REGIONS.write_text("\n".join(lines) + "\n")
    print(f"{OUT.name}: {at:.1f} seconds, {OUT.stat().st_size // 1024} KB")


main()
