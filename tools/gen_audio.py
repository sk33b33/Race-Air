#!/usr/bin/env python3
"""Generates every Race Air sound effect and music track from scratch.

All audio is synthesised here (oscillators, filtered noise, envelopes,
simple echo), so it is original to the project. Run from the repo root:

    python3 tools/gen_audio.py

Outputs:
    assets/audio/sfx/*.wav     one-shot effects (16-bit mono 44.1 kHz)
    assets/audio/loops/*.ogg   seamless loops (engine, boost, drift, wind)
    assets/audio/music/*.ogg   menu and race music (seamless stereo loops)

Loops are built to be exactly periodic (whole numbers of cycles, noise
made with random phases in the frequency domain), so they loop without
clicks. Requires numpy and ffmpeg (with libvorbis).
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
rng = np.random.default_rng(1337)


# --------------------------------------------------------------- building blocks

def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def t_n(n):
    """Time axis with exactly n samples (avoids rounding from n / SR)."""
    return np.arange(n) / SR


def saw(freq, t):
    return 2.0 * ((freq * t) % 1.0) - 1.0


def square(freq, t, duty=0.5):
    return np.where(((freq * t) % 1.0) < duty, 1.0, -1.0)


def tri(freq, t):
    return 2.0 * np.abs(2.0 * ((freq * t) % 1.0) - 1.0) - 1.0


def sine(freq, t):
    return np.sin(2.0 * np.pi * freq * t)


def chirp(f0, f1, seconds, curve=1.0):
    """Sine sweep from f0 to f1 (phase-continuous)."""
    t = t_axis(seconds)
    f = f0 + (f1 - f0) * (t / seconds) ** curve
    return np.sin(2.0 * np.pi * np.cumsum(f) / SR)


def spectral_filter(x, lo=0.0, hi=None, slope=6.0):
    """Zero-phase band filter in the frequency domain (soft edges)."""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.ones_like(f)
    if lo > 0:
        g *= 1.0 / (1.0 + (lo / np.maximum(f, 1e-3)) ** slope)
    if hi is not None:
        g *= 1.0 / (1.0 + (f / hi) ** slope)
    return np.fft.irfft(spec * g, n)


def periodic_noise(seconds, lo=20.0, hi=8000.0, tilt=0.0):
    """Band-limited noise that loops perfectly (random phases, exact period)."""
    n = int(seconds * SR)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    mag = ((f >= lo) & (f <= hi)).astype(float)
    mag *= 1.0 / np.maximum(f, 1.0) ** tilt
    phase = rng.uniform(0, 2 * np.pi, len(f))
    x = np.fft.irfft(mag * np.exp(1j * phase), n)
    return x / (np.max(np.abs(x)) + 1e-9)


def noise(seconds):
    return rng.uniform(-1.0, 1.0, int(seconds * SR))


def env(n, attack=0.005, decay=0.1, sustain=0.0, release=0.05, hold=0.0):
    """ADSR envelope of n samples (times in seconds)."""
    a = int(attack * SR)
    d = int(decay * SR)
    h = int(hold * SR)
    r = int(release * SR)
    e = np.zeros(n)
    i = 0
    seg = min(a, n - i)
    e[i:i + seg] = np.linspace(0, 1, seg, endpoint=False)
    i += seg
    seg = min(d, n - i)
    e[i:i + seg] = np.linspace(1, sustain, seg, endpoint=False)
    i += seg
    seg = min(h, n - i)
    e[i:i + seg] = sustain
    i += seg
    seg = min(r, n - i)
    e[i:i + seg] = np.linspace(sustain, 0, seg, endpoint=False)
    return e


def exp_decay(n, tau):
    return np.exp(-np.arange(n) / (tau * SR))


def echo(x, delay, feedback=0.4, taps=4):
    out = x.copy()
    d = int(delay * SR)
    for k in range(1, taps + 1):
        shifted = np.zeros_like(x)
        if d * k < len(x):
            shifted[d * k:] = x[: len(x) - d * k]
        out += shifted * feedback ** k
    return out


def circular_echo(x, delay, feedback=0.35, taps=4):
    """Echo that wraps around, so a loop stays seamless."""
    out = x.copy()
    d = int(delay * SR)
    for k in range(1, taps + 1):
        out += np.roll(x, d * k) * feedback ** k
    return out


def normalize(x, peak=0.9):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


# ------------------------------------------------------------------- writers

def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1 if data.ndim == 1 else 2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes() if data.ndim == 1 else data.reshape(-1).tobytes())


def write_ogg(path, x, quality=5):
    tmp = path + ".tmp.wav"
    if x.ndim == 2:
        stereo = np.stack([x[0], x[1]], axis=1)
        write_wav(tmp, stereo)
    else:
        write_wav(tmp, x)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(quality), path], check=True)
    os.remove(tmp)


# ------------------------------------------------------------------ car loops

def engine_loop():
    # 1.0 s at 56 Hz: every layer (28, 56, 112, 224 Hz) completes whole
    # cycles in the loop, so it repeats without a click.
    t = t_axis(1.0)
    f = 56.0
    x = 0.55 * saw(f, t) + 0.35 * square(f * 0.5, t, 0.3) + 0.25 * saw(f * 2.0, t) + 0.12 * sine(f * 4.0, t)
    # Firing pulses: amplitude ripple at 4x the base (whole cycles per loop).
    x *= 0.75 + 0.25 * sine(f * 0.5, t) ** 2
    x = spectral_filter(x, lo=30.0, hi=1400.0, slope=4.0)
    x += 0.06 * periodic_noise(1.0, 200, 2500, tilt=0.3)
    return normalize(x, 0.8)


def boost_loop():
    roar = periodic_noise(1.5, 120, 5000, tilt=0.4)
    t = t_axis(1.5)
    rumble = 0.6 * sine(40.0, t) + 0.3 * saw(80.0, t)  # 60 and 120 cycles: periodic
    crackle = periodic_noise(1.5, 2500, 9000) * (0.5 + 0.5 * sine(8.0, t)) * 0.25
    return normalize(0.75 * roar + 0.35 * rumble + crackle, 0.8)


def drift_loop():
    t = t_axis(1.0)
    hiss = periodic_noise(1.0, 900, 4500, tilt=0.1)
    squeal = sine(1180.0 + 0.0 * t, t) * (0.6 + 0.4 * sine(7.0, t))   # 1180 cycles: periodic
    squeal += 0.4 * sine(2360.0, t)
    return normalize(0.6 * hiss + 0.35 * squeal, 0.7)


def wind_loop():
    t = t_axis(3.0)
    w = periodic_noise(3.0, 60, 1200, tilt=0.8)
    w *= 0.7 + 0.3 * sine(1.0 / 3.0 * 2, t)  # slow swell, whole cycles in 3 s
    return normalize(w, 0.7)


# ------------------------------------------------------------------ one-shots

def sfx_jump():
    x = chirp(180, 560, 0.22, 0.7) * env(int(0.22 * SR), 0.004, 0.18, 0.0, 0.03)
    puff = spectral_filter(noise(0.22), 300, 3000) * exp_decay(int(0.22 * SR), 0.05) * 0.4
    return normalize(x * 0.8 + puff, 0.8)


def sfx_double_jump():
    n = int(0.35 * SR)
    x = chirp(300, 900, 0.35, 0.6) * env(n, 0.003, 0.3, 0.0, 0.04)
    x += 0.5 * chirp(450, 1350, 0.35, 0.6) * env(n, 0.003, 0.3, 0.0, 0.04)
    sparkle = spectral_filter(noise(0.35), 4000, 12000) * exp_decay(n, 0.08) * 0.35
    return normalize(x + sparkle, 0.85)


def sfx_land():
    n = int(0.35 * SR)
    t = t_axis(0.35)
    thud = sine(55.0 * (1.0 + 0.6 * np.exp(-t * 30)), t) * exp_decay(n, 0.09)
    hit = spectral_filter(noise(0.35), 60, 900) * exp_decay(n, 0.04)
    return normalize(thud + 0.6 * hit, 0.9)


def sfx_impact():
    n = int(0.4 * SR)
    t = t_axis(0.4)
    crunch = spectral_filter(noise(0.4), 200, 5000) * exp_decay(n, 0.06)
    clank = (sine(310, t) + 0.6 * sine(523, t) + 0.4 * sine(871, t)) * exp_decay(n, 0.07) * 0.35
    body = sine(80, t) * exp_decay(n, 0.1)
    return normalize(crunch + clank + body, 0.9)


def _local_noise(seconds, seed):
    """White noise from its own generator, so adding a sound doesn't shift
    the shared random sequence (every other file stays byte-identical)."""
    return np.random.default_rng(seed).uniform(-1.0, 1.0, int(seconds * SR))


def sfx_explosion():
    """Demolition: sharp crack, a rolling low boom and crackling debris."""
    n = int(1.6 * SR)
    t = t_axis(1.6)
    crack = spectral_filter(_local_noise(1.6, 71), 800, 9000) * exp_decay(n, 0.03)
    boom = spectral_filter(_local_noise(1.6, 72), 25, 260) * exp_decay(n, 0.45) * 2.2
    thump = sine(48.0 * (1.0 + 1.2 * np.exp(-t * 18)), t) * exp_decay(n, 0.25)
    grains = (_local_noise(1.6, 73) > 0.985).astype(float) * _local_noise(1.6, 74)
    debris = spectral_filter(grains, 1500, 7000) * np.exp(-t / 0.6) * 1.5
    return normalize(crack + boom + thump + debris, 0.95)


def sfx_zap():
    """Electric orb hit: a sharp crackle, a buzzing 100 Hz arc and fizzing sparks."""
    n = int(1.1 * SR)
    t = t_axis(1.1)
    crack = spectral_filter(_local_noise(1.1, 91), 1500, 11000) * exp_decay(n, 0.05)
    buzz = (square(100.0, t, 0.3) + 0.6 * square(200.0, t, 0.2)) * exp_decay(n, 0.35) * 0.35
    zip_ = chirp(2600, 300, 0.25, 2.0)
    zip_ = np.concatenate([zip_, np.zeros(n - len(zip_))]) * 0.4
    grains = (_local_noise(1.1, 92) > 0.97).astype(float) * _local_noise(1.1, 93)
    fizz = spectral_filter(grains, 2500, 9000) * np.exp(-t / 0.5) * 1.6
    return normalize(crack + buzz + zip_ + fizz, 0.9)


def sfx_wormhole():
    """Wormhole: a rising sweep that folds into a falling one, with a deep swirl."""
    secs = 1.3
    n = int(secs * SR)
    t = t_axis(secs)
    up = chirp(180, 1800, 0.55, 2.0)
    dn = chirp(1800, 120, 0.75, 0.6)
    sweep = np.concatenate([up * np.linspace(0.2, 1.0, len(up)), dn * np.linspace(1.0, 0.0, len(dn))])
    sweep = np.concatenate([sweep, np.zeros(max(0, n - len(sweep)))])[:n]
    swirl = sine(70.0 + 25.0 * np.sin(2 * np.pi * 5.0 * t), t) * env(n, 0.05, 0.3, 0.6, 0.4, 0.5) * 0.5
    air = spectral_filter(_local_noise(secs, 71), 400, 5000) * np.sin(np.pi * t / secs) * 0.35
    return normalize(sweep * 0.6 + swirl + air, 0.9)


def sfx_magnet():
    """Magnetic trap: a heavy clunk, a falling electromagnetic hum and a lifting whine."""
    secs = 1.2
    n = int(secs * SR)
    t = t_axis(secs)
    clunk = sine(55.0, t) * exp_decay(n, 0.12) * 0.9
    hum = (square(60.0, t, 0.5) * 0.25 + sine(120.0, t) * 0.4) * env(n, 0.02, 0.2, 0.7, 0.4, 0.3)
    whine = chirp(300, 1400, 0.9, 1.5)
    whine = np.concatenate([whine, np.zeros(n - len(whine))]) * np.linspace(0.6, 0.0, n) * 0.35
    zap = spectral_filter(_local_noise(secs, 81), 2000, 9000) * exp_decay(n, 0.04) * 0.5
    return normalize(clunk + hum + whine + zap, 0.9)


def sfx_supersonic():
    """Going supersonic: a quick airy crack with a rising whoosh."""
    n = int(0.6 * SR)
    t = t_axis(0.6)
    crack = spectral_filter(_local_noise(0.6, 81), 1200, 10000) * exp_decay(n, 0.02)
    whoosh = spectral_filter(_local_noise(0.6, 82), 400, 5000) * np.sin(np.pi * np.minimum(t / 0.6, 1.0)) ** 2 * 0.5
    sweep = chirp(300, 1400, 0.6, 1.2) * exp_decay(n, 0.2) * 0.25
    return normalize(crack + whoosh + sweep, 0.85)


def sfx_boost_start():
    n = int(0.7 * SR)
    t = t_axis(0.7)
    sweep = chirp(120, 900, 0.7, 1.5) * 0.4
    whoosh = spectral_filter(noise(0.7), 300, 6000) * np.sin(np.pi * np.minimum(t / 0.7, 1.0)) ** 1.5
    e = env(n, 0.02, 0.2, 0.6, 0.3, 0.18)
    return normalize((sweep + whoosh) * e, 0.85)


def sfx_pickup():
    out = np.zeros(int(0.5 * SR))
    for k, note in enumerate([84, 88, 91, 96]):          # C6 E6 G6 C7
        start = int(k * 0.055 * SR)
        n = len(out) - start
        t = t_n(n)
        tone = (sine(midi(note), t) + 0.3 * sine(midi(note) * 2, t)) * exp_decay(n, 0.12)
        out[start:] += tone * 0.5
    return normalize(echo(out, 0.09, 0.3, 3), 0.75)


def sfx_beep(freq=880.0, seconds=0.22):
    n = int(seconds * SR)
    t = t_axis(seconds)
    x = (sine(freq, t) + 0.25 * square(freq, t) * 0.5) * env(n, 0.003, 0.05, 0.7, 0.06, seconds - 0.12)
    return normalize(x, 0.7)


def sfx_go():
    n = int(0.8 * SR)
    t = t_axis(0.8)
    x = sum(sine(midi(m), t) for m in [81, 85, 88]) / 3 + 0.3 * square(midi(81), t) * 0.3
    x *= env(n, 0.005, 0.1, 0.7, 0.4, 0.25)
    return normalize(echo(x, 0.12, 0.3, 3), 0.8)


def arpeggio_chime(notes, step, tail, tau=0.25):
    out = np.zeros(int((step * len(notes) + tail) * SR))
    for k, note in enumerate(notes):
        start = int(k * step * SR)
        n = len(out) - start
        t = t_n(n)
        out[start:] += (tri(midi(note), t) * 0.6 + sine(midi(note) * 2, t) * 0.3) * exp_decay(n, tau)
    return normalize(echo(out, 0.14, 0.3, 3), 0.75)


def sfx_finish():
    out = arpeggio_chime([69, 72, 76, 81, 84, 88], 0.09, 1.4, 0.5)
    t = t_n(len(out))
    pad = sum(saw(midi(m), t) for m in [57, 64, 69]) / 3
    pad = spectral_filter(pad, 60, 2500) * env(len(out), 0.3, 0.5, 0.5, 0.8, 0.6) * 0.35
    return normalize(out + pad, 0.85)


def sfx_respawn():
    sweep = np.concatenate([chirp(1400, 200, 0.35, 0.7), chirp(200, 1200, 0.35, 1.3)])
    n = len(sweep)
    t = t_n(n)
    x = sweep * (0.6 + 0.4 * sine(30, t)) * env(n, 0.01, 0.3, 0.6, 0.3, 0.1)
    return normalize(x, 0.7)


def sfx_ui_click():
    n = int(0.06 * SR)
    t = t_axis(0.06)
    x = (sine(2200, t) + 0.5 * sine(3300, t)) * exp_decay(n, 0.012)
    return normalize(x, 0.6)


def sfx_ui_tick():
    n = int(0.04 * SR)
    t = t_axis(0.04)
    return normalize(sine(1500, t) * exp_decay(n, 0.008) + spectral_filter(noise(0.04), 2000, 8000) * exp_decay(n, 0.004) * 0.4, 0.45)


def sfx_ui_lock():
    n = int(0.18 * SR)
    t = t_axis(0.18)
    thump = sine(90 * (1 + np.exp(-t * 40)), t) * exp_decay(n, 0.05)
    click = sine(2600, t) * exp_decay(n, 0.01) * 0.5
    return normalize(thump + click, 0.7)


def sfx_ui_whoosh():
    n = int(0.35 * SR)
    t = t_axis(0.35)
    x = spectral_filter(noise(0.35), 400, 7000) * np.sin(np.pi * t / 0.35) ** 2
    return normalize(x, 0.5)


def sfx_ui_confirm():
    out = arpeggio_chime([76, 83], 0.07, 0.25, 0.08)
    return normalize(out, 0.6)


def sfx_enter():
    n = int(1.6 * SR)
    t = t_axis(1.6)
    whoosh = spectral_filter(noise(1.6), 200, 9000) * np.sin(np.pi * np.minimum(t / 0.9, 1.0)) ** 2 * 0.6
    chord = sum(saw(midi(m), t) for m in [57, 64, 69, 72, 76]) / 5
    chord = spectral_filter(chord, 80, 3000) * env(n, 0.25, 0.4, 0.6, 0.8, 0.15)
    return normalize(whoosh + chord, 0.85)


# ---------------------------------------------------------------------- music

def drum_kick(n):
    t = np.arange(n) / SR
    return sine(48 * (1 + 2.5 * np.exp(-t * 35)), t) * np.exp(-t * 9)


def drum_snare(n):
    t = np.arange(n) / SR
    return spectral_filter(rng.uniform(-1, 1, n), 900, 9000) * np.exp(-t * 18) * 0.7 + sine(190, t) * np.exp(-t * 25) * 0.4


def drum_hat(n, open_hat=False):
    t = np.arange(n) / SR
    return spectral_filter(rng.uniform(-1, 1, n), 6500, 16000) * np.exp(-t * (14 if open_hat else 60)) * 0.35


def place(track, sig, start):
    end = min(len(track), start + len(sig))
    track[start:end] += sig[: end - start]
    if start + len(sig) > len(track):  # wrap around: seamless loop
        rest = sig[end - start:]
        track[: len(rest)] += rest


def synth_note(freq, seconds, kind="saw", cutoff=2000.0, attack=0.005, release=0.08, detune=0.0):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    if kind == "saw":
        x = saw(freq, t)
        if detune:
            x = 0.5 * x + 0.5 * saw(freq * (1 + detune), t)
    elif kind == "square":
        x = square(freq, t, 0.35)
    elif kind == "tri":
        x = tri(freq, t)
    else:
        x = sine(freq, t)
    x = spectral_filter(x, 30, cutoff, 3.0)
    return x * env(n, attack, seconds * 0.4, 0.6, release, max(0.0, seconds * 0.6 - attack - release))


def render_song(bpm, bars, chords, drums=True, lead=None, arp_kind="square", pad_cutoff=1800, bass_kind="saw"):
    beat = 60.0 / bpm
    bar = beat * 4
    total = int(bar * bars * SR)
    L = np.zeros(total)
    R = np.zeros(total)
    mono = np.zeros(total)
    arp_track = np.zeros(total)
    lead_track = np.zeros(total)
    for b in range(bars):
        chord = chords[b % len(chords)]
        bstart = int(b * bar * SR)
        # Pad: detuned saws, slow attack, whole bar.
        for i, m in enumerate(chord):
            p = synth_note(midi(m), bar * 1.02, "saw", pad_cutoff, attack=bar * 0.3, release=bar * 0.3, detune=0.006)
            pan = (i - 1) * 0.35
            place(L, p * 0.12 * (1 - pan), bstart)
            place(R, p * 0.12 * (1 + pan), bstart)
        # Bass: eighth-note pulse on the chord root (octave jump on the offbeat).
        root = chord[0] - 12
        for e in range(8):
            f = midi(root + (12 if e % 2 else 0))
            note = synth_note(f, beat * 0.45, bass_kind, 700, attack=0.003, release=0.04)
            place(mono, note * 0.32, bstart + int(e * beat * 0.5 * SR))
        # Arpeggio: sixteenths through the chord, up an octave.
        seq = [chord[0], chord[1], chord[2], chord[1] + 12, chord[2] + 12, chord[1] + 12, chord[2], chord[1]]
        for s in range(16):
            m = seq[s % len(seq)] + 12
            note = synth_note(midi(m), beat * 0.22, arp_kind, 3200, attack=0.002, release=0.03)
            place(arp_track, note * 0.1, bstart + int(s * beat * 0.25 * SR))
        if drums:
            for q in range(4):
                qs = bstart + int(q * beat * SR)
                place(mono, drum_kick(int(0.4 * SR)) * 0.9, qs)
                if q in (1, 3):
                    place(mono, drum_snare(int(0.3 * SR)) * 0.55, qs)
                for h in range(2):
                    place(mono, drum_hat(int(0.12 * SR), open_hat=(h == 1 and q == 3)) * 0.8, qs + int(h * beat * 0.5 * SR))
        if lead is not None:
            for (pos, m, length) in lead[b % len(lead)]:
                note = synth_note(midi(m), beat * length, "saw", 2600, attack=0.01, release=0.12, detune=0.004)
                t = np.arange(len(note)) / SR
                note *= 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t)   # light vibrato via AM
                place(lead_track, note * 0.16, bstart + int(pos * beat * SR))
    arp = circular_echo(arp_track, beat * 0.75, 0.35, 4)
    lead_wet = circular_echo(lead_track, beat * 0.5, 0.3, 3)
    L += mono + arp * 0.9 + lead_wet + np.roll(arp, int(0.011 * SR)) * 0.2
    R += mono + np.roll(arp, int(0.013 * SR)) * 0.9 + lead_wet * 0.9
    # Gentle glue: soft clip.
    L = np.tanh(L * 1.4) / 1.4
    R = np.tanh(R * 1.4) / 1.4
    peak = max(np.max(np.abs(L)), np.max(np.abs(R))) + 1e-9
    # Headroom: lossy encoding overshoots peaks, so leave room below full scale.
    return np.stack([L / peak * 0.7, R / peak * 0.7])


def race_music():
    # A minor: Am - F - C - G (two times), 116 bpm, 16 bars.
    chords = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
    rest = []
    melody_a = [[(0, 76, 1.5), (1.5, 74, 0.5), (2, 72, 1), (3, 71, 1)],
                [(0, 72, 1.5), (1.5, 69, 0.5), (2, 72, 2)],
                [(0, 67, 1), (1, 72, 1), (2, 76, 1.5), (3.5, 79, 0.5)],
                [(0, 79, 2), (2, 76, 1), (3, 74, 1)]]
    lead = [rest] * 8 + melody_a + melody_a
    return render_song(116, 16, chords, drums=True, lead=lead, arp_kind="square", pad_cutoff=1600)


def menu_music():
    # F - Am - Em - G (soft), 92 bpm, 8 bars, no drums.
    chords = [[53, 57, 60, 64], [57, 60, 64, 67], [52, 55, 59, 62], [55, 59, 62, 66]]
    chords = [c[:3] for c in chords]
    return render_song(92, 8, chords, drums=False, lead=None, arp_kind="tri", pad_cutoff=1200, bass_kind="tri")


# ------------------------------------------------------------------------ main

def main():
    sfx = {
        "jump": sfx_jump(), "double_jump": sfx_double_jump(), "land": sfx_land(), "impact": sfx_impact(),
        "boost_start": sfx_boost_start(), "pickup": sfx_pickup(), "beep": sfx_beep(), "go": sfx_go(),
        "lap": arpeggio_chime([72, 79], 0.1, 0.5), "final_lap": arpeggio_chime([72, 76, 79, 84], 0.09, 0.6),
        "finish": sfx_finish(), "respawn": sfx_respawn(), "ui_click": sfx_ui_click(), "ui_tick": sfx_ui_tick(),
        "ui_lock": sfx_ui_lock(), "ui_whoosh": sfx_ui_whoosh(), "ui_confirm": sfx_ui_confirm(), "enter": sfx_enter(),
        "explosion": sfx_explosion(), "supersonic": sfx_supersonic(), "zap": sfx_zap(), "wormhole": sfx_wormhole(), "magnet": sfx_magnet(),
    }
    for name, x in sfx.items():
        write_wav(os.path.join(ROOT, "sfx", name + ".wav"), x)
    loops = {"engine": engine_loop(), "boost": boost_loop(), "drift": drift_loop(), "wind": wind_loop()}
    for name, x in loops.items():
        # Seam check before encoding: the wrap-around step must look like any
        # other step (a click would be a big outlier).
        steps = np.abs(np.diff(x))
        seam = abs(x[0] - x[-1])
        pct = (steps < seam).mean() * 100
        print(f"  loop {name}: seam step {seam:.4f} is larger than {pct:.1f}% of in-loop steps")
        write_ogg(os.path.join(ROOT, "loops", name + ".ogg"), x, quality=5)
    write_ogg(os.path.join(ROOT, "music", "race.ogg"), race_music(), quality=5)
    write_ogg(os.path.join(ROOT, "music", "menu.ogg"), menu_music(), quality=5)
    print("wrote", len(sfx), "sfx,", len(loops), "loops, 2 music tracks to", os.path.normpath(ROOT))


if __name__ == "__main__":
    sys.exit(main())
