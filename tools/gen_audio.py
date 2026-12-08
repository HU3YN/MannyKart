"""Synthesises every sound and music loop for Bloop Rally.

Everything here is original and procedural (numpy only). Sound effects are mono,
music is stereo, all 16-bit at 44.1 kHz. Loops (engines, skid, wind, dirt, waves and
the music) are built circularly, so their end flows straight into their start with
no click, and their reverb tails wrap around too.

Usage: python3 tools/gen_audio.py [out_dir] [only_name ...]
"""
import numpy as np, wave, os, sys, time

SR = 44100
out = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
ONLY = set(sys.argv[2:])
os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(7)


def want(name):
    return not ONLY or name in ONLY


# ----------------------------------------------------------------------------- io
def save(name, x, peak=0.8):
    x = np.asarray(x, dtype=np.float64)
    x = x - x.mean(axis=0)
    m = np.abs(x).max()
    if m > 0 and peak is not None:
        x = x / m * peak
    x = np.clip(x, -1, 1)
    d = np.round(x * 32767).astype(np.int16)
    ch = 1 if d.ndim == 1 else d.shape[1]
    with wave.open(os.path.join(out, name + ".wav"), "wb") as w:
        w.setnchannels(ch); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
    print("  %-18s %5.2fs %s" % (name, len(x) / SR, "stereo" if ch == 2 else "mono"))


# ------------------------------------------------------------------------ basics
def ns(d): return int(round(SR * d))
def T(d): return np.arange(ns(d)) / SR
def mtof(m): return 440.0 * 2 ** ((np.asarray(m, dtype=float) - 69) / 12)
def noise(d, r=None): return (r or rng).uniform(-1, 1, ns(d) if isinstance(d, float) else d)


def fades(x, a=0.002, r=0.01):
    x = x.copy(); ai = min(len(x), max(1, ns(a))); ri = min(len(x), max(1, ns(r)))
    x[:ai] *= np.linspace(0, 1, ai); x[len(x) - ri:] *= np.linspace(1, 0, ri); return x


def adsr(n, a=0.005, d=0.05, s=0.7, r=0.05):
    e = np.full(n, s, dtype=float)
    ai, di, ri = max(1, ns(a)), max(1, ns(d)), max(1, ns(r))
    ai = min(ai, n); e[:ai] = np.linspace(0, 1, ai)
    de = min(n, ai + di); e[ai:de] = np.linspace(1, s, de - ai)
    ri = min(ri, n); e[n - ri:] *= np.linspace(1, 0, ri)
    return e


def expdec(n, k): return np.exp(-np.arange(n) / SR * k)


# ----------------------------------------------------------------- wavetables
TBL = 4096
_tables = {}


def table(shape, nh, roll, width=0.5):
    key = (shape, nh, round(roll, 2), round(width, 3))
    if key in _tables:
        return _tables[key]
    k = np.arange(1, nh + 1, dtype=float)
    if shape == "saw":
        a = 1.0 / k
    elif shape == "square":
        a = np.where(k % 2 == 1, 1.0 / k, 0.0)
    elif shape == "tri":
        a = np.where(k % 2 == 1, (1.0 / k ** 2) * np.where(((k - 1) // 2) % 2 == 0, 1, -1), 0.0)
    elif shape == "pulse":
        a = np.sin(np.pi * k * width) / k
    else:
        a = np.where(k == 1, 1.0, 0.0)
    a = a * np.exp(-(k - 1) / max(roll, 0.01))
    ph = 2 * np.pi * np.arange(TBL) / TBL
    t = np.sin(np.outer(ph, k)) @ a
    t /= max(np.abs(t).max(), 1e-9)
    _tables[key] = t
    return t


def lookup(tab, cyc):
    p = (cyc % 1.0) * TBL; i = p.astype(np.int64); f = p - i
    return tab[i] * (1 - f) + tab[(i + 1) % TBL] * f


def cycles(f, n, ph0=0.0):
    f = np.broadcast_to(np.asarray(f, dtype=float), (n,))
    return ph0 + np.cumsum(f) / SR


def osc(f, d, shape="saw", bright=12.0, pluck=None, width=0.5, ph0=0.0):
    """Band-limited wavetable oscillator. bright = harmonic roll-off (higher = brighter).
    pluck = (extra_bright, tau): brightness that decays like a filter envelope."""
    n = d if isinstance(d, int) else ns(d)
    fa = np.broadcast_to(np.asarray(f, dtype=float), (n,))
    nh = int(np.clip(0.45 * SR / max(float(fa.max()), 1.0), 1, 80))
    c = cycles(fa, n, ph0)
    y = lookup(table(shape, nh, bright, width), c)
    if pluck is not None:
        yb = lookup(table(shape, nh, bright + pluck[0], width), c)
        env = np.exp(-np.arange(n) / SR / pluck[1])
        y = y + (yb - y) * env
    return y


def sine(f, d, ph0=0.0):
    n = d if isinstance(d, int) else ns(d)
    return np.sin(2 * np.pi * cycles(f, n, ph0))


# --------------------------------------------------------------------- filters
def fft_filter(x, lo=None, hi=None, order=2, circular=False, peaks=()):
    """Zero-phase Butterworth-shaped magnitude filter, plus optional (freq, gain, q) peaks."""
    n = len(x); m = n if circular else n + ns(0.25)
    X = np.fft.rfft(x, m, axis=0); f = np.fft.rfftfreq(m, 1 / SR); H = np.ones_like(f)
    if hi is not None: H *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    if lo is not None:
        with np.errstate(divide="ignore"):
            H *= 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-9)) ** (2 * order))
    for pf, g, q in peaks:
        bw = pf / q
        H *= 1 + (g - 1) * np.exp(-0.5 * ((f - pf) / bw) ** 2)
    if X.ndim == 2: H = H[:, None]
    return np.fft.irfft(X * H, m, axis=0)[:n]


def sweep(x, cut, kind="lp", order=2, q=1.5):
    """Time-varying filter: overlapped FFT blocks, each with the cutoff at its centre."""
    B = 1024; hop = B // 2; n = len(x)
    cut = np.broadcast_to(np.asarray(cut, dtype=float), (n,))
    win = np.sin(np.pi * (np.arange(B) + 0.5) / B) ** 2
    xp = np.concatenate([np.zeros(B), x, np.zeros(2 * B)])
    cp = np.concatenate([np.full(B, cut[0]), cut, np.full(2 * B, cut[-1])])
    y = np.zeros(len(xp) + B)
    f = np.fft.rfftfreq(2 * B, 1 / SR)
    for s in range(0, len(xp) - B, hop):
        fc = cp[s + hop]
        if kind == "lp":
            H = 1 / np.sqrt(1 + (f / fc) ** (2 * order))
        elif kind == "hp":
            H = 1 / np.sqrt(1 + (fc / np.maximum(f, 1e-9)) ** (2 * order))
        else:
            H = np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / fc) * q) ** 2)
        y[s:s + 2 * B] += np.fft.irfft(np.fft.rfft(xp[s:s + B] * win, 2 * B) * H, 2 * B)
    return y[B:B + n]


def circ_conv(x, ir):
    n = len(x)
    if len(ir) > n:
        ir = ir[:n]
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, n), n)


def lin_conv(x, ir):
    m = len(x) + len(ir)
    return np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)


def smooth_noise(n, rate, r=None, circular=True):
    """Smooth random curve in about -1..1 with features around `rate` Hz."""
    z = (r or rng).standard_normal(n)
    z = fft_filter(z, hi=rate, order=2, circular=circular)
    return z / max(np.abs(z).max(), 1e-9)


def loop_freq(f):
    """Scale a frequency curve so a loop holds a whole number of cycles (seamless phase)."""
    tot = np.sum(f) / SR; c = max(1, round(tot))
    return f * (c / tot)


# ---------------------------------------------------------------- stereo + space
def pan(x, p=0.0):
    a = (np.clip(p, -1, 1) + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1) * np.sqrt(2)


def make_ir(dur=1.8, rt=1.6, bright=7000, dark=1800, pre=0.015, seed=3, early=True):
    r = np.random.default_rng(seed)
    n = ns(dur); t = np.arange(n) / SR
    chans = []
    for ch in range(2):
        z = r.standard_normal(n)
        zb = fft_filter(z, lo=200, hi=bright); zd = fft_filter(z, lo=150, hi=dark)
        mixk = np.exp(-t * 3.0)
        ir = (zb * mixk + zd * (1 - mixk)) * np.exp(-6.9 * t / rt)
        ir *= np.clip(t / 0.02, 0, 1)
        if early:
            for k in range(7):
                d = r.uniform(0.004, 0.06); ir[ns(d)] += r.uniform(0.3, 0.8) * (1 if r.random() > 0.5 else -1) * 4
        ir = np.concatenate([np.zeros(ns(pre)), ir])
        chans.append(ir / np.sqrt(np.sum(ir ** 2)))
    return np.stack(chans, axis=1)


IR_HALL = make_ir(2.4, 2.0, 7500, 2200, 0.02, 11)
IR_ROOM = make_ir(0.7, 0.45, 9000, 3500, 0.006, 5)
IR_PLATE = make_ir(1.6, 1.3, 9000, 4000, 0.01, 21, early=False)


def reverb(x, ir, wet=0.25, circular=False):
    """x mono (n,) or stereo (n,2) -> stereo with reverb added."""
    if x.ndim == 1:
        x = np.stack([x, x], axis=1)
    n = len(x); y = np.zeros_like(x)
    for c in range(2):
        src = x[:, c] * 0.8 + x[:, 1 - c] * 0.2
        if circular:
            y[:, c] = circ_conv(src, ir[:n, c])
        else:
            y[:, c] = lin_conv(src, ir[:, c])[:n]
    return x + y * wet


