#!/usr/bin/env python3
"""Build Ironfall's sound bank.

1. Copies selected CC0 Kenney clips (sci-fi, impact, interface, RPG audio packs) into
   assets/audio/sfx/<group>_<n>.ogg.
2. Synthesises the steampunk-specific sounds with numpy (cannon, rocket launch, steam hiss,
   level-up bells, mech footsteps, harpoon, stingers) plus a seamless city ambience loop and
   a dusk music loop, written as .ogg via ffmpeg.

Usage: python3 tools/make_audio.py <kenney_dir>
"""
import os, sys, shutil, subprocess, wave, glob
import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX = os.path.join(ROOT, "assets/audio/sfx")
MUS = os.path.join(ROOT, "assets/audio/music")
TMP = os.environ.get("TMPDIR", "/tmp")
rng = np.random.default_rng(7)


# --------------------------------------------------------------------------------------------
# DSP helpers
# --------------------------------------------------------------------------------------------

def t(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return rng.standard_normal(int(dur * SR))


def fft_filter(x, lo=None, hi=None, tilt=0.0):
    """Brick-ish band filter with soft edges, plus optional spectral tilt (dB/octave)."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    if lo:
        g *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        g *= 1 / (1 + (f / hi) ** 4)
    if tilt:
        g *= (np.maximum(f, 20) / 1000.0) ** (tilt / 6.02)
    return np.fft.irfft(X * g, n)


def onepole(x, cutoff):
    """Time-varying one-pole lowpass; cutoff may be an array (Hz)."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s)
        y[i] = s
    return y


def env(n, attack, decay, sustain_t=0.0):
    tt = np.arange(n) / SR
    e = np.minimum(tt / max(attack, 1e-4), 1.0)
    e *= np.where(tt < attack + sustain_t, 1.0, np.exp(-(tt - attack - sustain_t) / decay))
    return e


def reverb(x, secs=1.6, mix=0.25, damp=3000, stereo=False):
    ir_n = int(secs * SR)
    outs = []
    for ch in range(2 if stereo else 1):
        ir = rng.standard_normal(ir_n) * np.exp(-np.arange(ir_n) / SR * 6.9 / secs)
        ir = fft_filter(ir, hi=damp)
        ir[: int(0.012 * SR)] = 0
        ir /= np.sqrt(np.sum(ir ** 2))
        n = len(x) + ir_n
        wet = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
        dry = np.concatenate([x, np.zeros(ir_n)])
        outs.append(dry * (1 - mix) + wet * mix)
    return np.stack(outs, 1) if stereo else outs[0]


def norm(x, peak=0.89):
    m = np.max(np.abs(x))
    return x / m * peak if m > 0 else x


def fade(x, a=0.002, b=0.02):
    x = x.copy()
    na, nb = int(a * SR), int(b * SR)
    if na:
        x[:na] *= np.linspace(0, 1, na)[:, None] if x.ndim > 1 else np.linspace(0, 1, na)
    if nb:
        x[-nb:] *= np.linspace(1, 0, nb)[:, None] if x.ndim > 1 else np.linspace(1, 0, nb)
    return x


def write(path, x, q=5):
    x = np.clip(x, -1, 1)
    pcm = (x * 32767).astype(np.int16)
    tmp = os.path.join(TMP, "ironfall_tmp.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2 if x.ndim > 1 else 1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)


def loop_seam(x, xf=2.0):
    """Make a seamless loop by crossfading the tail into the head."""
    n = int(xf * SR)
    head, body, tail = x[:n], x[n:-n] if n else x, x[-n:]
    r = np.linspace(0, 1, n)
    if x.ndim > 1:
        r = r[:, None]
    blend = tail * (1 - r) + head * r
    return np.concatenate([x[n:-n], blend])


# --------------------------------------------------------------------------------------------
# Synthesised one-shots
# --------------------------------------------------------------------------------------------

def modal(freqs, decays, amps, dur, noise_amt=0.25, noise_hi=7000.0):
    """Struck metal: inharmonic partials, each with its own decay, plus a short impact transient."""
    n = int(dur * SR)
    tt = t(dur)
    x = np.zeros(n)
    for f, dec, a in zip(freqs, decays, amps):
        x += a * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.0)) * np.exp(-tt * dec)
    x += fft_filter(noise(dur), lo=180, hi=noise_hi) * env(n, 0.0003, 0.018) * noise_amt
    return x


