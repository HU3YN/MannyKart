"""Instruments, drum kit and a small arranger for Starlight Circuit's procedural music.

Voices: FM electric piano, FM bells, Karplus-Strong plucks and guitar, detuned saw pads with
slow filter movement, synth brass, sub and pluck bass, a breathy legato lead; drums built from
transient + body + noise tail with round-robin variations. The Song class places notes with
humanised timing and velocity and renders each bus circularly so loops are seamless.
"""
import numpy as np
from audio_dsp import (SR, ns, T, mtof, fades, stereo, place, pan, lp, hp, eq, sweep,
                       tape, shape_spectrum, resp, undb)

_NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def note(s):
    """'C#4' / 'Bb3' / 'E5' -> midi number (C4 = 60)."""
    s = s.strip()
    v = _NOTE[s[0].upper()]
    i = 1
    while i < len(s) and s[i] in "#b":
        v += 1 if s[i] == "#" else -1
        i += 1
    return v + 12 * (int(s[i:]) + 1)


# ------------------------------------------------------------ wavetables
TBL = 4096
_tables = {}


def _table(shape, nh, roll):
    key = (shape, nh, round(roll, 2))
    if key in _tables:
        return _tables[key]
    k = np.arange(1, nh + 1, dtype=float)
    if shape == "saw":
        a = 1.0 / k
    elif shape == "square":
        a = np.where(k % 2 == 1, 1.0 / k, 0.0)
    elif shape == "tri":
        a = np.where(k % 2 == 1, (1.0 / k ** 2) * np.where(((k - 1) // 2) % 2 == 0, 1, -1), 0.0)
    else:
        a = np.where(k == 1, 1.0, 0.0)
    a = a * np.exp(-(k - 1) / max(roll, 0.01))
    ph = 2 * np.pi * np.arange(TBL) / TBL
    t = np.sin(np.outer(ph, k)) @ a
    t /= max(np.abs(t).max(), 1e-9)
    _tables[key] = t
    return t


def _cyc(f, n, ph0=0.0):
    f = np.broadcast_to(np.asarray(f, dtype=float), (n,))
    return ph0 + np.cumsum(f) / SR


def osc(f, n, shape="saw", bright=12.0, ph0=0.0):
    fa = np.broadcast_to(np.asarray(f, dtype=float), (n,))
    nh = int(np.clip(0.45 * SR / max(float(fa.max()), 1.0), 1, 120))
    c = _cyc(fa, n, ph0) % 1.0
    p = c * TBL
    i = p.astype(np.int64)
    fr = p - i
    t = _table(shape, nh, bright)
    return t[i] * (1 - fr) + t[(i + 1) % TBL] * fr


def env_adsr(n, a=0.005, d=0.1, s=0.7, r=0.1, gate=None):
    """ADSR over n samples; gate = samples the key is held (release starts there)."""
    gate = n if gate is None else min(gate, n)
    t = np.arange(n) / SR
    e = np.where(t < a, t / max(a, 1e-6), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-6)))
    if gate < n:
        g = e[gate - 1] if gate > 0 else 0.0
        tr = (np.arange(n - gate)) / SR
        e[gate:] = g * np.exp(-tr / max(r / 4.6, 1e-6))
    return e


# ------------------------------------------------------------ voices
def epiano(f, dur, vel=0.8, rel=0.35, bright=1.0):
    """FM electric piano (two operator pairs): warm 1:1 body plus a short bell-like tine,
    hammer thump, velocity -> brightness, a slow beating second partial for life."""
    n = ns(dur + rel)
    t = np.arange(n) / SR
    ph = 2 * np.pi * _cyc(f, n)
    idx = (0.35 + 1.6 * vel * bright) * np.exp(-t * (3.0 + 2.0 * (f / 600))) + 0.18
    body = np.sin(ph + idx * np.sin(ph))
    tine_idx = 1.3 * vel * bright * np.exp(-t * 40)
    tine = np.sin(ph * 1.0 + tine_idx * np.sin(ph * 14.0)) - np.sin(ph)
    beat = 0.12 * np.sin(2 * np.pi * _cyc(f * 2.003, n)) * np.exp(-t * 2.2)
    thump = np.sin(2 * np.pi * _cyc(f * 0.5, n)) * np.exp(-t * 60) * 0.25 * vel
    y = body + tine * 0.55 + beat + thump
    dk = 0.9 + f / 900
    e = np.exp(-t * dk) * np.clip(t / 0.0015, 0, 1)
    gi = ns(dur)
    if gi < n:
        e[gi:] *= np.exp(-(t[gi:] - t[gi]) * 14)
    return fades(y * e * (0.45 + 0.55 * vel), 0.0003, 0.02)


def fm_bell(f, dur, vel=0.8, ratio=3.5, idx=2.2, decay=1.6, metal=0.0):
    """Glassy FM bell; metal > 0 adds an inharmonic shimmer partial."""
    n = ns(dur)
    t = np.arange(n) / SR
    ph = 2 * np.pi * _cyc(f, n)
    I = idx * vel * np.exp(-t * 3.5) + 0.25
    y = np.sin(ph + I * np.sin(ph * ratio))
    y += 0.35 * np.sin(ph * 2.0 + 0.6 * np.exp(-t * 6) * np.sin(ph * 1.41)) * np.exp(-t * decay * 1.6)
    if metal:
        y += metal * np.sin(ph * 5.43) * np.exp(-t * decay * 3)
        y += metal * 0.6 * np.sin(ph * 8.12) * np.exp(-t * decay * 4.5)
    e = np.exp(-t * decay) * np.clip(t / 0.001, 0, 1)
    return fades(y * e, 0.0002, 0.05)


def ks(f, dur, vel=0.8, damp=0.5, bright=0.7, pos=0.18, seed=0):
    """Karplus-Strong plucked string, computed one period at a time (vectorised).
    damp 0..1 (1 = palm muted), bright = excitation brightness, pos = pluck position."""
    r = np.random.default_rng(seed)
    n = ns(dur)
    os_ = 2
    P = max(2, int(round(SR * os_ / f - 0.5)))
    exc = r.uniform(-1, 1, P)
    # brightness of the pluck: lowpass the burst
    k = max(1, int(round((1 - bright) * 8)) + 1)
    exc = np.convolve(np.concatenate([exc, exc[:k]]), np.ones(k) / k, mode="valid")[:P]
    # pluck position comb
    d = max(1, int(P * pos))
    exc = exc - np.roll(exc, d) * 0.9
    exc *= vel
    total = n * os_ + P
    y = np.zeros(total)
    y[:P] = exc
    g = 0.9995 - 0.02 * damp - (f / 20000) * 0.5
    a = 0.5 + 0.45 * damp  # stronger averaging = darker, faster HF decay
    s = P
    while s < total:
        e = min(s + P, total)
        prev = y[s - P:e - P]
        prev2 = y[s - P - 1:e - P - 1] if s - P - 1 >= 0 else np.concatenate([[0.0], y[s - P:e - P - 1]])
        y[s:e] = g * ((1 - a) * prev + a * prev2)
        s = e
    y = y[:n * os_]
    # back to SR and correct tuning (period P at os_*SR -> f_real)
    f_real = os_ * SR / (P + a)
    ratio = f / f_real
    src = np.arange(n) * os_ * ratio
    src = src[src < len(y) - 1]
    i = src.astype(np.int64)
    fr = src - i
    out = y[i] * (1 - fr) + y[i + 1] * fr
    out = np.concatenate([out, np.zeros(n - len(out))])
    return fades(out, 0.0002, 0.03)


def guitar(f, dur, vel=0.8, mute=0.0, seed=0, drive=0.0):
    """Clean electric guitar: KS string + pickup/body colour; mute for funky chops."""
    y = ks(f, dur, vel, damp=0.25 + 0.7 * mute, bright=0.75 - 0.25 * mute, pos=0.13, seed=seed)
    if mute:
        t = np.arange(len(y)) / SR
        y *= np.exp(-t * (6 + 40 * mute))
    y = eq(y, lo=90, hi=7000, peaks=((2400, 4, 1.5), (220, 2, 1.0)))
    if drive:
        y = np.tanh(y * (1 + drive * 4)) / np.tanh(1 + drive * 4)
    return y


def supersaw(f, n, voices=7, detune=0.011, bright=10.0, seed=0):
    """Stereo detuned saw stack (spread across the field)."""
    r = np.random.default_rng(seed)
    L = np.zeros(n)
    R = np.zeros(n)
    for k in range(voices):
        x = (k / (voices - 1)) * 2 - 1 if voices > 1 else 0
        det = 1 + detune * x * (0.7 + 0.3 * abs(x))
        v = osc(f * det, n, "saw", bright, r.uniform(0, 1)) * (1.0 if k == voices // 2 else 0.75)
        p = x * 0.85
        L += v * np.cos((p + 1) * np.pi / 4)
        R += v * np.sin((p + 1) * np.pi / 4)
    return np.stack([L, R], axis=1) / np.sqrt(voices)


def pad_chord(freqs, dur, att=1.2, rel=1.5, cut0=600, cut1=2400, seed=0, bright=10.0):
    """Warm detuned-saw pad for one chord: slow attack, filter opens over the chord."""
    n = ns(dur + rel)
    y = np.zeros((n, 2))
    for i, f in enumerate(freqs):
        y += supersaw(f, n, 5, 0.008, bright, seed + i)
    t = np.arange(n) / SR
    cut = cut0 + (cut1 - cut0) * (1 - np.exp(-t / max(dur * 0.6, 0.1)))
    y = sweep(y, cut, "lp", 2)
    e = env_adsr(n, att, 1.0, 0.9, rel, gate=ns(dur))
    return y * e[:, None] / max(1, len(freqs)) ** 0.5


def brass(f, dur, vel=0.8, bright=1.0):
    """Synth brass section voice: detuned saws, brightness swells with the breath."""
    n = ns(dur + 0.25)
    t = np.arange(n) / SR
    gate = ns(dur)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.25) / 0.3, 0, 1)
    y = sum(osc(f * det * vib, n, "saw", 14, k * 0.29) for k, det in enumerate((0.994, 1.0, 1.006))) / 3
    swell = np.clip(t / 0.07, 0, 1) ** 0.7
    cut = (500 + 3200 * vel * bright * swell * (0.75 + 0.25 * np.exp(-t * 3))) * (f / 400) ** 0.3
    y = sweep(y, cut, "lp", 2, reso=2.0)
    e = env_adsr(n, 0.03, 0.25, 0.8, 0.18, gate)
    return fades(y * e, 0.0005, 0.03)


