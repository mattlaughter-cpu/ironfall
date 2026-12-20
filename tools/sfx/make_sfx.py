# Ironfall sound design: synthesises the "scientific" energy-weapon sounds (original, CC0 by
# construction) and prepares the CC0 metal-on-metal melee impacts.
#   python3 tools/sfx/make_sfx.py <metal_src_dir_a> <metal_src_dir_b>
# Writes assets/audio/sfx/<group>_<n>.ogg.
import numpy as np, os, sys, subprocess

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(7)


def t_axis(d):
    return np.arange(int(d * SR)) / SR


def save(x, name, rms_db=-11.0, q=6):
    x = np.asarray(x, dtype=np.float64)
    x -= np.mean(x)
    # Loudness match: loudest 100 ms window to the target, then a soft clip safety.
    w = int(0.1 * SR)
    e = np.convolve(x * x, np.ones(w) / w, "same").max()
    x *= 10 ** (rms_db / 20) / np.sqrt(e + 1e-12)
    x = np.tanh(x * 1.1) / 1.1
    fade = min(len(x), int(0.012 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    path = os.path.join(OUT, name)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), path], input=x.astype(np.float32).tobytes(), check=True)


def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def biquad(x, kind, f, q=0.7):
    """RBJ biquad. f may be a scalar or an array (time-varying cutoff)."""
    f = np.broadcast_to(np.asarray(f, dtype=np.float64), x.shape)
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        w0 = 2 * np.pi * min(f[i], SR * 0.45) / SR
        c, s = np.cos(w0), np.sin(w0)
        al = s / (2 * q)
        if kind == "bp":
            b0, b1, b2 = al, 0.0, -al
        elif kind == "lp":
            b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
        else:  # hp
            b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
        a0, a1, a2 = 1 + al, -2 * c, 1 - al
        yi = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, x[i], y1, yi
        y[i] = yi
    return y


def phase(freq):
    return 2 * np.pi * np.cumsum(freq) / SR


def env_ad(n, a, d_curve):
    t = np.arange(n) / SR
    att = np.clip(t / max(a, 1e-4), 0, 1)
    return att * np.exp(-t * d_curve)


def comb(x, delay_s, fb):
    d = int(delay_s * SR)
    y = np.copy(x)
    for i in range(d, len(y)):
        y[i] += fb * y[i - d]
    return y


# --- Energy weapons -------------------------------------------------------------------------------

def beam_shot(seed, f_hi, f_lo, dur=0.34, glass=0.0):
    """Capacitor discharge 'thwip': an exponential pitch dive with FM sidebands, a detuned twin for
    width, a hot click on the attack and a short metallic lab-room ring."""
    r = np.random.default_rng(seed)
    t = t_axis(dur)
    n = len(t)
    k = np.exp(-t / (dur * 0.28))
    f = f_lo + (f_hi - f_lo) * k
    idx = 2.5 * k + 0.3
    mod = np.sin(phase(f * 1.5)) * idx
    car = np.sin(phase(f) + mod) + 0.5 * np.sin(phase(f * 1.007) + mod * 0.8)
    car += 0.18 * np.sign(np.sin(phase(f * 0.5)))   # a little square sub for body
    body = car * env_ad(n, 0.002, 9.0 / dur)
    click = biquad(r.standard_normal(n), "bp", 5200, 1.2) * np.exp(-t * 180)
    x = body + click * 0.9
    if glass > 0:
        for pf in [2913, 4421, 6377]:
            x += glass * 0.25 * np.sin(2 * np.pi * pf * r.uniform(0.97, 1.03) * t) * np.exp(-t * 14) * np.clip(t / 0.01, 0, 1)
    x = x + 0.35 * comb(x, 0.0113, 0.45)[:n]
    return x


def beam_hit(seed, dur=0.34):
    """Impact sizzle: a falling band of noise, crackle impulses and a dropping tone."""
    r = np.random.default_rng(seed)
    t = t_axis(dur)
    n = len(t)
    noise = r.standard_normal(n)
    sweep = 6500 * np.exp(-t * 7) + 1200
    sizzle = biquad(noise, "bp", sweep, 2.0) * np.exp(-t * 11)
    crack = np.zeros(n)
    for _ in range(int(r.integers(18, 30))):
        i = int(r.uniform(0, 0.6) * n)
        crack[i] += r.uniform(-1, 1) * np.exp(-(i / n) * 3)
    crack = biquad(crack, "hp", 2500, 0.7) * 3.0
    tone = np.sin(phase(900 * np.exp(-t * 9) + 140)) * np.exp(-t * 16) * 0.6
    thump = np.sin(phase(110 * np.exp(-t * 6) + 40)) * np.exp(-t * 22) * 0.8
    return sizzle * 1.4 + crack + tone + thump


def tesla_crack(seed, dur=0.3):
    """Tesla coil discharge: mains-hum buzz rich in harmonics, gated by a random arc envelope, with
    sharp crackle on top."""
    r = np.random.default_rng(seed)
    t = t_axis(dur)
    n = len(t)
    f0 = r.uniform(115, 125)
    buzz = sum((1.0 / h) * np.sin(2 * np.pi * f0 * h * t + r.uniform(0, 6.28)) for h in range(1, 28))
    gate = np.zeros(n)
    i = 0
    while i < n:
        L = int(r.uniform(0.008, 0.04) * SR)
        gate[i:i + L] = r.uniform(0.4, 1.0)
        i += L + int(r.uniform(0.0, 0.025) * SR)
    gate = np.convolve(gate, np.ones(60) / 60, "same")
    crack = biquad(r.standard_normal(n), "hp", 3000, 0.7) * (r.random(n) < 0.02) * 6
    x = (buzz * 0.35 + crack) * gate * env_ad(n, 0.003, 4.0 / dur)
    snap = biquad(r.standard_normal(n), "bp", 2400, 0.8) * np.exp(-t * 60) * 1.5
    return x + snap


