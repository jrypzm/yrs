#!/usr/bin/env python3
"""Generate the app's sound effects as CAF files (mono, 16-bit LE PCM, 22050 Hz).

Every sound is synthesized from math below: no samples, no downloads.
Wood knocks = band-passed noise burst + damped inharmonic partials;
chimes = sine partials with a soft attack and exponential decay.
A fixed random seed makes the output byte-for-byte reproducible.

Usage: python3 Tools/make_sounds.py [output_dir]   (default: Sounds/ next to Tools/)
"""

import math
import os
import struct
import sys

import numpy as np

SR = 22050
SEED = 20261211
rng = np.random.default_rng(SEED)

KNOCK_DB = -6.0
CHIME_DB = -9.0


# ---------------------------------------------------------------- building blocks

def silence(dur):
    return np.zeros(int(round(dur * SR)))


def tvec(n):
    return np.arange(n) / SR


def env(n, attack, tau):
    """Raised-cosine attack of `attack` seconds, then exponential decay (time constant tau)."""
    t = tvec(n)
    e = np.exp(-np.maximum(t - attack, 0.0) / tau)
    if attack > 0:
        a = t < attack
        e[a] = 0.5 - 0.5 * np.cos(math.pi * t[a] / attack)
    return e


def bandpass_noise(n, fc, octaves):
    """White noise shaped by a Gaussian band (in log-frequency) around fc."""
    x = rng.standard_normal(n)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    f[0] = 1e-3
    mask = np.exp(-0.5 * (np.log2(f / fc) / (octaves / 2.0)) ** 2)
    y = np.fft.irfft(spec * mask, n)
    return y / (np.max(np.abs(y)) + 1e-12)


def knock(f0, dur=0.16, noise_fc=1800.0, noise_amt=0.35, tau=0.022, body=0.5, bright=1.0):
    """A soft wooden knock: short noise transient + damped inharmonic partials + low body thump."""
    n = int(round(dur * SR))
    t = tvec(n)
    out = noise_amt * bandpass_noise(n, noise_fc, 1.6) * env(n, 0.0008, 0.0045)
    # inharmonic plate/block modes (ratios roughly like a free wooden bar), higher modes die faster
    for ratio, amp, tscale in ((1.0, 1.0, 1.0), (2.76, 0.45 * bright, 0.55),
                               (5.40, 0.20 * bright, 0.35), (8.93, 0.08 * bright, 0.22)):
        ph = rng.uniform(0, 2 * math.pi)
        out += amp * np.sin(2 * math.pi * f0 * ratio * t + ph) * env(n, 0.0015, tau * tscale)
    # low "board" thump with slight downward pitch glide
    fb = 150.0 * (1.0 + 0.15 * np.exp(-t / 0.01))
    out += body * np.sin(2 * math.pi * np.cumsum(fb) / SR) * env(n, 0.002, 0.018)
    return out


def chime_note(freq, dur, tau, attack=0.004, partials=((1.0, 1.0), (2.0, 0.22), (3.0, 0.06))):
    """Soft bell/chime tone: sine partials, soft attack, upper partials decay faster."""
    n = int(round(dur * SR))
    t = tvec(n)
    out = np.zeros(n)
    for ratio, amp in partials:
        out += amp * np.sin(2 * math.pi * freq * ratio * t) * env(n, attack, tau / ratio ** 0.6)
    return out


def mix(total_dur, *parts):
    """parts: (offset_seconds, signal, gain)."""
    out = silence(total_dur)
    for off, sig, gain in parts:
        i = int(round(off * SR))
        m = min(len(sig), len(out) - i)
        out[i:i + m] += gain * sig[:m]
    return out


def finish(x, peak_db, fade_in=0.001, fade_out=0.012):
    """Remove DC, high-pass at ~30 Hz, fade edges (no clicks), normalise peak to peak_db dBFS."""
    x = x - np.mean(x)
    # gentle one-pole DC-blocking high-pass
    r = math.exp(-2 * math.pi * 30.0 / SR)
    y = np.empty_like(x)
    prev_x = prev_y = 0.0
    for i, v in enumerate(x):
        prev_y = v - prev_x + r * prev_y
        prev_x = v
        y[i] = prev_y
    x = y
    ni, no = int(fade_in * SR), int(fade_out * SR)
    x[:ni] *= 0.5 - 0.5 * np.cos(np.linspace(0, math.pi, ni))
    x[-no:] *= 0.5 + 0.5 * np.cos(np.linspace(0, math.pi, no))
    x = x - np.mean(x)
    x[0] = x[-1] = 0.0
    x *= (10 ** (peak_db / 20.0)) / np.max(np.abs(x))
    return x


# ---------------------------------------------------------------- the sounds

def snd_move():
    return finish(mix(0.17, (0.0, knock(620, 0.17), 1.0)), KNOCK_DB)


def snd_capture():
    a = knock(560, 0.2, noise_fc=2100, noise_amt=0.5, tau=0.026, body=0.6, bright=1.2)
    b = knock(700, 0.17, noise_fc=2400, noise_amt=0.45, tau=0.020, body=0.4, bright=1.1)
    return finish(mix(0.22, (0.0, a, 1.0), (0.032, b, 0.8)), KNOCK_DB)