def sub_bass(f, dur, vel=0.8, drive=1.2, rel=0.06):
    n = ns(dur + rel)
    t = np.arange(n) / SR
    y = np.sin(2 * np.pi * _cyc(f * (1 + 0.04 * np.exp(-t * 60)), n))
    y += 0.18 * np.sin(4 * np.pi * _cyc(f, n))
    y = np.tanh(drive * y) / np.tanh(drive)
    e = env_adsr(n, 0.004, 0.3, 0.85, rel, ns(dur))
    return fades(y * e * vel, 0.0003, 0.01)


def pluck_bass(f, dur, vel=0.8, bright=0.6, rel=0.05):
    """Round electric-bass-like tone: filtered saw with a plucked filter envelope + sub."""
    n = ns(dur + rel)
    t = np.arange(n) / SR
    y = osc(f, n, "saw", 20) * 0.6 + np.sin(2 * np.pi * _cyc(f, n)) * 0.6
    cut = f * (2.5 + 14 * bright * vel * np.exp(-t * 14))
    y = sweep(y, np.minimum(cut, 8000), "lp", 2)
    y = np.tanh(1.3 * y)
    e = env_adsr(n, 0.003, 0.4, 0.7, rel, ns(dur))
    return fades(y * e * vel, 0.0003, 0.01)