def cannon(v):
    """Breech report: a low boom, a sharp crack, and a short ringing of the barrel."""
    base = 58 + v * 6
    boom = modal([base, base * 1.5, base * 2.24, 140 + v * 8], [2.2, 4.5, 8, 12], [1, 0.45, 0.22, 0.12], 1.1, 0.55, 3500)
    return fade(norm(reverb(boom, 1.1, 0.22, 2200)[: int(1.3 * SR)]), b=0.12)


def pistol(v):
    """Rifle crack: fast transient and a hint of the barrel ringing."""
    n = int(0.45 * SR)
    crack = fft_filter(noise(0.45), lo=900 + v * 80, hi=9000) * env(n, 0.0002, 0.012)
    ring = modal([980 + v * 70, 2460, 4100], [18, 26, 34], [0.25, 0.12, 0.06], 0.45, 0.05, 8000)
    return fade(norm(reverb(crack * 1.3 + ring, 0.35, 0.12, 5000)[: int(0.5 * SR)], 0.8), b=0.05)


def metal_hit(v, heavy=False):
    """Plate or blade being struck. Heavy hits are lower and shorter; light ones ring."""
    base = (150 + v * 28) if heavy else (480 + v * 63)
    ratios = [1.0, 2.32, 3.71, 5.94, 8.41] if heavy else [1.0, 2.76, 5.40, 8.93, 13.3]
    decays = [3.2, 6, 10, 16, 22] if heavy else [6, 10, 16, 24, 32]
    x = modal([base * r for r in ratios], decays, [1, 0.6, 0.32, 0.16, 0.08], 0.7 if heavy else 1.3,
              0.7 if heavy else 0.28, 5000 if heavy else 9000)
    return fade(norm(reverb(x, 0.6, 0.18, 4500)[: int((0.6 if heavy else 1.0) * SR)], 0.86), b=0.06)


def rocket(v):
    """Steam-rocket launch: pop + rising hiss whoosh that fades as it flies away."""
    d = 1.2
    n = int(d * SR)
    tt = t(d)
    pop = np.sin(2 * np.pi * np.cumsum(110 * np.exp(-tt * 14) + 50) / SR) * env(n, 0.001, 0.06)
    cut = 1800 + 2600 * np.minimum(tt / 0.25, 1.0) * np.exp(-tt * 1.2) + v * 200
    hiss = onepole(noise(d), cut) - onepole(noise(d) * 0, 1)
    hiss = fft_filter(hiss, lo=300) * env(n, 0.03, 0.45, 0.1)
    crackle = (rng.random(n) < 0.004) * rng.standard_normal(n) * env(n, 0.02, 0.35) * 2.0
    x = pop * 0.9 + hiss * 1.4 + fft_filter(crackle, lo=1500) * 0.5
    return fade(norm(x), b=0.25)


def hiss(v, dur=0.9):
    """Pressure-valve steam release."""
    n = int(dur * SR)
    x = fft_filter(noise(dur), lo=1500 + v * 300, hi=11000, tilt=-1.5)
    x *= env(n, 0.015, dur * 0.35, dur * 0.15)
    whistle = np.sin(2 * np.pi * (2400 + v * 260) * t(dur)) * env(n, 0.05, dur * 0.25) * 0.05
    return fade(norm(x + whistle, 0.75), b=0.1)