def reverb_tail(x, ir, wet=0.25, tail=1.0):
    """Mono SFX -> mono with a reverb tail appended (mono sum of the stereo IR)."""
    ir_m = (ir[:, 0] + ir[:, 1]) * 0.5
    xx = np.concatenate([x, np.zeros(ns(tail))])
    return fades(xx + lin_conv(xx, ir_m)[:len(xx)] * wet, 0.0005, min(0.3, tail * 0.5))


def comp(x, thr=0.5, ratio=3.0, att=0.004, rel=0.12, circular=False):
    """Simple feed-forward compressor on the peak of both channels (mono or stereo).
    circular=True runs it over a wrapped copy so a loop's start and end get the same gain."""
    pre = ns(2.0) if circular else 0
    xx = np.concatenate([x[-pre:], x]) if pre else x
    mono = np.abs(xx) if xx.ndim == 1 else np.abs(xx).max(axis=1)
    k = ns(0.01)
    env = np.convolve(mono, np.ones(k) / k, mode="same") * 1.4
    g = np.ones_like(env); over = env > thr
    g[over] = (thr + (env[over] - thr) / ratio) / env[over]
    # smooth the gain: fast down, slow up (computed on every 8th sample)
    a_rel = np.exp(-8 / (SR * rel)); a_att = np.exp(-8 / (SR * att))
    gg = g[::8]; sm = np.empty_like(gg); s = 1.0
    for i, v in enumerate(gg):
        a = a_att if v < s else a_rel
        s = v + (s - v) * a; sm[i] = s
    out = np.repeat(sm, 8)[:len(g)][pre:]
    return x * (out if x.ndim == 1 else out[:, None])


def softclip(x, knee=0.75):
    y = x.copy(); a = np.abs(y); m = a > knee
    y[m] = np.sign(y[m]) * (knee + (1 - knee) * np.tanh((a[m] - knee) / (1 - knee)))
    return y


# ======================================================================= voices
def mallet(f, d, decay=7.0, hard=1.0):
    """Marimba-ish: fundamental with 4x and 10x partials that die fast."""
    x = T(d)
    y = (np.sin(2 * np.pi * f * x) * np.exp(-x * decay)
         + 0.35 * hard * np.sin(2 * np.pi * f * 3.98 * x) * np.exp(-x * decay * 4)
         + 0.12 * hard * np.sin(2 * np.pi * f * 9.9 * x) * np.exp(-x * decay * 9))
    y += 0.25 * hard * fft_filter(noise(d), lo=2000, hi=8000) * np.exp(-x * 400)
    return fades(y, 0.0008, 0.02)


def bell(f, d, decay=4.0, bright=1.0):
    x = T(d)
    y = np.zeros(len(x))
    for ratio, amp, dk in ((1.0, 1.0, 1.0), (2.0, 0.45, 1.5), (2.76, 0.4 * bright, 2.2), (5.4, 0.25 * bright, 3.5), (8.93, 0.12 * bright, 5.0)):
        y += amp * np.sin(2 * np.pi * f * ratio * x + ratio) * np.exp(-x * decay * dk)
    return fades(y, 0.001, 0.03)


def epiano(f, d, vel=1.0, rel=0.25):
    """FM electric piano: a warm 1:1 body with a short bright 14:1 tine on the attack."""
    n = ns(d + rel); x = np.arange(n) / SR
    c = cycles(f, n) * 2 * np.pi
    idx = (0.9 + 1.4 * vel) * np.exp(-x * 5.0) + 0.25
    y = np.sin(c + idx * np.sin(c))
    y += 0.22 * vel * np.sin(14 * c) * np.exp(-x * 28)
    y += 0.15 * np.sin(2 * c) * np.exp(-x * 3)
    env = np.exp(-x * 1.1) * np.clip(x / 0.003, 0, 1)
    ri = ns(d); env[ri:] *= np.exp(-(x[ri:] - x[ri]) * 18)
    return fades(y * env * (0.6 + 0.4 * vel), 0.0005, 0.02)


def sbass(f, d, drive=1.5, bright=3.0, pluck=(14, 0.06), sub=0.7):
    y = osc(f, d, "saw", bright=bright, pluck=pluck) * 0.6 + sine(f, d) * sub
    y = np.tanh(drive * y) / np.tanh(drive)
    return y * adsr(len(y), 0.003, 0.08, 0.75, 0.035)


def brass(f, d, bright=5.0, vel=1.0):
    """Synth brass: three detuned saws with a brightness swell."""
    n = ns(d); x = np.arange(n) / SR
    y = sum(osc(f * det, n, "saw", bright=bright, pluck=(7 * vel, 0.09), ph0=k * 0.31)
            for k, det in enumerate((0.996, 1.0, 1.0045))) / 3
    y += 0.3 * osc(f * 0.5, n, "pulse", bright=3, width=0.3)
    return y * adsr(n, 0.012, 0.1, 0.8, 0.06)


def pad(f, d, bright=3.0, spread=0.006):
    n = ns(d)
    vs = [osc(f * (1 + spread * k), n, "saw", bright=bright, ph0=0.17 * k) for k in (-1.0, -0.33, 0.33, 1.0)]
    L = vs[0] + vs[2] * 0.7 + vs[1] * 0.4
    R = vs[3] + vs[1] * 0.7 + vs[2] * 0.4
    env = adsr(n, 0.25, 0.3, 0.85, 0.35)
    return np.stack([L * env, R * env], axis=1) * 0.4


def pluck(f, d, shape="square", bright=4.0, decay=14.0):
    n = ns(d)
    y = osc(f, n, shape, bright=bright, pluck=(10, 0.025)) * np.exp(-np.arange(n) / SR * decay)
    return fades(y, 0.0008, 0.01)


# ------------------------------------------------------------------- drum kit
_kit = {}


def drum(name, var=0):
    key = (name, var)
    if key in _kit:
        return _kit[key]
    r = np.random.default_rng(100 + var * 7 + hash(name) % 97)
    if name == "kick":
        d = 0.42; x = T(d)
        f = 48 + 150 * np.exp(-x * 38) + 30 * np.exp(-x * 9)
        y = np.sin(2 * np.pi * cycles(f, len(x))) * np.exp(-x * 7.5)
        cl = fft_filter(r.uniform(-1, 1, len(x)), lo=1500, hi=9000) * np.exp(-x * 350) * 0.6
        y = np.tanh(2.2 * (y + cl)) / np.tanh(2.2)
    elif name == "snare":
        d = 0.32; x = T(d)
        body = (np.sin(2 * np.pi * cycles(185 * (1 + 0.35 * np.exp(-x * 60)), len(x))) * 0.8
                + np.sin(2 * np.pi * cycles(330 * (1 + 0.2 * np.exp(-x * 60)), len(x))) * 0.4) * np.exp(-x * 22)
        nz = fft_filter(r.uniform(-1, 1, len(x)), lo=1400, hi=11000, peaks=((5000, 1.6, 1.5),)) * np.exp(-x * 14)
        y = np.tanh(1.8 * (body + nz * 1.1))
    elif name == "clap":
        d = 0.35; x = T(d); z = fft_filter(r.uniform(-1, 1, len(x)), lo=900, hi=5000, peaks=((1600, 2, 2),))
        env = np.zeros(len(x))
        for k, at in enumerate((0.0, 0.011, 0.022)):
            i = ns(at); env[i:] += np.exp(-(x[i:] - at) * 160) * (0.8 if k < 2 else 1.0)
        env += np.exp(-np.maximum(x - 0.022, 0) * 13) * (x > 0.022) * 0.5
        y = z * env
    elif name in ("hat", "ohat", "ride"):
        d = {"hat": 0.08, "ohat": 0.42, "ride": 1.2}[name]; x = T(d)
        y = np.zeros(len(x))
        for fr in (205.3, 304.4, 369.6, 522.7, 540, 800):  # metallic square partials
            y += np.sign(np.sin(2 * np.pi * fr * (1.0 + 0.002 * var) * 2.1 * x + r.uniform(0, 6)))
        y = fft_filter(y * 0.25 + r.uniform(-1, 1, len(x)) * 0.8, lo=7000 if name != "ride" else 5000, hi=16000)
        y *= np.exp(-x * {"hat": 70, "ohat": 9, "ride": 3.2}[name])
    elif name == "crash":
        d = 2.2; x = T(d)
        y = fft_filter(r.uniform(-1, 1, len(x)), lo=3000, hi=15000) * np.exp(-x * 2.0)
        y += fft_filter(r.uniform(-1, 1, len(x)), lo=900, hi=4000) * np.exp(-x * 7) * 0.5
        y *= np.clip(x / 0.004, 0, 1)
    elif name == "tom":
        f0 = (190, 150, 115, 90)[var % 4]; d = 0.4; x = T(d)
        y = np.sin(2 * np.pi * cycles(f0 * (1 + 0.45 * np.exp(-x * 22)), len(x))) * np.exp(-x * 9)
        y += fft_filter(r.uniform(-1, 1, len(x)), lo=300, hi=3000) * np.exp(-x * 60) * 0.35
        y = np.tanh(1.5 * y)
    elif name == "shaker":
        d = 0.09; x = T(d)
        y = fft_filter(r.uniform(-1, 1, len(x)), lo=5500, hi=14000) * np.sin(np.pi * x / d) ** 3
    elif name == "tamb":
        d = 0.22; x = T(d)
        y = np.zeros(len(x))
        for fr in (6800, 8300, 9700, 11200):
            y += np.sin(2 * np.pi * fr * x + r.uniform(0, 6)) * r.uniform(0.5, 1)
        y = (y * 0.3 + fft_filter(r.uniform(-1, 1, len(x)), lo=6000) * 0.7) * np.exp(-x * 22) * np.clip(x / 0.002, 0, 1)
    elif name == "rim":
        d = 0.06; x = T(d)
        y = (np.sin(2 * np.pi * 1700 * x) * 0.6 + np.sin(2 * np.pi * 820 * x)) * np.exp(-x * 90)
    y = fades(y / max(np.abs(y).max(), 1e-9), 0.0003, 0.01)
    _kit[key] = y
    return y