def cryo_ray(seed, dur=1.15):
    """Frost Ray: a sustained beam. Low reactor hum, a vibrato whine, a glassy cluster of
    inharmonic partials that shimmers, cold hiss and little crystal pings as ice forms."""
    r = np.random.default_rng(seed)
    t = t_axis(dur)
    n = len(t)
    env = np.clip(t / 0.07, 0, 1) * np.clip((dur - t) / 0.3, 0, 1)
    hum = sum((0.6 / h) * np.sin(2 * np.pi * 98 * h * t) for h in range(1, 9))
    whine = np.sin(phase(1320 + 40 * np.sin(2 * np.pi * 6.5 * t) + 180 * t)) * 0.35
    glass = np.zeros(n)
    for pf in [2093, 2637, 3322, 4434, 5588]:
        glass += np.sin(2 * np.pi * pf * r.uniform(0.995, 1.005) * t + r.uniform(0, 6)) * (0.6 + 0.4 * np.sin(2 * np.pi * r.uniform(3, 9) * t))
    glass *= 0.12
    hiss = biquad(r.standard_normal(n), "bp", 7500, 1.4) * 0.5
    pings = np.zeros(n)
    for _ in range(int(r.integers(8, 13))):
        st = r.uniform(0.05, dur - 0.2)
        pf = r.uniform(3000, 7500)
        tt = t - st
        pings += np.where(tt > 0, np.sin(2 * np.pi * pf * tt) * np.exp(-np.maximum(tt, 0) * 40), 0) * 0.35
    x = (hum * 0.5 + whine + glass + hiss) * env + pings * env
    start = beam_shot(seed + 50, 2600, 700, 0.2, glass=1.0)
    x[:len(start)] += start * 0.8
    return x


def cryo_shot(seed):
    """Icebox's basic attack: a bright, glassy discharge."""
    return beam_shot(seed, 3400, 600, 0.28, glass=1.4)


def blaster(seed):
    """Small drone blaster for ranged minions."""
    return beam_shot(seed, 2800, 900, 0.16)


def charge(seed, dur=0.55):
    """Capacitor charge-up whine (rising), for heavy energy shots."""
    r = np.random.default_rng(seed)
    t = t_axis(dur)
    f = 280 * (12 ** (t / dur))
    x = np.sin(phase(f)) * 0.6 + np.sin(phase(f * 2.01)) * 0.25 + biquad(r.standard_normal(len(t)), "bp", f * 1.5, 3) * 0.3
    return x * np.clip(t / 0.08, 0, 1) * (0.4 + 0.6 * t / dur)


def make_energy():
    for i in range(5):
        save(beam_shot(100 + i, 2200 + 260 * i, 240 + 25 * i), "beam_%d.ogg" % i, -12.0)
    for i in range(4):
        save(beam_hit(200 + i), "beam_hit_%d.ogg" % i, -12.0)
    for i in range(4):
        save(tesla_crack(300 + i), "tesla_%d.ogg" % i, -10.0)
    for i in range(3):
        save(cryo_ray(400 + i), "ray_cryo_%d.ogg" % i, -12.0)
    for i in range(4):
        save(cryo_shot(500 + i), "cryo_shot_%d.ogg" % i, -12.5)
    for i in range(4):
        save(blaster(600 + i), "blaster_%d.ogg" % i, -14.0)
    for i in range(2):
        save(charge(700 + i), "charge_%d.ogg" % i, -14.0)


# --- Metal on metal (CC0 recordings: rubberduck's "100 CC0 metal and wood SFX" and "75 CC0
# breaking/falling/hit SFX" on OpenGameArt) -----------------------------------------------------

def make_metal(dirs):
    names = ["metal_hit_01", "metal_hit_02", "metal_hit_03", "metal_hit_04", "metal_hit_05",
             "bfh1_metal_hit_01", "bfh1_metal_hit_02", "bfh1_metal_hit_03", "bfh1_metal_hit_04",
             "bfh1_metal_hit_05", "bfh1_metal_hit_06", "hammer_01", "hammer_02", "hammer_03", "hammer_04"]
    k = 0
    for nm in names:
        src = None
        for d in dirs:
            p = os.path.join(d, nm + ".ogg")
            if os.path.exists(p):
                src = p
        if src is None:
            continue
        x = load(src)
        # Trim leading silence, keep at most 0.6 s.
        a = np.argmax(np.abs(x) > 0.02 * np.max(np.abs(x)))
        x = x[max(0, a - 40): a + int(0.6 * SR)]
        # A little low "mech mass" under the strike so it reads as heavy machines, not a spoon.
        t = np.arange(len(x)) / SR
        thump = np.sin(phase(95 * np.exp(-t * 8) + 45)) * np.exp(-t * 26) * 0.45 * np.max(np.abs(x))
        save(x + thump, "metal_%d.ogg" % k, -10.0)
        k += 1
    return k


if __name__ == "__main__":
    make_energy()
    n = make_metal(sys.argv[1:])
    print("energy groups written; metal clips:", n)