def step(v):
    """Heavy mech footfall: low thud, metal clank, servo whine."""
    d = 0.5
    n = int(d * SR)
    tt = t(d)
    thud = np.sin(2 * np.pi * np.cumsum(55 * np.exp(-tt * 6) + 30) / SR) * env(n, 0.003, 0.08)
    grit = fft_filter(noise(d), lo=150, hi=1200) * env(n, 0.002, 0.05)
    clank_f = 620 + v * 90
    clank = (np.sin(2 * np.pi * clank_f * tt) + 0.6 * np.sin(2 * np.pi * clank_f * 2.76 * tt)) * env(n, 0.001, 0.05) * 0.25
    servo = np.sin(2 * np.pi * np.cumsum(np.full(n, 300.0) - tt * 300) / SR) * env(n, 0.03, 0.06) * 0.05
    return fade(norm(thud + grit * 0.5 + clank + servo, 0.85), b=0.08)


def bell_chord(freqs, d=2.2, spread=0.09):
    n = int(d * SR)
    tt = t(d)
    x = np.zeros(n)
    for i, f in enumerate(freqs):
        o = int(i * spread * SR)
        tb = tt[: n - o]
        partials = [(1, 1.0), (2.0, 0.5), (2.76, 0.35), (5.4, 0.18), (8.9, 0.08)]
        tone = sum(a * np.sin(2 * np.pi * f * m * tb) * np.exp(-tb * (1.6 + m * 0.9)) for m, a in partials)
        x[o:] += tone * np.minimum(tb / 0.002, 1)
    return fade(norm(reverb(x, 1.8, 0.3, 5000)[: int((d + 0.6) * SR)], 0.8), b=0.4)


def harpoon(v):
    d = 0.6
    n = int(d * SR)
    tt = t(d)
    twang_f = 180 + v * 25
    twang = sum(np.sin(2 * np.pi * twang_f * k * tt * (1 - 0.15 * tt)) / k for k in range(1, 6)) * env(n, 0.001, 0.12)
    whoosh = fft_filter(noise(d), lo=600, hi=4000) * env(n, 0.04, 0.12)
    return fade(norm(twang * 0.6 + whoosh * 0.8, 0.8), b=0.1)


def electric(v):
    """Tesla arc zap (Tesla's basic attack)."""
    d = 0.4
    n = int(d * SR)
    tt = t(d)
    buzz = np.sign(np.sin(2 * np.pi * (110 + v * 15) * tt)) * (rng.random(n) < 0.35)
    crackle = fft_filter(noise(d) * (rng.random(n) < 0.08), lo=2000, hi=12000)
    x = fft_filter(buzz, lo=200, hi=6000) * 0.5 + crackle * 1.5
    return fade(norm(x * env(n, 0.002, 0.09)), b=0.08)


def stinger(major=True):
    root = 220.0
    chord = [1, 5 / 4 if major else 6 / 5, 3 / 2, 2]
    d = 4.0
    n = int(d * SR)
    tt = t(d)
    x = np.zeros(n)
    for r in chord:
        for det in (-0.003, 0.0, 0.004):
            f = root * r * (1 + det)
            saw = sum(np.sin(2 * np.pi * f * k * tt) / k for k in range(1, 9))
            x += saw
    x = fft_filter(x, hi=2400) * env(n, 0.6 if major else 0.9, 1.4, 1.0)
    bells = bell_chord([root * 2 * r for r in chord], 3.5, 0.18)
    x = np.concatenate([x, np.zeros(len(bells) - len(x))]) if len(bells) > len(x) else x
    x[: len(bells)] += bells * 0.6
    return fade(norm(reverb(x, 2.5, 0.35, 4000, stereo=True), 0.8), b=0.8)


# --------------------------------------------------------------------------------------------
# Loops
# --------------------------------------------------------------------------------------------