def lead_line(notes, n, voice="soft", glide=0.035, vib=0.006, seed=0):
    """Monophonic legato line over a whole buffer: notes = [(start_s, dur_s, midi, vel)].
    Pitch glides between tied notes, vibrato fades in on long notes, breath noise on top.
    voice: 'soft' (rounded whistle/flute-like), 'brass' (bright saw lead), 'glass' (sine+FM)."""
    r = np.random.default_rng(seed)
    f = np.zeros(n)
    amp = np.zeros(n)
    vibd = np.zeros(n)
    notes = sorted(notes)
    for k, (st, du, m, v) in enumerate(notes):
        a = ns(st)
        b = min(n, ns(st + du))
        if a >= n:
            continue
        f[a:b] = mtof(m)
        L = b - a
        tt = np.arange(L) / SR
        att = 0.025 if voice != "brass" else 0.04
        e = np.clip(tt / att, 0, 1) * (0.88 + 0.12 * np.exp(-tt * 4))
        rel_n = min(ns(0.05), L)
        e[L - rel_n:] *= np.linspace(1, 0.15, rel_n)
        amp[a:b] = np.maximum(amp[a:b], e * v)
        vibd[a:b] = np.clip((tt - 0.28) / 0.35, 0, 1)
    # fill gaps in frequency so glides start from the previous pitch
    last = 0.0
    idx = np.nonzero(f)[0]
    if len(idx) == 0:
        return np.zeros((n, 2))
    f[:idx[0]] = f[idx[0]]
    for i in range(1, len(f)):
        pass
    # vectorised forward fill
    mask = f > 0
    pos = np.where(mask, np.arange(n), 0)
    np.maximum.accumulate(pos, out=pos)
    f = f[pos]
    # glide: smooth log-frequency
    k = max(1, ns(glide))
    lf = np.log(f)
    ker = np.hanning(2 * k + 1)
    ker /= ker.sum()
    lf = np.convolve(np.concatenate([np.full(k, lf[0]), lf, np.full(k, lf[-1])]), ker, mode="valid")
    t = np.arange(n) / SR
    drift = 1 + 0.0015 * np.sin(2 * np.pi * 0.37 * t + r.uniform(0, 6))
    fr = np.exp(lf) * drift * (1 + vib * vibd * np.sin(2 * np.pi * 5.3 * t))
    ak = ns(0.006)
    amp = np.convolve(amp, np.ones(ak) / ak, mode="same")
    if voice == "soft":
        y = np.sin(2 * np.pi * _cyc(fr, n)) + 0.22 * osc(fr, n, "tri", 6) + 0.08 * osc(fr * 2, n, "sine")
        breath = hp(r.standard_normal(n), 1800) * 0.035
        y = (y + breath) * amp
    elif voice == "glass":
        ph = 2 * np.pi * _cyc(fr, n)
        y = np.sin(ph + (0.5 + 0.9 * amp) * np.sin(ph * 2.0)) * amp
        y += 0.25 * np.sin(ph * 3.0) * amp ** 2
    else:
        y = (osc(fr * 0.997, n, "saw", 10) + osc(fr * 1.003, n, "saw", 10, 0.4)) * 0.5
        y = sweep(y, 900 + 3400 * amp, "lp", 2, reso=1.5) * amp
    return y