# ======================================================================= SFX
def sfx():
    t0 = time.time()
    # ----------------------------------------------------------- UI
    if want("menu_move"):
        d = 0.09; x = T(d)
        y = np.sin(2 * np.pi * cycles(1650 * np.exp(-x * 9) + 650, len(x))) * np.exp(-x * 48)
        y += 0.5 * np.sin(2 * np.pi * 3300 * x) * np.exp(-x * 120)
        y += fft_filter(noise(d), lo=2500, hi=9000) * np.exp(-x * 500) * 0.5
        save("menu_move", reverb_tail(fades(y, 0.0004, 0.01), IR_ROOM, 0.12, 0.15), 0.45)
    if want("ui_toggle"):
        d = 0.07; x = T(d)
        y = (np.sin(2 * np.pi * 1180 * x) + 0.4 * np.sin(2 * np.pi * 2360 * x)) * np.exp(-x * 70)
        y += fft_filter(noise(d), lo=3000) * np.exp(-x * 700) * 0.6
        save("ui_toggle", reverb_tail(fades(y, 0.0003, 0.01), IR_ROOM, 0.1, 0.12), 0.42)
    if want("menu_select"):
        y = np.zeros(ns(0.7))
        for i, (m, at) in enumerate(((84, 0.0), (91, 0.055), (96, 0.11))):
            s = mallet(mtof(m), 0.5, 7, 0.8) * (0.8 + 0.1 * i); j = ns(at); y[j:j + len(s)] += s[:len(y) - j]
        x = np.arange(len(y)) / SR
        y += np.sin(2 * np.pi * cycles(140 * np.exp(-x * 20) + 70, len(y))) * np.exp(-x * 30) * 0.5
        y += fft_filter(noise(len(y)), lo=7000) * np.exp(-((x - 0.15) / 0.08) ** 2) * 0.08
        save("menu_select", reverb_tail(y, IR_PLATE, 0.22, 0.5), 0.55)
    if want("menu_back"):
        y = np.zeros(ns(0.45))
        for m, at in ((86, 0.0), (79, 0.06)):
            s = mallet(mtof(m), 0.35, 9, 0.6); j = ns(at); y[j:j + len(s)] += s[:len(y) - j]
        save("menu_back", reverb_tail(y, IR_PLATE, 0.18, 0.35), 0.45)
    if want("whoosh"):
        d = 0.75; x = T(d)
        cut = 350 + 3200 * np.sin(np.pi * np.clip(x / 0.6, 0, 1)) ** 1.5
        y = sweep(rng.standard_normal(len(x)), cut, "bp", q=1.2)
        env = np.sin(np.pi * np.clip(x / 0.62, 0, 1)) ** 2
        y = y * env + sweep(rng.standard_normal(len(x)), cut * 2.2, "bp", q=2.0) * env * 0.35
        save("whoosh", fades(y, 0.002, 0.08), 0.5)
    if want("ui_start"):
        d = 1.6; y = np.zeros(ns(d)); x = T(d)
        for i, m in enumerate((65, 69, 72, 76, 79, 84)):
            s = mallet(mtof(m + 12), 0.9, 5, 0.9) * 0.6; j = ns(i * 0.045); y[j:j + len(s)] += s[:len(y) - j]
        for m in (65, 72, 76, 81):
            e = epiano(mtof(m), 1.0, 0.8) * 0.3; j = ns(0.25); y[j:j + len(e)] += e[:len(y) - j]
        cut = 300 + 6000 * np.clip(x / 0.3, 0, 1) ** 2
        y += sweep(rng.standard_normal(len(x)), cut, "bp", q=1.0) * np.clip(x / 0.3, 0, 1) * np.exp(-np.maximum(x - 0.3, 0) * 6) * 0.35
        y += np.sin(2 * np.pi * cycles(120 * np.exp(-np.maximum(x - 0.28, 0) * 15) + 45, len(x))) * np.exp(-np.maximum(x - 0.28, 0) * 9) * (x > 0.28) * 0.6
        save("ui_start", reverb_tail(fades(y, 0.001, 0.3), IR_HALL, 0.3, 0.9), 0.7)
    if want("boot_sting"):
        d = 2.6; x = T(d); y = np.zeros(len(x))
        # a water-drop "bloop", a soft chord bloom and a sparkle
        f = 260 + 900 * (1 - np.exp(-x * 30))
        drop = np.sin(2 * np.pi * cycles(f, len(x))) * np.exp(-x * 16) * np.clip(x / 0.004, 0, 1)
        y += drop * 0.8
        j = ns(0.18)
        for k, m in enumerate((60, 67, 71, 74, 79)):
            s = epiano(mtof(m), 1.7, 0.7) * 0.35; i = j + ns(k * 0.03); y[i:i + len(s)] += s[:len(y) - i]
        for k, m in enumerate((91, 95, 98, 103)):
            s = bell(mtof(m), 0.9, 4) * 0.12; i = j + ns(0.25 + k * 0.07); y[i:i + len(s)] += s[:len(y) - i]
        save("boot_sting", reverb_tail(fades(y, 0.001, 0.5), IR_HALL, 0.35, 1.2), 0.6)
    if want("tick"):
        d = 0.05; x = T(d)
        y = (np.sin(2 * np.pi * 1900 * x) * 0.7 + np.sin(2 * np.pi * 950 * x)) * np.exp(-x * 110)
        y += fft_filter(noise(d), lo=2500, hi=10000) * np.exp(-x * 600) * 0.7
        save("tick", fades(y, 0.0003, 0.008), 0.4)
    if want("rev"):
        # a short engine blip: pulse train with a revving firing rate through exhaust resonances
        d = 1.2; x = T(d)
        f0 = 32 + 90 * np.exp(-((x - 0.3) / 0.16) ** 2) + 18 * np.exp(-((x - 0.62) / 0.12) ** 2)
        y = engine_pulses(f0, len(x), seed=4, res=((140, 25, 1.0), (420, 40, 0.6), (1150, 90, 0.25)), circular=False)
        env = np.clip(x / 0.03, 0, 1) * np.clip((d - x) / 0.35, 0, 1)
        save("rev", reverb_tail(y * env, IR_ROOM, 0.15, 0.2), 0.6)

    # ------------------------------------------------------- countdown / race flow
    if want("beep"):
        d = 0.42; x = T(d)
        y = osc(587.3, d, "pulse", bright=5, width=0.3, pluck=(6, 0.05)) * 0.5 + np.sin(2 * np.pi * 587.3 * x) * 0.6
        y += np.sin(2 * np.pi * 1174.7 * x) * 0.2 * np.exp(-x * 10)
        y *= adsr(len(x), 0.002, 0.05, 0.75, 0.06) * np.clip((0.3 - x) / 0.05, 0, 1)
        save("beep", reverb_tail(y, IR_ROOM, 0.2, 0.3), 0.6)
    if want("go"):
        d = 3.2; x = T(d); y = np.zeros(len(x))
        tone = osc(1174.7, 0.75, "pulse", bright=6, width=0.3, pluck=(8, 0.08)) * 0.45 + sine(1174.7, 0.75) * 0.5
        tone += sine(1760, 0.75) * 0.25
        tone *= adsr(len(tone), 0.002, 0.08, 0.8, 0.2)
        y[:len(tone)] += tone
        # start "whoomph" and crowd roar
        y += fft_filter(noise(d), hi=900) * np.exp(-x * 9) * 0.6
        y += crowd(d, seed=1, swell=0.15, decay=0.55) * 0.6
        save("go", reverb_tail(fades(y, 0.001, 0.6), IR_ROOM, 0.15, 0.4), 0.75)
    if want("lap"):
        y = np.zeros(ns(1.0))
        for i, m in enumerate((81, 85, 88, 93)):
            s = mallet(mtof(m), 0.7, 6) * 0.7 + bell(mtof(m + 12), 0.7, 5) * 0.2
            j = ns(i * 0.07); y[j:j + len(s)] += s[:len(y) - j]
        save("lap", reverb_tail(y, IR_PLATE, 0.25, 0.6), 0.6)
    if want("final_lap"):
        y = final_lap_sting()
        save("final_lap", y, 0.72)
    if want("finish"):
        y = finish_fanfare()
        save("finish", y, 0.78)

    # ------------------------------------------------------- driving
    if want("boost"):
        d = 1.3; x = T(d)
        whoomph = fft_filter(noise(d), lo=60, hi=700) * np.exp(-x * 7) * np.clip(x / 0.006, 0, 1) * 1.3
        cut = 500 + 5000 * (1 - np.exp(-x * 3.0))
        jet = sweep(rng.standard_normal(len(x)), cut, "bp", q=0.9) * adsr(len(x), 0.03, 0.1, 0.85, 0.6)
        roar = engine_pulses(140 + 60 * (1 - np.exp(-x * 4)), len(x), seed=9,
                             res=((300, 30, 1.0), (900, 60, 0.6), (2200, 150, 0.3)), circular=False) * adsr(len(x), 0.02, 0.1, 0.8, 0.5) * 0.5
        sub = np.sin(2 * np.pi * cycles(70 + 40 * np.exp(-x * 20), len(x))) * np.exp(-x * 6) * 0.7
        y = whoomph + jet * 0.8 + roar + sub
        save("boost", reverb_tail(fades(y, 0.001, 0.3), IR_ROOM, 0.15, 0.3), 0.75)
    if want("spark"):
        d = 0.45; x = T(d)
        y = np.zeros(len(x))
        for _ in range(14):
            i = rng.integers(0, ns(0.25)); L = rng.integers(40, 200)
            y[i:i + L] += fft_filter(noise(int(L)), lo=3500) * np.exp(-np.arange(L) / (L / 5)) * rng.uniform(0.4, 1)
        y += np.sin(2 * np.pi * cycles(1800 + 1600 * (1 - np.exp(-x * 25)), len(x))) * np.exp(-x * 9) * 0.35
        y += bell(2637, d, 9, 0.6) * 0.25
        save("spark", reverb_tail(fades(y, 0.0005, 0.05), IR_ROOM, 0.15, 0.2), 0.5)
    if want("bump"):
        d = 0.3; x = T(d)
        y = np.sin(2 * np.pi * cycles(62 + 90 * np.exp(-x * 40), len(x))) * np.exp(-x * 18)
        for f, k in ((430, 40), (690, 55), (1130, 70)):  # plastic body modes
            y += np.sin(2 * np.pi * f * x + rng.uniform(0, 6)) * np.exp(-x * k) * 0.25
        y += fft_filter(noise(d), lo=200, hi=3000) * np.exp(-x * 60) * 0.7
        save("bump", fades(np.tanh(1.6 * y), 0.0005, 0.03), 0.78)
    if want("hit"):
        d = 1.1; x = T(d)
        y = np.sin(2 * np.pi * cycles(50 + 120 * np.exp(-x * 30), len(x))) * np.exp(-x * 8) * 1.1
        y += fft_filter(noise(d), lo=300, hi=6000) * np.exp(-x * 22) * 0.9
        for f, k in ((310, 18), (520, 25), (870, 32), (1340, 45)):
            y += np.sin(2 * np.pi * f * x + rng.uniform(0, 6)) * np.exp(-x * k) * 0.22
        fw = (700 * np.exp(-x * 2.6) + 140) * (1 + 0.06 * np.sin(2 * np.pi * 13 * x))
        y += osc(fw, d, "tri", bright=4) * np.clip((x - 0.06) / 0.04, 0, 1) * np.exp(-x * 2.4) * 0.35
        for k, m in enumerate((96, 100, 103)):
            s = bell(mtof(m), 0.4, 8) * 0.12; j = ns(0.2 + k * 0.09); y[j:j + len(s)] += s[:len(y) - j]
        save("hit", reverb_tail(fades(np.tanh(1.3 * y), 0.0005, 0.1), IR_ROOM, 0.18, 0.3), 0.8)
    if want("hop"):
        # drift hop: a springy rubber "boing" with a little tyre chirp
        d = 0.22; x = T(d)
        f = 240 + 260 * (1 - np.exp(-x * 40)) + 25 * np.sin(2 * np.pi * 22 * x) * np.exp(-x * 12)
        y = np.sin(2 * np.pi * cycles(f, len(x))) * np.exp(-x * 16)
        y += osc(1500 + 300 * x / d, d, "pulse", bright=3, width=0.2) * np.exp(-x * 45) * 0.25
        y += fft_filter(noise(d), lo=150, hi=900) * np.exp(-x * 60) * 0.5
        save("hop", fades(y, 0.0005, 0.03), 0.55)
    if want("pop"):
        d = 0.16; x = T(d)
        y = np.sin(2 * np.pi * cycles(420 + 1400 * (1 - np.exp(-x * 70)), len(x))) * np.exp(-x * 32)
        y += fft_filter(noise(d), lo=2500) * np.exp(-x * 300) * 0.4
        save("pop", reverb_tail(fades(y, 0.0004, 0.02), IR_ROOM, 0.12, 0.12), 0.6)
    if want("box"):
        d = 0.8; x = T(d)
        y = fft_filter(noise(d), lo=2000, hi=12000) * np.exp(-x * 26) * 0.7
        for _ in range(26):  # shards
            f = rng.uniform(2200, 7500); at = rng.uniform(0.0, 0.09); i = ns(at)
            s = np.sin(2 * np.pi * f * x[: len(x) - i]) * np.exp(-x[: len(x) - i] * rng.uniform(25, 60)) * rng.uniform(0.1, 0.3)
            y[i:] += s
        y += np.sin(2 * np.pi * cycles(260 * np.exp(-x * 25) + 90, len(x))) * np.exp(-x * 30) * 0.55
        for k, m in enumerate((88, 92, 95, 100)):
            s = bell(mtof(m), 0.5, 7, 0.7) * 0.14; j = ns(0.07 + k * 0.045); y[j:j + len(s)] += s[:len(y) - j]
        save("box", reverb_tail(fades(y, 0.0005, 0.08), IR_ROOM, 0.15, 0.3), 0.66)
    if want("item_get"):
        y = np.zeros(ns(0.8))
        for i, m in enumerate((88, 95, 100)):
            s = bell(mtof(m), 0.6, 6) * 0.5 + mallet(mtof(m), 0.6, 9) * 0.4; j = ns(i * 0.06); y[j:j + len(s)] += s[:len(y) - j]
        x = np.arange(len(y)) / SR
        y += fft_filter(noise(len(y)), lo=7000) * np.exp(-((x - 0.2) / 0.1) ** 2) * 0.08
        save("item_get", reverb_tail(y, IR_PLATE, 0.22, 0.5), 0.58)
    if want("rocket"):
        d = 1.1; x = T(d)
        crack = fft_filter(noise(d), lo=200, hi=4000) * np.exp(-x * 40) * 1.2
        hiss = sweep(rng.standard_normal(len(x)), 600 + 4500 * x / d, "bp", q=0.8) * adsr(len(x), 0.02, 0.05, 1, 0.45)
        tone = osc(200 + 650 * (x / d) ** 1.3, d, "saw", bright=5) * (1 + 0.35 * np.sin(2 * np.pi * 28 * x)) * adsr(len(x), 0.03, 0.05, 1, 0.4) * 0.25
        save("rocket", reverb_tail(fades(crack + hiss + tone, 0.0005, 0.2), IR_ROOM, 0.15, 0.3), 0.68)
    if want("goo"):
        d = 0.6; x = T(d)
        fg = 480 * np.exp(-x * 4.5) + 80
        y = np.sin(2 * np.pi * cycles(fg * (1 + 0.15 * np.sin(2 * np.pi * 21 * x)), len(x))) * (0.7 + 0.3 * np.sin(2 * np.pi * 21 * x))
        y += fft_filter(noise(d), lo=120, hi=900) * np.exp(-x * 7) * 0.9
        for k in range(5):
            at = 0.05 + k * 0.08; i = ns(at); dd = len(x) - i
            y[i:] += np.sin(2 * np.pi * cycles(500 + 500 * (1 - np.exp(-x[:dd] * 60)), dd)) * np.exp(-x[:dd] * 40) * 0.3
        y *= adsr(len(x), 0.004, 0.05, 0.85, 0.2)
        save("goo", reverb_tail(y, IR_ROOM, 0.15, 0.2), 0.6)
    if want("shield"):
        d = 0.9; x = T(d)
        y = np.zeros(len(x))
        for det, a in ((1.0, 0.5), (1.008, 0.35), (0.992, 0.35), (2.0, 0.2), (3.0, 0.08)):
            y += np.sin(2 * np.pi * cycles((420 + 1100 * (1 - np.exp(-x * 4))) * det, len(x))) * a
        y += fft_filter(noise(d), lo=6000) * 0.1 * (1 + np.sin(2 * np.pi * 15 * x))
        y *= adsr(len(x), 0.03, 0.1, 0.8, 0.45)
        save("shield", reverb_tail(y, IR_PLATE, 0.2, 0.4), 0.52)

    # ------------------------------------------------------- loops
    if want("engine_low"):
        y = engine_loop(40.0, 2.0, seed=21, res=((95, 14, 1.0), (260, 22, 0.8), (720, 45, 0.35), (1600, 110, 0.1)), nz=0.18, whine=0.0)
        save("engine_low", y, 0.7)
    if want("engine_high"):
        y = engine_loop(80.0, 1.0, seed=22, res=((210, 20, 1.0), (560, 35, 0.8), (1350, 70, 0.4), (2900, 160, 0.15)), nz=0.12, whine=0.06)
        save("engine_high", y, 0.7)
    if want("engine"):
        y = engine_loop(62.0, 1.0, seed=23, res=((170, 18, 1.0), (470, 30, 0.8), (1150, 60, 0.35), (2500, 140, 0.12)), nz=0.14, whine=0.03)
        save("engine", y, 0.7)
    if want("skid"):
        d = 2.0; n = ns(d); x = np.arange(n) / SR
        f = 1150 + 110 * smooth_noise(n, 4) + 40 * np.sin(2 * np.pi * 7 * x) + 25 * smooth_noise(n, 30)
        f = loop_freq(f)
        y = osc(f, n, "pulse", bright=3, width=0.15)
        y += 0.4 * osc(loop_freq(f * 1.5), n, "pulse", bright=2, width=0.2)
        amp = 0.65 + 0.35 * smooth_noise(n, 22)
        y *= amp
        y += fft_filter(rng.standard_normal(n), lo=2200, hi=7000, circular=True) * 0.18 * (0.7 + 0.3 * smooth_noise(n, 12))
        y += fft_filter(rng.standard_normal(n), lo=60, hi=400, circular=True) * 0.35
        save("skid", y, 0.6)
    if want("wind"):
        d = 4.0; n = ns(d); x = np.arange(n) / SR
        gust = 0.6 + 0.25 * np.sin(2 * np.pi * 0.5 * x) + 0.15 * np.sin(2 * np.pi * 1.25 * x + 1)
        y = fft_filter(rng.standard_normal(n), lo=120, hi=1800, circular=True) * gust
        whistle = fft_filter(rng.standard_normal(n), lo=700, hi=1100, order=4, circular=True)
        y += whistle * (0.3 + 0.3 * np.sin(2 * np.pi * 0.75 * x + 2)) * 0.8
        y += fft_filter(rng.standard_normal(n), lo=3000, hi=7000, circular=True) * 0.12 * gust
        save("wind", y, 0.55)
    if want("dirt"):
        d = 1.5; n = ns(d)
        y = fft_filter(rng.standard_normal(n), lo=40, hi=350, circular=True) * (0.7 + 0.3 * smooth_noise(n, 25))
        imp = np.zeros(n)
        for _ in range(160):
            imp[rng.integers(0, n)] += rng.uniform(-1, 1)
        kern = fft_filter(noise(0.006), lo=1200, hi=6000) * np.exp(-np.arange(ns(0.006)) / SR * 600)
        y += circ_conv(imp, np.concatenate([kern, np.zeros(n - len(kern))])) * 2.5
        save("dirt", y, 0.55)
    if want("waves"):
        d = 6.0; n = ns(d); x = np.arange(n) / SR
        swell = 0.3 + 0.7 * np.sin(np.pi * x / 3.0) ** 2 * (0.7 + 0.3 * np.sin(np.pi * x / 2.0 + 0.6) ** 2)
        foam = np.sin(np.pi * (x - 0.35) / 3.0) ** 4
        body = fft_filter(rng.standard_normal(n), lo=60, hi=900, circular=True)
        hiss = fft_filter(rng.standard_normal(n), lo=1500, hi=6000, circular=True)
        save("waves", body * swell + hiss * foam * 0.35, 0.5)
    print("sfx done in %.1fs" % (time.time() - t0))