def snd_castle():
    a = knock(600, 0.13, tau=0.020)
    b = knock(640, 0.14, tau=0.020)
    return finish(mix(0.24, (0.0, a, 0.9), (0.090, b, 1.0)), KNOCK_DB)


def snd_check():
    # gentle two-tone chime: B5 then E6 (a perfect fourth up), soft and clear
    a = chime_note(987.77, 0.45, 0.16, attack=0.004)
    b = chime_note(1318.51, 0.34, 0.14, attack=0.004)
    return finish(mix(0.46, (0.0, a, 1.0), (0.11, b, 0.85)), CHIME_DB, fade_out=0.04)


def snd_promote():
    # soft rising sparkle: quick pentatonic arpeggio with a faint shimmer partial
    notes = (1046.50, 1174.66, 1318.51, 1567.98, 2093.00)
    parts = []
    for i, f in enumerate(notes):
        tone = chime_note(f, 0.26, 0.07, attack=0.003,
                          partials=((1.0, 1.0), (2.0, 0.15), (4.02, 0.05)))
        parts.append((i * 0.045, tone, 0.6 + 0.1 * i))
    return finish(mix(0.46, *parts), CHIME_DB, fade_out=0.05)


def snd_end():
    # warm three-note chord (C4 E4 G4), lightly strummed, ~0.6 s
    warm = ((1.0, 1.0), (2.0, 0.35), (3.0, 0.12), (4.0, 0.05))
    parts = [(i * 0.025, chime_note(f, 0.6, 0.30, attack=0.005, partials=warm), g)
             for i, (f, g) in enumerate(((261.63, 1.0), (329.63, 0.85), (392.00, 0.8)))]
    return finish(mix(0.60, *parts), CHIME_DB, fade_out=0.10)


def snd_lowtime():
    # subtle tick-tock: two small high woody clicks, the second slightly lower
    tick = knock(1500, 0.08, noise_fc=3500, noise_amt=0.4, tau=0.010, body=0.0, bright=0.6)
    tock = knock(1150, 0.08, noise_fc=2800, noise_amt=0.4, tau=0.011, body=0.0, bright=0.6)
    return finish(mix(0.40, (0.0, tick, 1.0), (0.20, tock, 0.9)), CHIME_DB)


def snd_correct():
    # pleasant up-chime: G5 -> C6
    a = chime_note(783.99, 0.38, 0.13, attack=0.004)
    b = chime_note(1046.50, 0.30, 0.13, attack=0.004)
    return finish(mix(0.38, (0.0, a, 0.9), (0.08, b, 1.0)), CHIME_DB, fade_out=0.04)


def snd_wrong():
    # soft, low, muted thud: low partials, dark noise, slight pitch drop
    n = int(0.25 * SR)
    t = tvec(n)
    f = 120.0 * (1.0 + 0.25 * np.exp(-t / 0.02))
    body = np.sin(2 * math.pi * np.cumsum(f) / SR) * env(n, 0.004, 0.05)
    body += 0.3 * np.sin(2 * math.pi * np.cumsum(f * 2.3) / SR) * env(n, 0.004, 0.025)
    thud = body + 0.15 * bandpass_noise(n, 400, 1.5) * env(n, 0.002, 0.012)
    return finish(thud, KNOCK_DB - 1.0, fade_in=0.002, fade_out=0.03)


SOUNDS = {
    "move.caf": snd_move,
    "capture.caf": snd_capture,
    "check.caf": snd_check,
    "castle.caf": snd_castle,
    "promote.caf": snd_promote,
    "end.caf": snd_end,
    "lowtime.caf": snd_lowtime,
    "correct.caf": snd_correct,
    "wrong.caf": snd_wrong,
}


# ---------------------------------------------------------------- CAF writer

def write_caf(path, samples):
    """Apple Core Audio Format: 'caff' header, 'desc' chunk, 'data' chunk.

    Header/chunk fields are big-endian; samples are 16-bit signed little-endian
    (kCAFLinearPCMFormatFlagIsLittleEndian = 2, IsFloat bit (1) clear).
    """
    pcm = np.clip(np.round(samples * 32767.0), -32768, 32767).astype("<i2").tobytes()
    out = bytearray()
    out += struct.pack(">4sHH", b"caff", 1, 0)                     # file header
    out += struct.pack(">4sq", b"desc", 32)                         # desc chunk header
    out += struct.pack(">d4sIIIII", float(SR), b"lpcm", 2, 2, 1, 1, 16)
    out += struct.pack(">4sq", b"data", 4 + len(pcm))               # data chunk header
    out += struct.pack(">I", 0)                                     # mEditCount
    out += pcm
    with open(path, "wb") as fh:
        fh.write(out)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(here), "Sounds")
    os.makedirs(out_dir, exist_ok=True)
    total = 0
    for name, fn in SOUNDS.items():
        x = fn()
        path = os.path.join(out_dir, name)
        write_caf(path, x)
        size = os.path.getsize(path)
        total += size
        peak = 20 * math.log10(np.max(np.abs(x)))
        print(f"{name:12s} {len(x) / SR:5.3f} s  peak {peak:6.2f} dBFS  {size:6d} B")
    print(f"total {total} B ({total / 1024:.1f} KiB)")


if __name__ == "__main__":
    main()