# ------------------------------------------------------------ drums
_kit = {}


def drum(name, var=0, vel=1.0):
    """Round-robin drum hits. var picks one of several slightly different strikes."""
    key = (name, var % 4)
    if key not in _kit:
        _kit[key] = _make_drum(name, var % 4)
    y = _kit[key]
    # velocity: quieter hits are also darker
    if vel < 0.95:
        y = y * vel
    return y


def _make_drum(name, var):
    r = np.random.default_rng(1000 + var * 31 + sum(map(ord, name)))
    j = 1 + r.uniform(-0.015, 0.015)
    if name == "kick":
        d = 0.55
        t = T(d)
        f = (46 * j) + 110 * np.exp(-t * 32) + 40 * np.exp(-t * 7)
        body = np.sin(2 * np.pi * _cyc(f, len(t))) * np.exp(-t * 6.0)
        click = hp(r.standard_normal(len(t)), 2500) * np.exp(-t * 900) * 0.45
        knock = np.sin(2 * np.pi * 1100 * t) * np.exp(-t * 180) * 0.15
        y = np.tanh(1.8 * (body + click + knock)) / np.tanh(1.8)
    elif name == "snare":
        d = 0.42
        t = T(d)
        m1 = np.sin(2 * np.pi * _cyc(190 * j * (1 + 0.25 * np.exp(-t * 70)), len(t))) * np.exp(-t * 26)
        m2 = np.sin(2 * np.pi * _cyc(328 * j, len(t)) + 1.1) * np.exp(-t * 34) * 0.5
        wires = eq(r.standard_normal(len(t)), lo=1800, hi=10500, peaks=((4800, 3, 1.2),)) * np.exp(-t * 15)
        trans = hp(r.standard_normal(len(t)), 3000) * np.exp(-t * 500)
        y = np.tanh(1.5 * (m1 * 0.9 + m2 + wires * 0.85 + trans * 0.6))
    elif name == "rim":
        d = 0.12
        t = T(d)
        y = (np.sin(2 * np.pi * 1720 * j * t) * 0.5 + np.sin(2 * np.pi * 470 * j * t)) * np.exp(-t * 70)
        y += hp(r.standard_normal(len(t)), 2000) * np.exp(-t * 400) * 0.4
    elif name == "clap":
        d = 0.4
        t = T(d)
        z = eq(r.standard_normal(len(t)), lo=850, hi=6000, peaks=((1500, 4, 1.0),))
        e = np.zeros(len(t))
        for k, at in enumerate((0.0, 0.009 * j, 0.019, 0.027)):
            i = ns(at)
            e[i:] += np.exp(-(t[i:] - at) * 220) * (0.7 if k < 3 else 1.0)
        e += np.exp(-np.maximum(t - 0.027, 0) * 11) * (t > 0.027) * 0.45
        y = z * e
    elif name in ("hat", "ohat", "ride", "pedal"):
        d = {"hat": 0.09, "ohat": 0.5, "ride": 1.4, "pedal": 0.07}[name]
        t = T(d)
        y = np.zeros(len(t))
        for fr in (205.3, 304.4, 369.6, 522.7, 540.0, 800.0):
            y += np.sign(np.sin(2 * np.pi * fr * 2.13 * j * t + r.uniform(0, 6)))
        y = y * 0.2 + r.standard_normal(len(t)) * 0.7
        lo = {"hat": 7500, "ohat": 6500, "ride": 4200, "pedal": 6000}[name]
        y = eq(y, lo=lo, hi=15500, peaks=((10500, 2, 1.0),))
        dk = {"hat": 55, "ohat": 6.5, "ride": 2.6, "pedal": 70}[name]
        y *= np.exp(-t * dk) * np.clip(t / 0.0007, 0, 1)
        if name == "ride":
            y += fm_bell(3150 * j, d, 0.4, 1.41, 0.6, 3.5) * 0.12
    elif name == "crash":
        d = 2.6
        t = T(d)
        y = eq(r.standard_normal(len(t)), lo=2800, hi=15000) * np.exp(-t * 1.8)
        y += eq(r.standard_normal(len(t)), lo=700, hi=4500) * np.exp(-t * 5) * 0.45
        for fr in (412, 615, 997, 1330):
            y += np.sign(np.sin(2 * np.pi * fr * 2.7 * j * t)) * np.exp(-t * 3) * 0.04
        y *= np.clip(t / 0.003, 0, 1)
    elif name == "shaker":
        d = 0.11
        t = T(d)
        y = eq(r.standard_normal(len(t)), lo=5000, hi=13500) * np.sin(np.pi * t / d) ** 2.5
    elif name == "tom":
        f0 = (196, 147, 110, 82)[var]
        d = 0.6
        t = T(d)
        y = np.sin(2 * np.pi * _cyc(f0 * (1 + 0.35 * np.exp(-t * 18)), len(t))) * np.exp(-t * 7)
        y += eq(r.standard_normal(len(t)), lo=250, hi=3500) * np.exp(-t * 55) * 0.3
        y = np.tanh(1.4 * y)
    elif name == "conga":
        f0 = (330, 250, 196, 392)[var]
        d = 0.35
        t = T(d)
        y = np.sin(2 * np.pi * _cyc(f0 * (1 + 0.12 * np.exp(-t * 50)), len(t))) * np.exp(-t * 13)
        y += eq(r.standard_normal(len(t)), lo=600, hi=5000) * np.exp(-t * 180) * 0.5
    elif name == "boom":
        # cinematic low impact
        d = 2.4
        t = T(d)
        f = 34 + 70 * np.exp(-t * 9)
        y = np.sin(2 * np.pi * _cyc(f, len(t))) * np.exp(-t * 1.9)
        y += lp(r.standard_normal(len(t)), 320) * np.exp(-t * 5) * 1.2
        y += hp(r.standard_normal(len(t)), 1500) * np.exp(-t * 90) * 0.25
        y = np.tanh(1.3 * y)
    else:
        raise ValueError(name)
    y = fades(y / max(np.abs(y).max(), 1e-9), 0.0002, 0.01)
    return y