def engine_pulses(f0, n, seed=1, res=((150, 20, 1.0),), circular=True, jitter=0.03, nz=0.15):
    """Firing pulses (rate f0, may vary over time) through exhaust/body resonances."""
    r = np.random.default_rng(seed)
    f0 = np.broadcast_to(np.asarray(f0, dtype=float), (n,))
    cyc = np.cumsum(f0) / SR
    imp = np.zeros(n)
    k = 0
    while True:
        tgt = k + 0.5 + r.normal(0, jitter)
        i = np.searchsorted(cyc, tgt)
        if i >= n:
            break
        imp[i] += 1.0 + r.normal(0, 0.12) - (0.18 if k % 2 else 0.0)
        k += 1
    L = ns(0.12); tt = np.arange(L) / SR
    ir = np.zeros(L)
    for f, damp, a in res:
        ir += a * np.exp(-tt * damp) * np.sin(2 * np.pi * f * tt)
    y = circ_conv(imp, np.concatenate([ir, np.zeros(max(0, n - L))])) if circular else lin_conv(imp, ir)[:n]
    # combustion roar: noise shaped by the pulse envelope
    env = circ_conv(imp, np.concatenate([np.exp(-tt * 60), np.zeros(max(0, n - L))])) if circular else lin_conv(imp, np.exp(-tt * 60))[:n]
    z = fft_filter(r.standard_normal(n), lo=150, hi=2500, circular=circular)
    y = y / max(np.abs(y).max(), 1e-9) + z * env / max(env.max(), 1e-9) * nz * 3
    return np.tanh(1.4 * y)


