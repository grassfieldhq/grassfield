#!/usr/bin/env python3
"""Grassfield's own sound set (ADR-0047 part B and its amendment A-1): writes the WAV files of the `grassfield` sound theme.

Standard library only (wave, math, struct). Every sound is synthesised here, in one tonal family: struck tones (sums of sine
partials with exponential envelopes: the mallet, the felt mallet and the bell), tones whose pitch moves (the drop, the falling
felt tone) and plucked strings (Karplus-Strong, excited by a fixed-seed generator), so the output is the same on every run. No
sound is a noise burst. Nothing is sampled, traced or imitated from another system's sounds. 44.1 kHz, mono, 16-bit PCM.

Loudness (docs/design-system.md section 9): each sound is set to the loudness target of its class (TARGETS), measured as the
loudest 400 ms of the K-weighted signal (ITU-R BS.1770 momentary loudness, in LUFS), not by its peak or its mean, so two sounds
of a class sound equally loud. A sound that cannot reach its target under the peak ceiling (-3 dBFS) and the mean ceiling
stops the generation: the sound is redrawn, the target is not bent.

Usage: generate.py              write branding/sounds/grassfield/stereo/*.wav
       generate.py --check      exit 1 when a committed file is missing or differs (by more than 2 LSB per sample: the
                                platform's libm may round a sine differently in its last bit), or a file is not generated here
       generate.py --list       print the file names
       generate.py --loudness   print each file's class, loudness, peak, mean and length (from the committed files)
Licence: MIT (the script and the sounds it writes are the project's own).
"""
import math
import pathlib
import struct
import sys
import wave

RATE = 44100
PEAK = 0.70  # -3 dBFS
MEAN = 0.18  # the highest mean (RMS) level of a sound
WINDOW = 0.4  # seconds: the window of the momentary loudness (BS.1770)
OUT = pathlib.Path(__file__).resolve().parent / "grassfield" / "stereo"

# One loudness target per class (LUFS, the loudest 400 ms; docs/design-system.md section 9). The alerts carry an application's
# call; the volume feedback plays at their level (it says how loud the output now is); the events answer the person's own
# action and sit under the alerts; the notification is the most discreet (cahier des charges section 13, Q-38).
TARGETS = {
    "alert": -19.0,
    "feedback": -19.0,
    "event": -21.0,
    "notice": -23.0,
}


# ---- Building blocks ---------------------------------------------------------------------------------------------------

class Noise:
    """A deterministic white noise in [-1, 1] (a 32-bit linear congruential generator): the pluck's excitation only."""

    def __init__(self, seed):
        self.state = seed & 0xFFFFFFFF

    def next(self):
        self.state = (1664525 * self.state + 1013904223) & 0xFFFFFFFF
        return self.state / 2147483647.5 - 1.0


def mix(*tracks):
    """Tracks as (offset in seconds, samples, gain)."""
    length = max(int(round(off * RATE)) + len(s) for off, s, _ in tracks)
    out = [0.0] * length
    for off, samples, gain in tracks:
        start = int(round(off * RATE))
        for i, v in enumerate(samples):
            out[start + i] += v * gain
    return out


def mallet(freq, seconds, partials, attack=0.002, vibrato=0.0):
    """A struck tone: partials as (frequency ratio, amplitude, decay per second); a short linear attack."""
    n = int(round(seconds * RATE))
    out = []
    for i in range(n):
        t = i / RATE
        env_a = min(1.0, t / attack) if attack > 0 else 1.0
        wobble = 1.0 + vibrato * math.sin(2 * math.pi * 5.5 * t)
        v = 0.0
        for ratio, amp, decay in partials:
            v += amp * math.exp(-decay * t) * math.sin(2 * math.pi * freq * ratio * wobble * t)
        out.append(v * env_a)
    return out


def glide(f0, f1, seconds, decay, glide_time):
    """A sine whose pitch moves from f0 to f1 (exponentially, over glide_time) and fades."""
    return glide_tone(f0, f1, seconds, [(1.0, 1.0, decay)], glide_time, attack=0.001)