# ------------------------------------------------------------ chords + grid notation
CHORDS = {
    "": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10], "maj7": [0, 4, 7, 11],
    "maj9": [0, 4, 7, 11, 14], "m9": [0, 3, 7, 10, 14], "9": [0, 4, 7, 10, 14], "6": [0, 4, 7, 9],
    "69": [0, 4, 7, 9, 14], "add9": [0, 4, 7, 14], "sus4": [0, 5, 7], "sus2": [0, 2, 7],
    "7sus4": [0, 5, 7, 10], "9sus4": [0, 5, 7, 10, 14], "m11": [0, 3, 7, 10, 14, 17],
    "maj7#11": [0, 4, 7, 11, 18], "m7b5": [0, 3, 6, 10], "m6": [0, 3, 7, 9], "13": [0, 4, 7, 10, 14, 21],
}


def chord(sym):
    """'Ebmaj7' / 'Bb/D' / 'Cm7' -> (root_pc, [intervals], bass_pc)."""
    bass = None
    if "/" in sym:
        sym, b = sym.split("/")
        bass = note(b + "0") % 12
    root = _NOTE[sym[0]]
    i = 1
    while i < len(sym) and sym[i] in "#b":
        root += 1 if sym[i] == "#" else -1
        i += 1
    q = sym[i:]
    return root % 12, CHORDS[q], (bass if bass is not None else root % 12)