def engine_loop(f0, dur, seed, res, nz, whine):
    n = ns(dur)
    cycles_n = round(f0 * dur); f0 = cycles_n / dur
    r = np.random.default_rng(seed)
    x = np.arange(n) / SR
    wob = 1 + 0.012 * np.sin(2 * np.pi * x / dur * 2) + 0.006 * np.sin(2 * np.pi * x / dur * 5 + 1)
    fcurve = loop_freq(f0 * wob)
    y = engine_pulses(fcurve, n, seed=seed, res=res, circular=True, nz=nz)
    if whine > 0:
        y += np.sin(2 * np.pi * cycles(loop_freq(fcurve * 6), n)) * whine
    y = fft_filter(y, lo=35, hi=9000, circular=True)
    return y


# ---------------------------------------------------------------- crowd
def crowd(d, seed=1, swell=0.3, decay=0.5, voices=26, claps=2600):
    r = np.random.default_rng(seed)
    n = ns(d); x = np.arange(n) / SR
    env = np.clip(x / swell, 0, 1) ** 0.7 * np.exp(-np.maximum(x - swell - 0.3, 0) * decay)
    y = np.zeros(n)
    # cheering voices: rising saw "yeahs" through an "ah" vowel
    for v in range(voices):
        at = r.uniform(0, swell + 0.5); L = min(n - ns(at), ns(r.uniform(0.6, 1.6)))
        if L <= 100: continue
        tt = np.arange(L) / SR
        f0 = r.uniform(170, 420) * (1 + 0.25 * (1 - np.exp(-tt * 6))) * (1 + 0.02 * np.sin(2 * np.pi * r.uniform(4, 6) * tt))
        s = osc(f0, L, "saw", bright=10)
        s = fft_filter(s, peaks=((r.uniform(650, 900), 6, 3), (r.uniform(1100, 1400), 4, 4)), lo=250, hi=3500)
        s *= np.sin(np.pi * tt / (L / SR)) ** 0.6 * r.uniform(0.3, 1)
        i = ns(at); y[i:i + L] += s
    y /= max(np.abs(y).max(), 1e-9)
    # applause: many short claps
    imp = np.zeros(n)
    times = r.uniform(0, d, claps)
    keep = r.uniform(0, 1, claps) < env[np.minimum((times * SR).astype(int), n - 1)]
    for tm in times[keep]:
        imp[min(n - 1, int(tm * SR))] += r.uniform(0.3, 1.0) * (1 if r.random() > 0.5 else -1)
    kern = fft_filter(r.uniform(-1, 1, ns(0.012)), lo=900, hi=6000) * np.exp(-np.arange(ns(0.012)) / SR * 350)
    ap = lin_conv(imp, kern)[:n]
    ap /= max(np.abs(ap).max(), 1e-9)
    bed = fft_filter(r.standard_normal(n), lo=300, hi=2500) * 0.25
    out = (y * 0.55 + ap * 0.6 + bed) * env
    return out / max(np.abs(out).max(), 1e-9)


def final_lap_sting():
    d = 2.4; x = T(d); y = np.zeros(len(x))
    # snare roll crescendo into three rising brass stabs and a held chord
    for k in range(14):
        at = k * 0.03; i = ns(at); s = drum("snare", k % 3) * (0.15 + 0.5 * k / 13)
        y[i:i + len(s)] += s[:len(y) - i]
    stabs = [((58, 62, 65, 70), 0.42, 0.14), ((60, 64, 67, 72), 0.62, 0.14), ((62, 66, 69, 74, 78), 0.82, 1.2)]
    for notes, at, dd in stabs:
        for m in notes:
            s = brass(mtof(m), dd, 6, 1.0) * 0.35; i = ns(at); y[i:i + len(s)] += s[:len(y) - i]
        s = drum("kick") * 0.8; i = ns(at); y[i:i + len(s)] += s[:len(y) - i]
        s = drum("crash", 1) * (0.25 if dd > 1 else 0.0); y[i:i + len(s)] += s[:len(y) - i]
    for k, m in enumerate((86, 90, 93, 98)):
        s = bell(mtof(m), 0.9, 5) * 0.12; i = ns(0.86 + k * 0.06); y[i:i + len(s)] += s[:len(y) - i]
    st = reverb(y, IR_HALL, 0.22)
    return fades((st[:, 0] + st[:, 1]) * 0.5, 0.001, 0.4)


def finish_fanfare():
    d = 4.2; x = T(d); y = np.zeros(len(x))
    run = [(67, 0.0), (71, 0.1), (74, 0.2), (79, 0.3)]
    for m, at in run:
        for mm in (m, m - 12):
            s = brass(mtof(mm), 0.13, 6) * 0.3; i = ns(at); y[i:i + len(s)] += s[:len(y) - i]
    for m in (55, 67, 71, 74, 79, 83):
        s = brass(mtof(m), 1.9, 5) * 0.22 * adsr(ns(1.9), 0.01, 0.2, 0.9, 0.9); i = ns(0.42); y[i:i + len(s)] += s[:len(y) - i]
    for k, m in enumerate((91, 95, 98, 103, 98, 103, 107)):
        s = bell(mtof(m), 0.6, 6) * 0.12; i = ns(0.46 + k * 0.08); y[i:i + len(s)] += s[:len(y) - i]
    for at, g in ((0.42, 1.0), (0.0, 0.5)):
        s = drum("kick") * g; i = ns(at); y[i:i + len(s)] += s[:len(y) - i]
    s = drum("crash") * 0.4; i = ns(0.42); y[i:i + len(s)] += s[:len(y) - i]
    for k in range(6):  # timpani-like rolls
        s = drum("tom", 3) * 0.25; i = ns(0.42 + k * 0.045); y[i:i + len(s)] += s[:len(y) - i]
    y += crowd(d, seed=5, swell=0.6, decay=0.45) * 0.45 * np.clip((x - 0.3) / 0.3, 0, 1)
    st = reverb(y, IR_HALL, 0.2)
    return fades((st[:, 0] + st[:, 1]) * 0.5, 0.001, 0.8)


# ======================================================================== music
MAJ7, MIN7, DOM7, MAJ, MIN, SUS4, ADD9 = [0, 4, 7, 11], [0, 3, 7, 10], [0, 4, 7, 10], [0, 4, 7], [0, 3, 7], [0, 5, 7], [0, 4, 7, 14]