def ambience(d=48.0):
    """Dusk city: wind, distant foundry hum and piston chug, far-off steam, the odd clank."""
    n = int(d * SR)
    tt = t(d)
    out = np.zeros((n, 2))
    for ch in range(2):
        gust = 0.55 + 0.45 * np.sin(2 * np.pi * tt / 11.0 + ch) * np.sin(2 * np.pi * tt / 4.3 + 1.7 * ch)
        wind = onepole(noise(d), 300 + 500 * gust) * (0.6 + 0.4 * gust)
        wind = fft_filter(wind, lo=60)
        out[:, ch] += norm(wind, 0.35)
    hum = sum(np.sin(2 * np.pi * f * tt) * a for f, a in [(48, 1.0), (96, 0.45), (144, 0.2), (61, 0.3)])
    chug = 0.5 + 0.5 * np.maximum(np.sin(2 * np.pi * 1.35 * tt), 0) ** 6
    machine = fft_filter(hum * chug + fft_filter(noise(d), lo=80, hi=400) * chug * 0.6, hi=500)
    machine = norm(machine, 0.16)
    out[:, 0] += machine * 0.8
    out[:, 1] += machine
    # Distant steam vents + metal clanks at random moments, panned.
    for _ in range(9):
        p = rng.uniform(0, d - 3)
        s = hiss(rng.integers(0, 5), rng.uniform(1.0, 2.2)) * 0.05
        s = fft_filter(s, hi=4000)
        i = int(p * SR)
        pan = rng.uniform(0.15, 0.85)
        out[i : i + len(s), 0] += s * (1 - pan)
        out[i : i + len(s), 1] += s * pan
    for _ in range(7):
        p = rng.uniform(0, d - 2)
        f = rng.uniform(300, 700)
        cl = t(1.2)
        s = (np.sin(2 * np.pi * f * cl) + 0.5 * np.sin(2 * np.pi * f * 2.76 * cl)) * np.exp(-cl * 5) * 0.03
        i = int(p * SR)
        pan = rng.uniform(0.1, 0.9)
        out[i : i + len(s), 0] += s * (1 - pan)
        out[i : i + len(s), 1] += s * pan
    wet = reverb(out[:, 0] * 0.5 + out[:, 1] * 0.5, 2.5, 1.0, 2500, stereo=True)[:n]
    out = out * 0.8 + wet * 0.25
    return norm(loop_seam(out, 3.0), 0.7)