def voice(sym, lo=55, hi=76, prev=None, drop_root=False, max_notes=5):
    """Close voicing of a chord within [lo, hi], led smoothly from the previous voicing."""
    root, iv, _ = chord(sym)
    pcs = [(root + x) % 12 for x in iv]
    if drop_root and len(pcs) >= 4:
        pcs = pcs[1:]
    pcs = pcs[:max_notes]
    cands = []
    for inv in range(len(pcs)):
        order = pcs[inv:] + pcs[:inv]
        for base in range(lo, lo + 12):
            if base % 12 != order[0]:
                continue
            v = [base]
            for pc in order[1:]:
                m = v[-1] + 1
                while m % 12 != pc:
                    m += 1
                v.append(m)
            if v[-1] <= hi:
                cands.append(v)
    if not cands:
        cands = [[lo + (pc - lo) % 12 for pc in pcs]]
    if prev is None:
        mid = (lo + hi) / 2
        return min(cands, key=lambda v: abs(np.mean(v) - mid))
    return min(cands, key=lambda v: sum(min(abs(a - b) for b in prev) for a in v) + 0.3 * abs(np.mean(v) - np.mean(prev)))


def grid(s, steps_per_beat=4):
    """Parse a step-grid line: tokens are note names (start), '.' (hold), '-' (rest).
    Accents: suffix '!' loud, \"'\" soft. Returns [(step, len, midi, vel)]."""
    out = []
    cur = None
    step = 0
    for tok in s.split():
        if tok == "|":
            continue
        if tok == ".":
            if cur:
                cur[1] += 1
        elif tok == "-":
            if cur:
                out.append(tuple(cur))
            cur = None
        else:
            if cur:
                out.append(tuple(cur))
            v = 0.8
            if tok.endswith("!"):
                v, tok = 1.0, tok[:-1]
            elif tok.endswith("'"):
                v, tok = 0.6, tok[:-1]
            cur = [step, 1, note(tok), v]
        step += 1
    if cur:
        out.append(tuple(cur))
    return out