class Song:
    BUSES = ("drums", "perc", "bass", "keys", "pad", "lead", "lead2", "arp", "fx")

    def __init__(self, bpm, bars):
        self.beat = 60.0 / bpm; self.bars = bars
        self.n = ns(self.beat * 4 * bars)
        self.bus = {k: np.zeros((self.n, 2)) for k in self.BUSES}
        self.kicks = []
        self.r = np.random.default_rng(42)

    def put(self, bus, sig, at, p=0.0, gain=1.0, human=0.0):
        if human:
            at += self.r.normal(0, human)
        if sig.ndim == 1:
            sig = pan(sig, p)
        sig = sig * gain
        y = self.bus[bus]; i = ns(at) % self.n; k = 0
        while k < len(sig):
            seg = min(len(sig) - k, self.n - i); y[i:i + seg] += sig[k:k + seg]; k += seg; i = 0

    def t8(self, bar, e8): return (bar * 8 + e8) * self.beat / 2
    def t16(self, bar, e16): return (bar * 16 + e16) * self.beat / 4

    def hit(self, name, at, gain=1.0, p=0.0, var=None):
        v = var if var is not None else int(self.r.integers(0, 3))
        self.put("drums" if name in ("kick", "snare", "clap", "tom", "crash") else "perc", drum(name, v), at, p, gain * self.r.uniform(0.9, 1.0), human=0.002)
        if name == "kick":
            self.kicks.append(at)

    def sidechain(self, depth, rel=0.1):
        env = np.ones(self.n); L = ns(0.3)
        curve = 1 - depth * np.exp(-np.arange(L) / (rel * SR)) * np.clip(np.arange(L) / ns(0.004), 0, 1)
        for at in self.kicks:
            i = ns(at) % self.n; idx = (i + np.arange(L)) % self.n
            env[idx] = np.minimum(env[idx], curve)
        return env[:, None]

    def line(self, notes, voice, bus, gain=1.0, p=0.0, glide=0.03, vib=0.006):
        """Monophonic legato line. notes: (start_s, dur_s, midi). voice(fcurve, n) -> signal."""
        if not notes:
            return
        n = self.n
        notes = sorted(notes)
        f = np.zeros(n); amp = np.zeros(n)
        prev_f = mtof(notes[0][2])
        for k, (st, dd, m) in enumerate(notes):
            i0 = ns(st); i1 = min(n, ns(st + dd)); tgt = float(mtof(m))
            L = i1 - i0
            if L <= 0: continue
            tt = np.arange(L) / SR
            legato = k > 0 and (st - (notes[k - 1][0] + notes[k - 1][1])) < 0.02
            g = (prev_f + (tgt - prev_f) * np.clip(tt / glide, 0, 1)) if legato else np.full(L, tgt)
            v = 1 + vib * np.sin(2 * np.pi * 5.4 * tt) * np.clip((tt - 0.16) / 0.2, 0, 1)
            f[i0:i1] = g * v
            e = np.ones(L) * 0.85 + 0.15 * np.exp(-tt * 8)
            if not legato:
                e *= np.clip(tt / 0.006, 0, 1)
            amp[i0:i1] = np.maximum(amp[i0:i1], e)
            # release tail into the gap after the note
            rl = ns(0.07); j1 = min(n, i1 + rl)
            amp[i1:j1] = np.maximum(amp[i1:j1], e[-1] * np.linspace(1, 0, j1 - i1))
            f[i1:j1] = np.where(f[i1:j1] == 0, f[i1 - 1], f[i1:j1])
            prev_f = tgt
        f[f == 0] = 440.0
        sig = voice(f, n) * amp
        self.put(bus, sig, 0.0, p, gain)


def lead_soft(f, n):
    return osc(f, n, "pulse", bright=4, width=0.32) * 0.55 + sine(f, n) * 0.6 + osc(f * 2, n, "tri") * 0.08


def lead_bright(f, n):
    y = sum(osc(f * det, n, "saw", bright=9, ph0=k * 0.2) for k, det in enumerate((0.995, 1.0, 1.005))) / 3
    return y * 0.7 + osc(f, n, "pulse", bright=6, width=0.25) * 0.35


def lead_whistle(f, n):
    y = sine(f, n) + 0.15 * sine(f * 2, n) + 0.05 * sine(f * 3, n)
    return y + fft_filter(rng.standard_normal(n), lo=1500, hi=6000) * 0.03


def ping_pong(sig, s, amt=0.3, fb=0.4):
    """Stereo dotted-8th / quarter ping-pong echo (circular)."""
    dl = ns(s.beat * 0.75); out = sig.copy()
    g = amt
    for k in range(1, 4):
        sh = np.roll(sig, dl * k, axis=0)
        if k % 2 == 1:
            out[:, 0] += sh[:, 0] * g * 0.3; out[:, 1] += sh[:, 0] * g + sh[:, 1] * g * 0.3
        else:
            out[:, 0] += sh[:, 1] * g + sh[:, 0] * g * 0.3; out[:, 1] += sh[:, 1] * g * 0.3
        g *= fb
    return out


def mixdown(s, levels, name, sends, duck=None, rms_target=0.16):
    y = np.zeros((s.n, 2)); rv = np.zeros((s.n, 2))
    for k, g in levels.items():
        b = s.bus[k] * g
        if duck is not None and k in duck:
            b = b * duck[k]
        y += b
        rv += b * sends.get(k, 0.0)
    y += reverb(rv, IR_HALL, 1.0, circular=True) - rv
    y = fft_filter(y, lo=28, hi=17000, circular=True)
    y -= y.mean(axis=0)
    y /= np.abs(y).max()
    y = comp(y, thr=0.45, ratio=2.5, att=0.005, rel=0.15, circular=True)
    rms = np.sqrt(np.mean(y ** 2))
    y *= rms_target / rms
    y = softclip(y, 0.7)
    save(name, y, None if np.abs(y).max() < 0.94 else 0.94)
    print("     rms %.3f peak %.3f" % (np.sqrt(np.mean(y ** 2)), np.abs(y).max()))


def chord_notes(key, root, iv, lo, hi):
    out = []
    for i in iv:
        m = key + root + i
        while m >= hi: m -= 12
        while m < lo: m += 12
        out.append(m)
    return sorted(set(out))