def music(bars=16, bpm=66):
    """Dusk theme: low strings drone, brass-ish pad chords, a music-box melody and a ticking clock.
    A minor: Am - F - C - E, Am - Dm - F - E (twice)."""
    beat = 60.0 / bpm
    bar = beat * 4
    d = bars * bar
    n_loop = int(d * SR)
    n = n_loop + int(5 * SR)  # room for the last bar's tail, wrapped onto the start below
    out = np.zeros((n, 2))
    A3 = 220.0
    def hz(semi):
        return A3 * 2 ** (semi / 12)
    prog = [[0, 3, 7], [-4, 0, 3], [3, 7, 10], [-5, -1, 2], [0, 3, 7], [5, 8, 12], [-4, 0, 3], [-5, -1, 2]]
    bass = [0, -4, 3, -5, 0, 5, -4, -5]
    melody = [
        [12, None, 10, 7, None, 8, 7, 5], [3, None, 5, 7, None, None, None, None],
        [10, None, 12, 15, None, 14, 12, 10], [11, None, None, 8, 7, None, 4, None],
        [12, None, 15, 14, None, 12, 10, 12], [17, None, 15, 14, None, 12, None, 10],
        [8, None, 10, 12, None, 10, 8, 7], [8, 7, 5, 4, None, None, None, None],
    ]
    for b in range(bars):
        ci = b % len(prog)
        s0 = int(b * bar * SR)
        ln = int(bar * 1.15 * SR)
        tb = np.arange(ln) / SR
        e = np.minimum(tb / 0.9, 1) * np.where(tb < bar, 1, np.exp(-(tb - bar) / 0.25))
        # Pad (detuned saw stack, low-passed) = brass/strings.
        pad = np.zeros(ln)
        for semi in prog[ci]:
            for det in (-0.004, 0.003):
                f = hz(semi) * (1 + det)
                pad += sum(np.sin(2 * np.pi * f * k * tb + k) / k ** 1.3 for k in range(1, 7))
        pad = fft_filter(pad, hi=1400) * e * 0.10
        lo = sum(np.sin(2 * np.pi * hz(bass[ci] - 12) * k * tb) / k ** 1.6 for k in range(1, 5)) * e * 0.17
        seg = slice(s0, min(n, s0 + ln))
        m = seg.stop - seg.start
        out[seg, 0] += (pad * 1.0 + lo)[:m]
        out[seg, 1] += (pad * 0.85 + lo)[:m]
        # Music box melody (from bar 4 on, so it builds).
        if b >= 4:
            for k, note in enumerate(melody[ci]):
                if note is None:
                    continue
                st = s0 + int(k * beat / 2 * SR)
                nb = int(1.6 * SR)
                tn = np.arange(nb) / SR
                f = hz(note + 12)
                tone = (np.sin(2 * np.pi * f * tn) + 0.3 * np.sin(2 * np.pi * f * 3.0 * tn) + 0.15 * np.sin(2 * np.pi * f * 4.2 * tn)) * np.exp(-tn * 3.2) * np.minimum(tn / 0.003, 1)
                end = min(n, st + nb)
                pan = 0.35 + 0.3 * ((k % 3) / 2)
                out[st:end, 0] += tone[: end - st] * 0.07 * (1 - pan) * 2
                out[st:end, 1] += tone[: end - st] * 0.07 * pan * 2
        # Clock tick on every beat, tock on 1 and 3.
        for k in range(4):
            st = s0 + int(k * beat * SR)
            nb = int(0.06 * SR)
            tk = fft_filter(noise(0.06), lo=3000 if k % 2 else 1500, hi=9000) * np.exp(-np.arange(nb) / SR * 120) * 0.05
            end = min(n, st + nb)
            out[st:end, 0] += tk[: end - st]
            out[st:end, 1] += tk[: end - st] * 0.8
    wet = reverb(out[:, 0] * 0.5 + out[:, 1] * 0.5, 3.0, 1.0, 3500, stereo=True)[:n]
    out = out * 0.75 + wet * 0.35
    # Wrap the reverb tail of the last bar onto the start so the loop is seamless.
    tail = out[n_loop:]
    out = out[:n_loop].copy()
    out[: len(tail)] += tail
    return norm(out, 0.6)


# --------------------------------------------------------------------------------------------
# Kenney picks
# --------------------------------------------------------------------------------------------

KENNEY = {
    "ui_click": ["interface-sounds/*/click_00[1-5]"],
    "ui_open": ["interface-sounds/*/open_00[1-4]"],
    "ui_close": ["interface-sounds/*/close_00[1-4]"],
    "ui_error": ["interface-sounds/*/error_00[4-6]"],
    "ui_confirm": ["interface-sounds/*/confirmation_00[1-4]"],
    "ui_tick": ["interface-sounds/*/tick_00[1-3]"],
    "coins": ["rpg-audio/*/handleCoins*"],
    "hit_light": ["impact-sounds/*/impactMetal_light_00[0-4]"],
    "explode": ["sci-fi-sounds/*/explosionCrunch_00[0-4]"],
    "explode_big": ["sci-fi-sounds/*/lowFrequency_explosion_00[0-1]"],
    "laser": ["sci-fi-sounds/*/laserSmall_00[0-4]"],
    "arc": ["sci-fi-sounds/*/laserLarge_00[0-4]"],
    "field": ["sci-fi-sounds/*/forceField_00[0-4]"],
    "bell": ["impact-sounds/*/impactBell_heavy_00[0-4]"],
    "glass": ["impact-sounds/*/impactGlass_heavy_00[0-4]"],
    "latch": ["rpg-audio/*/metalLatch*", "rpg-audio/*/metalClick*"],
    "blade": ["rpg-audio/*/drawKnife*", "rpg-audio/*/knifeSlice*"],
    "chop": ["rpg-audio/*/chop*", "impact-sounds/*/impactPunch_heavy_00[0-4]"],
    "slime": ["sci-fi-sounds/*/slime_00[0-1]"],
    "glitch": ["interface-sounds/*/glitch_00[1-4]"],
}