def hits(s):
    """Drum pattern line: 'x' hit, 'X' accent, 'o' ghost, '.' nothing -> [(step, vel)]."""
    out = []
    i = 0
    for ch in s.replace(" ", "").replace("|", ""):
        if ch == "x":
            out.append((i, 0.8))
        elif ch == "X":
            out.append((i, 1.0))
        elif ch == "o":
            out.append((i, 0.45))
        i += 1
    return out


# ------------------------------------------------------------ arranger
class Song:
    """A loop of `bars` 4/4 bars at `bpm`. Each bus is a stereo buffer; anything that
    rings past the end wraps round onto the start, so the rendered loop is seamless."""

    def __init__(self, bpm, bars, seed=1, swing=0.0):
        self.bpm = bpm
        self.bars = bars
        self.beat = 60.0 / bpm
        self.length = bars * 4 * self.beat
        self.n = ns(self.length)
        self.rng = np.random.default_rng(seed)
        self.swing = swing
        self.buses = {}
        self._cache = {}

    def bus(self, name):
        if name not in self.buses:
            self.buses[name] = np.zeros((self.n, 2))
        return self.buses[name]

    def time(self, bar, step, spb=4):
        """Seconds of a 16th step in a bar, with swing on the off-16ths."""
        t = (bar * 4 + step / spb) * self.beat
        if self.swing and spb == 4 and step % 2 == 1:
            t += self.swing * self.beat / 4
        return t

    def put(self, busname, sig, t, gain=1.0, p=0.0, human=0.004, vel_j=0.06):
        """Place a one-shot. human: timing jitter (s, gaussian); vel_j: gain jitter."""
        if human:
            t += float(self.rng.normal(0, human))
        g = gain * (1 + float(self.rng.normal(0, vel_j)))
        s = pan(sig, p) if sig.ndim == 1 else pan(sig, p) if p else sig
        place(self.bus(busname), s, ns(t), g, wrap=True)

    def cached(self, key, fn):
        if key not in self._cache:
            self._cache[key] = fn()
        return self._cache[key]

    def mix(self, levels):
        out = np.zeros((self.n, 2))
        for k, v in levels.items():
            if k in self.buses:
                out += self.buses[k] * v
        return out