# ---------------------------------------------------------------- title theme
def title_theme():
    t0 = time.time()
    KEY = 65  # F
    # 20 bars: intro 4, verse 8, chorus 8 (then back to the intro)
    CH = [(0, MAJ7), (5, MAJ7), (0, MAJ7), (7, SUS4),
          (0, MAJ7), (4, MIN7), (5, MAJ7), (7, MAJ), (9, MIN7), (4, MIN7), (2, MIN7), (7, DOM7),
          (5, MAJ7), (7, MAJ), (4, MIN7), (9, MIN7), (2, MIN7), (7, MAJ), (0, ADD9), (0, MAJ)]
    verse = [
        [(0, 1, 7), (1, 1, 9), (2, 2, 12), (4, 1, 11), (5, 1, 12), (6, 2, 14)],
        [(0, 3, 16), (3, 1, 14), (4, 2, 12), (6, 2, 11)],
        [(0, 1, 9), (1, 1, 12), (2, 2, 14), (4, 1, 12), (5, 1, 14), (6, 2, 17)],
        [(0, 4, 16), (4, 2, 14), (6, 2, 11)],
        [(0, 1, 12), (1, 1, 14), (2, 2, 16), (4, 1, 14), (5, 1, 16), (6, 2, 19)],
        [(0, 3, 19), (3, 1, 16), (4, 2, 14), (6, 2, 11)],
        [(0, 2, 14), (2, 1, 12), (3, 1, 14), (4, 2, 17), (6, 2, 14)],
        [(0, 3, 16), (3, 1, 14), (4, 4, 11)],
    ]
    chorus = [
        [(0, 2, 17), (2, 2, 16), (4, 3, 14), (7, 1, 12)],
        [(0, 2, 16), (2, 2, 14), (4, 4, 19)],
        [(0, 2, 19), (2, 2, 16), (4, 3, 14), (7, 1, 16)],
        [(0, 6, 21), (6, 1, 19), (7, 1, 17)],
        [(0, 2, 17), (2, 2, 14), (4, 3, 12), (7, 1, 14)],
        [(0, 2, 16), (2, 1, 14), (3, 1, 16), (4, 4, 19)],
        [(0, 1, 24), (1, 1, 21), (2, 2, 19), (4, 2, 16), (6, 2, 19)],
        [(0, 4, 24), (4, 1, 21), (5, 1, 19), (6, 1, 16), (7, 1, 14)],
    ]
    BARS = 20
    s = Song(112, BARS); b8 = s.beat / 2
    lead_notes = []; harm_notes = []
    for bar in range(BARS):
        r, iv = CH[bar]
        intro = bar < 4; vs = 4 <= bar < 12; ch = bar >= 12
        # ---- drums
        if intro:
            s.hit("kick", s.t8(bar, 0), 0.6)
            if bar >= 2:
                s.hit("kick", s.t8(bar, 4), 0.5)
            for e in range(8):
                s.hit("shaker", s.t8(bar, e), 0.35 if e % 2 else 0.2, 0.3)
            if bar == 3:
                for k, e16 in enumerate(range(8, 16)):
                    s.hit("snare", s.t16(bar, e16), 0.18 + 0.05 * k)
        else:
            for e in (0, 3, 4) if (vs or bar % 2 == 0) else (0, 3, 4, 7):
                s.hit("kick", s.t8(bar, e), 0.95 if e % 4 == 0 else 0.7)
            for e in (2, 6):
                s.hit("snare", s.t8(bar, e), 0.6)
                s.hit("clap", s.t8(bar, e), 0.4 if ch else 0.25, -0.1)
            for e in range(8):
                s.hit("hat", s.t8(bar, e), 0.4 if e % 2 else 0.28, 0.35)
            for e16 in range(16):
                if ch:
                    s.hit("tamb", s.t16(bar, e16), 0.22 if e16 % 4 == 2 else 0.1, -0.45)
                elif e16 % 2 == 1:
                    s.hit("shaker", s.t16(bar, e16), 0.18, -0.4)
            if ch and bar % 2 == 1:
                s.hit("ohat", s.t8(bar, 7), 0.3, 0.35)
            if bar in (4, 12, 16):
                s.hit("crash", s.t8(bar, 0), 0.5 if bar != 16 else 0.35, 0.4)
            if bar == 11 or bar == 19:
                for k, e16 in enumerate((10, 11, 12, 13, 14, 15)):
                    s.hit("tom", s.t16(bar, e16), 0.55, -0.5 + k * 0.2, var=k // 2)
        # ---- bass
        root = KEY - 24 + r
        if intro:
            pat = [(0, 3, 0), (3, 1, 12), (4, 4, 0)]
        else:
            pat = [(0, 1, 0), (1, 1, 12), (2, 1, 0), (3, 1, 7), (4, 1, 0), (5, 1, 12), (6, 1, 10 if iv is DOM7 else 7), (7, 1, 12)]
            if bar % 4 == 3:
                pat = [(0, 2, 0), (2, 1, 12), (3, 1, 0), (4, 1, 7), (5, 1, 9), (6, 1, 11), (7, 1, 12)]
        for st, ln, off in pat:
            d = ln * b8 * 0.85
            s.put("bass", sbass(mtof(root + off), d, 1.3, 2.5, (10, 0.05), 0.9), s.t8(bar, st), 0.0, human=0.002)
        # ---- e-piano comping (stereo tremolo)
        vo = chord_notes(KEY - 12, r, iv, 57, 72)
        comp_rhythm = [(0, 3), (3, 3), (6, 2)] if not intro else [(0, 8)]
        for st, ln in comp_rhythm:
            for k, m in enumerate(vo):
                sig = epiano(mtof(m), ln * b8 * 0.95, 0.65 if st else 0.8)
                tt = np.arange(len(sig)) / SR
                trem = 0.5 + 0.5 * np.sin(2 * np.pi * 3.2 * (tt + s.t8(bar, st)))
                st_sig = np.stack([sig * (0.6 + 0.4 * trem), sig * (1.0 - 0.4 * trem)], axis=1)
                s.put("keys", st_sig, s.t8(bar, st) + k * 0.006, gain=0.5, human=0.002)
        # ---- pad (verse soft, chorus wide)
        if not intro or bar >= 2:
            for m in chord_notes(KEY, r, iv[:3], 60, 76):
                s.put("pad", pad(mtof(m), s.beat * 4 + 0.3, 2.5 if vs else 3.5), s.t8(bar, 0), gain=0.6 if ch else 0.35)
        # ---- mallet arpeggio
        tones = chord_notes(KEY + 12, r, iv, 72, 90)
        if intro or ch:
            order = [0, 1, 2, 3, 2, 1, 2, 3] if intro else [0, 2, 1, 3, 0, 2, 3, 1]
            for e in range(8):
                m = tones[order[e] % len(tones)]
                s.put("arp", mallet(mtof(m), 0.5, 8, 0.7), s.t8(bar, e), p=-0.5 if e % 2 else 0.5, gain=0.5 if intro else 0.3, human=0.002)
        # ---- lead melody
        mel = verse[bar - 4] if vs else (chorus[bar - 12] if ch else [])
        for st, ln, semi in mel:
            lead_notes.append((s.t8(bar, st), ln * b8 * 0.94, KEY + semi))
            if ch and ln >= 2:
                cands = [c for c in chord_notes(KEY, r, iv, KEY, KEY + 24) if c < KEY + semi - 2]
                if cands:
                    harm_notes.append((s.t8(bar, st), ln * b8 * 0.9, max(cands)))
            if ch:  # glock doubling
                s.put("arp", bell(mtof(KEY + semi + 12), 0.6, 5) * 0.4, s.t8(bar, st), p=0.25)
    s.line(lead_notes, lead_soft, "lead", 0.9, 0.0)
    s.line(harm_notes, lead_whistle, "lead2", 0.5, -0.3, vib=0.004)
    s.bus["lead"] = ping_pong(s.bus["lead"], s, 0.28, 0.45)
    s.bus["arp"] = ping_pong(s.bus["arp"], s, 0.2, 0.3)
    sc = s.sidechain(0.35, 0.12)
    mixdown(s, {"drums": 0.55, "perc": 0.4, "bass": 0.5, "keys": 0.32, "pad": 0.16, "lead": 0.42, "lead2": 0.25, "arp": 0.2},
            "music_title", {"drums": 0.1, "perc": 0.15, "keys": 0.25, "pad": 0.35, "lead": 0.3, "lead2": 0.35, "arp": 0.4},
            duck={"pad": sc, "keys": s.sidechain(0.15, 0.1), "bass": s.sidechain(0.25, 0.06)}, rms_target=0.15)
    print("title theme in %.1fs" % (time.time() - t0))


# ---------------------------------------------------------------- race theme
def race_theme(name, bpm, key, final=False):
    t0 = time.time()
    KEY = key
    # 28 bars: intro 4, riff 8, melody 8, bridge 8
    CH = [(0, MAJ), (10, MAJ), (5, MAJ), (7, MAJ),
          (0, MAJ), (10, MAJ), (5, MAJ), (0, MAJ), (0, MAJ), (10, MAJ), (5, MAJ), (7, MAJ),
          (9, MIN), (5, MAJ), (0, MAJ), (7, MAJ), (9, MIN), (5, MAJ), (0, MAJ), (7, SUS4),
          (2, MIN), (7, MAJ), (4, MIN), (9, MIN), (5, MAJ), (7, MAJ), (8, MAJ), (10, MAJ)]
    riff = [
        [(0, 1, 12), (1, 1, 12), (3, 1, 12), (4, 1, 16), (5, 1, 19), (6, 2, 17)],
        [(0, 2, 14), (2, 1, 12), (3, 1, 10), (5, 1, 7), (6, 1, 5), (7, 1, 7)],
        [(0, 2, 21), (2, 1, 19), (3, 1, 17), (5, 1, 21), (6, 2, 24)],
        [(0, 4, 24), (4, 1, 23), (5, 1, 21), (6, 1, 19), (7, 1, 16)],
        [(0, 1, 12), (1, 1, 12), (3, 1, 12), (4, 1, 16), (5, 1, 19), (6, 2, 17)],
        [(0, 2, 14), (2, 1, 12), (3, 1, 10), (5, 1, 7), (6, 1, 5), (7, 1, 7)],
        [(0, 2, 21), (2, 1, 19), (3, 1, 17), (5, 1, 21), (6, 2, 24)],
        [(0, 1, 19), (1, 1, 19), (2, 1, 23), (3, 1, 26), (4, 4, 31)],
    ]
    melody = [
        [(0, 3, 16), (3, 3, 21), (6, 2, 19)],
        [(0, 3, 17), (3, 3, 21), (6, 2, 24)],
        [(0, 3, 23), (3, 3, 21), (6, 1, 19), (7, 1, 16)],
        [(0, 6, 19), (6, 1, 21), (7, 1, 23)],
        [(0, 3, 24), (3, 3, 21), (6, 2, 28)],
        [(0, 3, 26), (3, 3, 24), (6, 2, 21)],
        [(0, 2, 24), (2, 2, 28), (4, 2, 31), (6, 2, 28)],
        [(0, 4, 26), (4, 2, 23), (6, 2, 19)],
    ]
    bridge = [
        [(0, 4, 26), (4, 2, 24), (6, 2, 21)],
        [(0, 4, 23), (4, 4, 19)],
        [(0, 4, 28), (4, 2, 26), (6, 2, 23)],
        [(0, 6, 21), (6, 2, 24)],
        [(0, 3, 29), (3, 3, 28), (6, 2, 26)],
        [(0, 3, 26), (3, 3, 28), (6, 2, 31)],
        [(0, 3, 24), (3, 3, 27), (6, 2, 32)],
        [(0, 2, 26), (2, 2, 29), (4, 4, 34)],
    ]
    BARS = 28
    s = Song(bpm, BARS); b8 = s.beat / 2
    lead_notes = []; riff_notes = []; harm = []
    for bar in range(BARS):
        r, iv = CH[bar]
        intro = bar < 4; rf = 4 <= bar < 12; ml = 12 <= bar < 20; br = bar >= 20
        half = br and bar < 24
        # ---- drums
        if intro:
            for e in (0, 2, 4, 6):
                s.hit("kick", s.t8(bar, e), 0.9)
            for e in range(8):
                s.hit("hat", s.t8(bar, e), 0.25 + 0.1 * (e % 2) + 0.05 * bar, 0.35)
            if bar >= 2:
                for e in (2, 6):
                    s.hit("snare", s.t8(bar, e), 0.55)
            if bar == 3:
                for k, e16 in enumerate(range(8, 16)):
                    s.hit("snare", s.t16(bar, e16), 0.25 + 0.06 * k)
        elif half:
            s.hit("kick", s.t8(bar, 0), 1.0); s.hit("kick", s.t8(bar, 3), 0.7)
            s.hit("snare", s.t8(bar, 4), 0.75); s.hit("clap", s.t8(bar, 4), 0.4)
            for e in range(8):
                s.hit("ride" if e % 2 == 0 else "hat", s.t8(bar, e), 0.22 if e % 2 == 0 else 0.2, 0.4)
        else:
            kp = (0, 3, 4, 6) if rf else (0, 2, 4, 6)
            if final:
                kp = (0, 2, 3, 4, 6)
            for e in kp:
                s.hit("kick", s.t8(bar, e), 1.0 if e % 4 == 0 else 0.8)
            for e in (2, 6):
                s.hit("snare", s.t8(bar, e), 0.75)
                s.hit("clap", s.t8(bar, e), 0.35, 0.1)
            for e16 in range(16):
                if e16 % 4 == 2:
                    s.hit("ohat", s.t16(bar, e16), 0.3, 0.35)
                elif e16 % 2 == 0 or final or ml:
                    s.hit("hat", s.t16(bar, e16), 0.32 if e16 % 2 == 0 else 0.17, 0.35)
            if ml or final:
                for e16 in range(1, 16, 2):
                    s.hit("tamb", s.t16(bar, e16), 0.12, -0.45)
        if bar % 8 == 4 or bar == 0:
            s.hit("crash", s.t8(bar, 0), 0.55, -0.35)
        if bar in (11, 19):
            for k, e16 in enumerate(range(8, 16)):
                s.hit("tom", s.t16(bar, e16), 0.6, -0.5 + k * 0.14, var=k // 2)
        if bar == 27:
            for k, e16 in enumerate(range(0, 16)):
                s.hit("snare", s.t16(bar, e16), 0.2 + 0.035 * k)
        # risers before big sections
        if bar in (3, 11, 27):
            L = s.beat * 4; tt = np.arange(ns(L)) / SR
            rise = sweep(rng.standard_normal(len(tt)), 400 + 7000 * (tt / L) ** 2, "bp", q=1.0) * (tt / L) ** 2
            s.put("fx", np.stack([rise, np.roll(rise, 300)], axis=1), s.t8(bar, 0), gain=0.35)
        # ---- bass
        root = KEY - 24 + r
        if half:
            bp = [(0, 3, 0), (3, 1, 0), (4, 2, 12), (6, 2, 7)]
        elif ml or br:
            bp = [(e, 1, (0, 0, 12, 0, 7, 0, 12, 7)[e]) for e in range(8)]
        else:
            bp = [(e, 1, (0, 12, 0, 12, 0, 12, 10 if r == 0 else 7, 12)[e]) for e in range(8)]
        for st, ln, off in bp:
            d = ln * b8 * 0.82
            s.put("bass", sbass(mtof(root + off), d, 2.0, 3.5, (18, 0.05), 0.75), s.t8(bar, st), human=0.0015)
        # ---- keys: offbeat stabs / big chords
        vo = chord_notes(KEY, r, iv, 60, 76)
        if intro or rf:
            for st in ((0, 3) if intro else (0, 3, 6)):
                for k, m in enumerate(vo):
                    s.put("keys", brass(mtof(m), b8 * 1.6, 5, 0.9), s.t8(bar, st), p=(-0.4, 0.0, 0.4)[k % 3], gain=0.35)
        else:
            for st in (1, 3, 5, 7):
                for k, m in enumerate(vo):
                    s.put("keys", epiano(mtof(m + 12), b8 * 0.7, 0.9), s.t8(bar, st), p=(-0.3, 0.3, 0.0)[k % 3], gain=0.45, human=0.002)
        # ---- pad
        if ml or br or bar >= 2:
            for m in chord_notes(KEY, r, iv, 57, 74):
                s.put("pad", pad(mtof(m), s.beat * 4 + 0.25, 4.0), s.t8(bar, 0), gain=0.8 if half else 0.4)
        # ---- arp
        if ml or final or bar >= 24:
            tones = chord_notes(KEY + 12, r, iv, 74, 92) + [chord_notes(KEY + 24, r, iv, 86, 100)[0]]
            order = [0, 1, 2, 3, 2, 1, 2, 3]
            for e16 in range(16):
                m = tones[order[(e16 + bar) % 8] % len(tones)]
                s.put("arp", pluck(mtof(m), s.beat / 4 * 0.9, "square", 3.5, 16), s.t16(bar, e16), p=0.45 if e16 % 2 else -0.45, gain=0.3)
        # ---- riff / lead
        if rf:
            for st, ln, semi in riff[bar - 4]:
                riff_notes.append((s.t8(bar, st), ln * b8 * 0.8, KEY + semi))
        elif ml:
            for st, ln, semi in melody[bar - 12]:
                lead_notes.append((s.t8(bar, st), ln * b8 * 0.94, KEY + semi))
                if bar >= 16 and ln >= 2:
                    cands = [c for c in chord_notes(KEY, r, iv, KEY + 6, KEY + 30) if c < KEY + semi - 2]
                    if cands:
                        harm.append((s.t8(bar, st), ln * b8 * 0.9, max(cands)))
        elif br:
            for st, ln, semi in bridge[bar - 20]:
                lead_notes.append((s.t8(bar, st), ln * b8 * 0.94, KEY + semi))
                s.put("arp", bell(mtof(KEY + semi + 12), 0.7, 4.5) * 0.4, s.t8(bar, st), p=-0.2)
    # the riff: punchy brass stack, doubled an octave down
    for st, dd, m in riff_notes:
        s.put("lead2", brass(mtof(m), dd, 7, 1.0), st, p=-0.15, gain=0.6)
        s.put("lead2", brass(mtof(m - 12), dd, 5, 0.8), st, p=0.15, gain=0.45)
    s.line(lead_notes, lead_bright, "lead", 0.85, 0.0, glide=0.025)
    s.line(harm, lead_soft, "lead", 0.35, 0.35, vib=0.004)
    s.bus["lead"] = ping_pong(s.bus["lead"], s, 0.25, 0.4)
    s.bus["arp"] = ping_pong(s.bus["arp"], s, 0.18, 0.3)
    sc = s.sidechain(0.5, 0.09)
    mixdown(s, {"drums": 0.6, "perc": 0.42, "bass": 0.55, "keys": 0.3, "pad": 0.14, "lead": 0.38, "lead2": 0.34, "arp": 0.18, "fx": 0.25},
            name, {"drums": 0.08, "perc": 0.12, "keys": 0.2, "pad": 0.3, "lead": 0.25, "lead2": 0.18, "arp": 0.3, "fx": 0.3},
            duck={"pad": sc, "keys": s.sidechain(0.3, 0.08), "bass": s.sidechain(0.35, 0.05), "arp": s.sidechain(0.2, 0.08)},
            rms_target=0.17)
    print("%s in %.1fs" % (name, time.time() - t0))


# ---------------------------------------------------------------- results loop
def results_theme():
    t0 = time.time()
    KEY = 70  # Bb, relaxed and proud
    CH = [(0, MAJ7), (9, MIN7), (5, MAJ7), (7, SUS4), (0, MAJ7), (4, MIN7), (5, MAJ7), (7, DOM7)]
    mel = [
        [(0, 3, 12), (3, 1, 14), (4, 4, 16)],
        [(0, 2, 19), (2, 2, 16), (4, 4, 12)],
        [(0, 3, 9), (3, 1, 12), (4, 2, 14), (6, 2, 17)],
        [(0, 8, 14)],
        [(0, 3, 12), (3, 1, 14), (4, 4, 16)],
        [(0, 2, 19), (2, 2, 23), (4, 4, 21)],
        [(0, 2, 17), (2, 2, 16), (4, 2, 14), (6, 2, 12)],
        [(0, 6, 14), (6, 2, 11)],
    ]
    BARS = 8
    s = Song(96, BARS); b8 = s.beat / 2
    notes = []
    for bar in range(BARS):
        r, iv = CH[bar]
        for e in (0, 3, 4):
            s.hit("kick", s.t8(bar, e), 0.7 if e != 3 else 0.45)
        for e in (2, 6):
            s.hit("rim", s.t8(bar, e), 0.45, 0.2)
            s.hit("clap", s.t8(bar, e), 0.25, -0.1)
        for e16 in range(16):
            s.hit("shaker", s.t16(bar, e16), 0.22 if e16 % 2 else 0.12, -0.35)
        if bar == 0:
            s.hit("crash", 0.0, 0.25, 0.3)
        root = KEY - 24 + r
        for st, ln, off in ((0, 3, 0), (3, 1, 12), (4, 2, 7), (6, 1, 12), (7, 1, 10 if iv is DOM7 else 7)):
            s.put("bass", sbass(mtof(root + off), ln * b8 * 0.85, 1.1, 2.0, (6, 0.06), 1.0), s.t8(bar, st))
        for st, ln in ((0, 3), (3, 5)):
            for k, m in enumerate(chord_notes(KEY - 12, r, iv, 58, 74)):
                sig = epiano(mtof(m), ln * b8, 0.6)
                tt = np.arange(len(sig)) / SR
                trem = 0.5 + 0.5 * np.sin(2 * np.pi * 2.6 * (tt + s.t8(bar, st)))
                s.put("keys", np.stack([sig * (0.6 + 0.4 * trem), sig * (1.0 - 0.4 * trem)], axis=1), s.t8(bar, st) + k * 0.008, gain=0.5)
        for m in chord_notes(KEY, r, iv[:3], 62, 77):
            s.put("pad", pad(mtof(m), s.beat * 4 + 0.3, 2.2), s.t8(bar, 0), gain=0.4)
        for st, ln, semi in mel[bar]:
            notes.append((s.t8(bar, st), ln * b8 * 0.94, KEY + semi - 12))
            s.put("arp", mallet(mtof(KEY + semi + 12), 0.6, 6, 0.6), s.t8(bar, st), p=0.3, gain=0.25)
    s.line(notes, lead_whistle, "lead", 0.8, 0.0, glide=0.04, vib=0.007)
    s.bus["lead"] = ping_pong(s.bus["lead"], s, 0.25, 0.4)
    mixdown(s, {"drums": 0.5, "perc": 0.35, "bass": 0.5, "keys": 0.35, "pad": 0.18, "lead": 0.42, "arp": 0.2},
            "music_results", {"drums": 0.1, "perc": 0.15, "keys": 0.3, "pad": 0.4, "lead": 0.35, "arp": 0.4},
            duck={"pad": s.sidechain(0.3, 0.12), "bass": s.sidechain(0.2, 0.06)}, rms_target=0.13)
    print("results theme in %.1fs" % (time.time() - t0))


if __name__ == "__main__":
    sfx()
    if want("music_title"):
        title_theme()
    if want("music_race"):
        race_theme("music_race", 156, 57)
    if want("music_race_final"):
        race_theme("music_race_final", 170, 59, final=True)
    if want("music_results"):
        results_theme()
    print("audio written to", out)