def glide_tone(f0, f1, seconds, partials, glide_time, attack=0.002):
    """A struck tone (partials as in mallet) whose pitch moves from f0 to f1, exponentially, over glide_time."""
    n = int(round(seconds * RATE))
    out = []
    phases = [0.0] * len(partials)
    for i in range(n):
        t = i / RATE
        k = min(1.0, t / glide_time)
        f = f0 * (f1 / f0) ** k
        env_a = min(1.0, t / attack) if attack > 0 else 1.0
        v = 0.0
        for j, (ratio, amp, decay) in enumerate(partials):
            phases[j] += 2 * math.pi * f * ratio / RATE
            v += amp * math.exp(-decay * t) * math.sin(phases[j])
        out.append(v * env_a)
    return out


def pluck(freq, seconds, seed, damping=0.996, brightness=0.5):
    """A plucked string (Karplus-Strong): a short excitation in a delay line averaged on each pass, so a tone with a pitch."""
    noise = Noise(seed)
    period = max(2, int(round(RATE / freq)))
    line = [noise.next() for _ in range(period)]
    # A darker excitation for a softer pluck, without a DC offset.
    for i in range(1, period):
        line[i] = brightness * line[i] + (1 - brightness) * line[i - 1]
    mean = sum(line) / period
    line = [v - mean for v in line]
    out = []
    n = int(round(seconds * RATE))
    idx = 0
    for _ in range(n):
        a = line[idx]
        b = line[(idx + 1) % period]
        line[idx] = damping * 0.5 * (a + b)
        out.append(a)
        idx = (idx + 1) % period
    return out


def breath(seconds, seed, cutoff, level, decay):
    """A faint breath under a reed tone: noise through a one-pole low-pass, at `level`, fading by `decay` per second."""
    noise = Noise(seed)
    alpha = 1.0 - math.exp(-2 * math.pi * cutoff / RATE)
    low = 0.0
    out = []
    for i in range(int(round(seconds * RATE))):
        low += alpha * (noise.next() - low)
        out.append(low * level * math.exp(-decay * i / RATE))
    return out


# ---- Loudness (ITU-R BS.1770: the K filter, then the mean square over a window) -------------------------------------------

def biquad(samples, b, a):
    b0, b1, b2 = b
    _, a1, a2 = a
    x1 = x2 = y1 = y2 = 0.0
    out = []
    for x in samples:
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out.append(y)
    return out