LOOPS = {  # Kenney 5 s engine clips trimmed into loops.
    "loop_crawler": "sci-fi-sounds/*/spaceEngineLow_000",
    "loop_gyro": "sci-fi-sounds/*/engineCircular_001",
    "loop_recall": "sci-fi-sounds/*/computerNoise_002",
    "loop_thruster": "sci-fi-sounds/*/thrusterFire_000",
}


def kenney(kdir):
    count = 0
    for group, pats in KENNEY.items():
        files = []
        for p in pats:
            files += sorted(glob.glob(os.path.join(kdir, "kenney_" + p + ".ogg")))
        for i, f in enumerate(files):
            shutil.copy(f, os.path.join(SFX, f"{group}_{i}.ogg"))
            count += 1
        if not files:
            print("WARNING: no files for", group)
    for name, p in LOOPS.items():
        f = sorted(glob.glob(os.path.join(kdir, "kenney_" + p + ".ogg")))[0]
        # Take the steady middle of the clip and crossfade the seam so it loops without pulsing.
        raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", "0.5", "-t", "4.2", "-i", f, "-f", "s16le",
                              "-ac", "1", "-ar", str(SR), "-"], check=True, capture_output=True).stdout
        x = np.frombuffer(raw, dtype=np.int16).astype(float) / 32768.0
        x = loop_seam(x, 0.6)
        x *= 10 ** (-20 / 20) / np.sqrt(np.mean(x ** 2))   # all engine loops at -20 dBFS RMS
        write(os.path.join(SFX, name + ".ogg"), np.clip(x, -0.95, 0.95))
        count += 1
    return count


def main():
    kdir = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.hermes/cache/scratch/kdl")
    for d in (SFX, MUS):
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
    print("kenney clips:", kenney(kdir))
    made = 0
    for v in range(4):
        write(f"{SFX}/cannon_{v}.ogg", cannon(v)); made += 1
        write(f"{SFX}/rifle_{v}.ogg", pistol(v)); made += 1
        write(f"{SFX}/rocket_{v}.ogg", rocket(v)); made += 1
        write(f"{SFX}/steam_{v}.ogg", hiss(v)); made += 1
        write(f"{SFX}/step_{v}.ogg", step(v)); made += 1
        write(f"{SFX}/harpoon_{v}.ogg", harpoon(v)); made += 1
        write(f"{SFX}/zap_{v}.ogg", electric(v)); made += 1
        write(f"{SFX}/clang_{v}.ogg", metal_hit(v, False)); made += 1
        write(f"{SFX}/hit_{v}.ogg", metal_hit(v, True)); made += 1
    write(f"{SFX}/levelup_0.ogg", bell_chord([523.25, 659.25, 783.99, 1046.5], 2.0, 0.08)); made += 1
    write(f"{SFX}/announce_0.ogg", bell_chord([392.0, 493.88, 587.33], 2.4, 0.12)); made += 1
    write(f"{SFX}/announce_bad_0.ogg", bell_chord([392.0, 466.16, 554.37], 2.4, 0.12)); made += 1
    write(f"{SFX}/victory_0.ogg", stinger(True)); made += 1
    write(f"{SFX}/defeat_0.ogg", stinger(False)); made += 1
    print("synth one-shots:", made)
    write(f"{MUS}/ambience_city.ogg", ambience(), 4)
    write(f"{MUS}/theme_dusk.ogg", music(), 5)
    print("loops: 2")


if __name__ == "__main__":
    main()