def k_weighted(samples):
    """The K filter at RATE: BS.1770's high shelf (the head) then its high-pass (RLB); the standard tabulates them at 48 kHz,
    so they are derived here by the bilinear transform from their analogue parameters."""
    gain_db, q, fc = 3.999843853973347, 0.7071752369554196, 1681.974450955533
    k = math.tan(math.pi * fc / RATE)
    vh = 10 ** (gain_db / 20)
    vb = vh ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    shelf_b = ((vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0)
    shelf_a = (1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
    q, fc = 0.5003270373238773, 38.13547087602444
    k = math.tan(math.pi * fc / RATE)
    a0 = 1 + k / q + k * k
    high_b = (1.0, -2.0, 1.0)
    high_a = (1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
    return biquad(biquad(samples, shelf_b, shelf_a), high_b, high_a)


def loudness(samples):
    """The momentary loudness of the loudest WINDOW (LUFS, mono); a sound shorter than the window is measured with silence."""
    k = k_weighted(samples)
    w = int(round(WINDOW * RATE))
    sq = [v * v for v in k] + [0.0] * max(0, w - len(k))
    run = sum(sq[:w])
    best = run
    for i in range(w, len(sq)):
        run += sq[i] - sq[i - w]
        best = max(best, run)
    z = best / w
    return -0.691 + 10 * math.log10(z) if z > 0 else float("-inf")


def finish(samples, cls, head=0.0008, tail=0.03):
    """Remove the mean, fade in over `head` and out over `tail` (no click at either end), then set the class's loudness target.
    Refuses a sound that would go over PEAK or MEAN to reach it."""
    mean = sum(samples) / len(samples)
    out = [v - mean for v in samples]
    fade_in = max(1, int(head * RATE))
    for i in range(min(fade_in, len(out))):
        out[i] *= i / fade_in
    fade = max(1, int(tail * RATE))
    for i in range(min(fade, len(out))):
        out[len(out) - 1 - i] *= (i / fade) ** 2
    gain = 10 ** ((TARGETS[cls] - loudness(out)) / 20)
    out = [v * gain for v in out]
    peak = max(abs(v) for v in out)
    rms = math.sqrt(sum(v * v for v in out) / len(out))
    if peak > PEAK or rms > MEAN:
        raise ValueError("a %s sound cannot reach %.1f LUFS under the ceilings (peak %.3f, mean %.3f): redraw it"
                         % (cls, TARGETS[cls], peak, rms))
    return out


def pcm(samples):
    return b"".join(struct.pack("<h", max(-32767, min(32767, int(round(v * 32767))))) for v in samples)


# ---- The sounds ----------------------------------------------------------------------------------------------------------

def note(name):
    """Equal temperament, A4 = 440 Hz: "C6", "F#5"."""
    steps = {"C": -9, "C#": -8, "D": -7, "D#": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "A#": 1, "B": 2}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((steps[pitch] + 12 * (octave - 4)) / 12)


# The family's voices: a wooden mallet, a felt mallet (softer, rounder), a struck bell (inharmonic partials).
MARIMBA = [(1.0, 1.0, 9.0), (3.93, 0.22, 26.0), (9.2, 0.05, 60.0)]
FELT = [(1.0, 1.0, 8.0), (2.0, 0.18, 14.0), (3.0, 0.05, 20.0)]
BELL = [(1.0, 1.0, 4.5), (2.76, 0.45, 7.0), (5.40, 0.22, 11.0), (8.93, 0.10, 17.0)]


def meadow():
    # Two soft mallet notes, a fourth apart, rising.
    return finish(mix((0.0, mallet(note("G5"), 0.42, MARIMBA), 0.8), (0.075, mallet(note("C6"), 0.45, MARIMBA), 1.0)), "alert")


def dewdrop():
    # A drop: a sine falling an octave fast, then a smaller second one.
    return finish(mix((0.0, glide(1700.0, 820.0, 0.22, 16.0, 0.05), 1.0), (0.11, glide(2100.0, 1150.0, 0.16, 22.0, 0.04), 0.45)),
                  "alert")


def reed():
    # A short reed tone: odd harmonics, a slow attack, a little vibrato and a faint breath under it.
    partials = [(1.0, 1.0, 5.0), (3.0, 0.32, 7.0), (5.0, 0.12, 10.0)]
    body = mallet(note("A5"), 0.38, partials, attack=0.025, vibrato=0.004)
    return finish(mix((0.0, body, 1.0), (0.0, breath(0.38, 7, 2200.0, 0.05, 9.0), 1.0)), "alert")


def lantern():
    # One clear bell partial set (inharmonic ratios of a struck bell), long and quiet decay.
    return finish(mallet(note("E5"), 0.9, BELL, attack=0.001), "alert")


def ember():
    # Two warm low notes falling a fifth, a soft felt mallet.
    return finish(mix((0.0, mallet(note("D5"), 0.32, FELT, attack=0.006), 1.0), (0.09, mallet(note("G4"), 0.4, FELT, attack=0.006), 0.9)),
                  "alert")


def thistle():
    # Three quick plucks going up a major triad.
    return finish(mix((0.0, pluck(note("G5"), 0.3, 11), 0.8), (0.05, pluck(note("B5"), 0.3, 12), 0.8), (0.10, pluck(note("D6"), 0.34, 13), 1.0)),
                  "alert")


def screen_capture():
    # The picture is taken: one light strike of a small bell, high and short, its octave's shimmer above it. A single tone, not
    # a rhythm of clicks.
    small_bell = [(1.0, 1.0, 13.0), (2.0, 0.22, 20.0), (2.76, 0.18, 26.0), (5.40, 0.06, 40.0)]
    return finish(mallet(note("A6"), 0.32, small_bell, attack=0.0015), "event")


def trash_empty():
    # Emptied: three felt-mallet notes tumbling down by fourths (G5, D5, A4), each a little softer.
    return finish(mix((0.0, mallet(note("G5"), 0.26, FELT, attack=0.004), 1.0), (0.07, mallet(note("D5"), 0.28, FELT, attack=0.004), 0.82),
                      (0.14, mallet(note("A4"), 0.4, FELT, attack=0.004), 0.7)), "event")


def volume_change():
    # The output's new level: one short felt tap.
    tap = [(1.0, 1.0, 16.0), (2.0, 0.15, 28.0)]
    return finish(mallet(note("E6"), 0.24, tap, attack=0.003), "feedback")


def power_plug():
    # A calm two-note chime going up a fifth.
    soft = [(1.0, 1.0, 6.0), (2.0, 0.12, 12.0)]
    return finish(mix((0.0, mallet(note("C5"), 0.5, soft, attack=0.004), 0.8), (0.11, mallet(note("G5"), 0.55, soft, attack=0.004), 1.0)), "event")


def dock_remove():
    # The icon dissolves (docs/design-system.md section 8): one soft felt tone whose pitch sinks a fourth as it fades.
    return finish(glide_tone(note("A5"), note("E5"), 0.36, FELT, 0.14, attack=0.006), "event")


def notification():
    # A banner arrives (cahier des charges section 13, Q-38): two felt notes a major third apart struck together, soft and
    # short, with a faint bell overtone; the quietest sound of the set.
    voice = [(1.0, 1.0, 9.0), (2.0, 0.10, 15.0), (2.76, 0.05, 18.0)]
    return finish(mix((0.0, mallet(note("D6"), 0.4, voice, attack=0.006), 1.0), (0.0, mallet(note("F#6"), 0.36, voice, attack=0.006), 0.45)),
                  "notice")


SOUNDS = {
    "grassfield-alert-meadow.wav": meadow,
    "grassfield-alert-dewdrop.wav": dewdrop,
    "grassfield-alert-reed.wav": reed,
    "grassfield-alert-lantern.wav": lantern,
    "grassfield-alert-ember.wav": ember,
    "grassfield-alert-thistle.wav": thistle,
    "screen-capture.wav": screen_capture,
    "trash-empty.wav": trash_empty,
    "audio-volume-change.wav": volume_change,
    "power-plug.wav": power_plug,
    "grassfield-dock-remove.wav": dock_remove,
    "grassfield-notification.wav": notification,
}


def class_of(name):
    """The loudness class of a file name of SOUNDS."""
    if name.startswith("grassfield-alert-"):
        return "alert"
    return {"audio-volume-change.wav": "feedback", "grassfield-notification.wav": "notice"}.get(name, "event")


def write(path, samples):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm(samples))


def read(path):
    with wave.open(str(path), "rb") as w:
        if (w.getnchannels(), w.getsampwidth(), w.getframerate()) != (1, 2, RATE):
            return None
        frames = w.readframes(w.getnframes())
    return struct.unpack("<%dh" % (len(frames) // 2), frames)


def main(argv):
    if argv == ["--list"]:
        print("\n".join(SOUNDS))
        return 0
    if argv == ["--loudness"]:
        for name in SOUNDS:
            have = read(OUT / name) if (OUT / name).is_file() else None
            if not have:
                print("%-30s missing or unreadable" % name)
                continue
            v = [s / 32767 for s in have]
            peak = max(abs(s) for s in v)
            rms = math.sqrt(sum(s * s for s in v) / len(v))
            print("%-30s %-8s %6.2f LUFS  peak %6.2f dBFS  mean %6.2f dBFS  %4d ms"
                  % (name, class_of(name), loudness(v), 20 * math.log10(peak), 20 * math.log10(rms), math.ceil(len(v) * 1000 / RATE)))
        return 0
    if argv == ["--check"]:
        bad = []
        for name, make in SOUNDS.items():
            path = OUT / name
            samples = make()
            want = struct.unpack("<%dh" % len(samples), pcm(samples))
            have = read(path) if path.is_file() else None
            if have is None or len(have) != len(want) or any(abs(a - b) > 2 for a, b in zip(have, want)):
                bad.append(name)
        extra = sorted(p.name for p in OUT.glob("*.wav") if p.name not in SOUNDS)
        for name in bad:
            print("stale or missing: " + name)
        for name in extra:
            print("not generated here: " + name)
        return 1 if bad or extra else 0
    if argv:
        sys.stderr.write(__doc__)
        return 2
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in SOUNDS.items():
        write(OUT / name, make())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
