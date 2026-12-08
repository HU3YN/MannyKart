"""DSP toolkit for Starlight Circuit's procedural audio (numpy only, no samples).

Filters, saturation, stereo tools, a multiband synthetic-IR convolution reverb, delays,
compressors, a look-ahead true-peak limiter and an ITU-R BS.1770 loudness meter, plus a
mastering chain that brings each music loop to a target integrated loudness.

Everything that can run on a loop has a `circular` mode, so the end of a loop flows into
its start with no click or gain jump.
"""
import numpy as np

SR = 44100


# ------------------------------------------------------------------ basics
def ns(d):
    return int(round(SR * d))


def T(d):
    return np.arange(d if isinstance(d, (int, np.integer)) else ns(d)) / SR


def mtof(m):
    return 440.0 * 2 ** ((np.asarray(m, dtype=float) - 69) / 12)


def db(x):
    return 20 * np.log10(np.maximum(np.abs(x), 1e-12))


def undb(d):
    return 10 ** (np.asarray(d, dtype=float) / 20)


def fades(x, a=0.002, r=0.01):
    x = np.array(x, dtype=float, copy=True)
    n = len(x)
    ai = min(n, max(1, ns(a)))
    ri = min(n, max(1, ns(r)))
    fa = np.linspace(0, 1, ai)
    fr = np.linspace(1, 0, ri)
    if x.ndim == 2:
        fa = fa[:, None]
        fr = fr[:, None]
    x[:ai] *= fa
    x[n - ri:] *= fr
    return x


def stereo(x):
    return x if x.ndim == 2 else np.stack([x, x], axis=1)


def mono(x):
    return x if x.ndim == 1 else x.mean(axis=1)


def place(buf, sig, at, gain=1.0, wrap=False):
    """Mix sig into buf starting at sample `at` (clipped, or wrapped round for loops)."""
    n = len(buf)
    if buf.ndim == 2 and sig.ndim == 1:
        sig = np.stack([sig, sig], axis=1)
    if at < 0:
        if wrap:
            at %= n
        else:
            sig = sig[-at:]
            at = 0
    end = at + len(sig)
    if end <= n:
        buf[at:end] += sig * gain
    else:
        k = n - at
        if k > 0:
            buf[at:] += sig[:k] * gain
        if wrap:
            rest = sig[k:]
            while len(rest):
                m = min(len(rest), n)
                buf[:m] += rest[:m] * gain
                rest = rest[m:]


# ------------------------------------------------------------------ filters
def _freqs(m):
    return np.fft.rfftfreq(m, 1 / SR)


def shape_spectrum(x, H_fn, circular=False, pad=0.3):
    """Apply a zero-phase magnitude response H_fn(freqs) to a mono or stereo signal."""
    n = len(x)
    m = n if circular else n + ns(pad)
    X = np.fft.rfft(x, m, axis=0)
    H = H_fn(_freqs(m))
    if X.ndim == 2:
        H = H[:, None]
    return np.fft.irfft(X * H, m, axis=0)[:n]


def resp(f, lo=None, hi=None, order=2, peaks=(), lowshelf=None, highshelf=None):
    """Magnitude response: Butterworth-like LP/HP, gaussian (log-f) peaks, smooth shelves.
    peaks: (freq, gain_db, octaves_bw); shelves: (freq, gain_db)."""
    H = np.ones_like(f)
    ff = np.maximum(f, 1e-3)
    if hi is not None:
        H *= 1 / np.sqrt(1 + (ff / hi) ** (2 * order))
    if lo is not None:
        H *= 1 / np.sqrt(1 + (lo / ff) ** (2 * order))
    for pf, g, bw in peaks:
        H *= undb(g * np.exp(-0.5 * (np.log2(ff / pf) / (bw / 2)) ** 2))
    if lowshelf is not None:
        fc, g = lowshelf
        H *= undb(g / (1 + (ff / fc) ** 2))
    if highshelf is not None:
        fc, g = highshelf
        H *= undb(g / (1 + (fc / ff) ** 2))
    return H


def eq(x, circular=False, **kw):
    return shape_spectrum(x, lambda f: resp(f, **kw), circular)


def lp(x, hi, order=2, circular=False):
    return eq(x, circular, hi=hi, order=order)


def hp(x, lo, order=2, circular=False):
    return eq(x, circular, lo=lo, order=order)


def bp(x, lo, hi, order=2, circular=False):
    return eq(x, circular, lo=lo, hi=hi, order=order)


def sweep(x, cut, kind="lp", order=2, q=1.5, reso=0.0):
    """Time-varying filter (overlapped FFT blocks, cutoff read at each block's centre).
    reso adds a resonant bump (dB) at the cutoff for lp/hp, like an analog filter."""
    B = 512
    hop = B // 2
    n = len(x)
    st = x.ndim == 2
    cut = np.broadcast_to(np.asarray(cut, dtype=float), (n,))
    win = np.sin(np.pi * (np.arange(B) + 0.5) / B) ** 2
    zshape = (B,) + x.shape[1:]
    xp = np.concatenate([np.zeros(zshape), x, np.zeros((2 * B,) + x.shape[1:])])
    cp = np.concatenate([np.full(B, cut[0]), cut, np.full(2 * B, cut[-1])])
    y = np.zeros((len(xp) + B,) + x.shape[1:])
    f = _freqs(2 * B)
    ff = np.maximum(f, 1.0)
    w = win[:, None] if st else win
    for s in range(0, len(xp) - B, hop):
        fc = max(cp[s + hop], 20.0)
        if kind == "lp":
            H = 1 / np.sqrt(1 + (ff / fc) ** (2 * order))
        elif kind == "hp":
            H = 1 / np.sqrt(1 + (fc / ff) ** (2 * order))
        else:
            H = np.exp(-0.5 * (np.log2(ff / fc) * q) ** 2)
        if reso:
            H = H * undb(reso * np.exp(-0.5 * (np.log2(ff / fc) / 0.25) ** 2))
        if st:
            H = H[:, None]
        y[s:s + 2 * B] += np.fft.irfft(np.fft.rfft(xp[s:s + B] * w, 2 * B, axis=0) * H, 2 * B, axis=0)
    return y[B:B + n]


def smooth_noise(n, rate, rng, circular=True):
    """Smooth random curve in about -1..1 with features around `rate` Hz."""
    z = rng.standard_normal(n)
    z = shape_spectrum(z, lambda f: resp(f, hi=rate, order=2), circular)
    return z / max(np.abs(z).max(), 1e-9)


def onepole_env(x, att, rel, decim=16):
    """Envelope follower (attack/release in seconds) on a non-negative control signal.
    Runs on a decimated copy (python loop), then holds each value for `decim` samples."""
    v = x[::decim]
    aa = np.exp(-decim / (SR * max(att, 1e-5)))
    ar = np.exp(-decim / (SR * max(rel, 1e-5)))
    out = np.empty_like(v)
    s = float(v[0]) if len(v) else 0.0
    for i, t in enumerate(v):
        a = aa if t > s else ar
        s = t + (s - t) * a
        out[i] = s
    return np.repeat(out, decim)[:len(x)]


# --------------------------------------------------------------- saturation
def tape(x, drive=1.4, bias=0.06, hf=15000.0, circular=False):
    """Warm asymmetric soft saturation (even + odd harmonics) with a gentle HF roll-off."""
    y = (np.tanh(drive * (x + bias)) - np.tanh(drive * bias)) / np.tanh(drive)
    y = y - y.mean(axis=0)
    if hf:
        y = lp(y, hf, 1, circular)
    return y


def softclip(x, knee=0.8):
    y = np.array(x, dtype=float, copy=True)
    a = np.abs(y)
    m = a > knee
    y[m] = np.sign(y[m]) * (knee + (1 - knee) * np.tanh((a[m] - knee) / (1 - knee)))
    return y


# ------------------------------------------------------------------ stereo
def pan(x, p=0.0):
    """Constant-power pan of a mono signal -> stereo (p in -1..1)."""
    if x.ndim == 2:
        g = np.array([np.cos((p + 1) * np.pi / 4), np.sin((p + 1) * np.pi / 4)]) * np.sqrt(2)
        return x * g[None, :]
    a = (np.clip(p, -1, 1) + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1) * np.sqrt(2)


def width(x, w=1.0, bass_mono=150.0, circular=False):
    """Mid/side width; keeps the low end mono below bass_mono Hz."""
    x = stereo(x)
    m = (x[:, 0] + x[:, 1]) * 0.5
    s = (x[:, 0] - x[:, 1]) * 0.5 * w
    if bass_mono:
        s = hp(s, bass_mono, 2, circular)
    return np.stack([m + s, m - s], axis=1)


def haas(x, ms=12.0, amt=0.7, circular=False):
    """Widen a mono signal: right channel gets a short delayed, slightly darker copy."""
    d = ns(ms / 1000)
    r = np.roll(x, d) if circular else np.concatenate([np.zeros(d), x[:-d]])
    r = lp(r, 9000, 1, circular)
    return np.stack([x, x * (1 - amt) + r * amt], axis=1)


def chorus(x, depth_ms=2.5, rate=0.6, mix=0.5, circular=False):
    """Stereo chorus: two modulated delay taps in opposite phase."""
    xm = mono(x)
    n = len(xm)
    t = np.arange(n) / SR
    base = ns(0.012)
    out = []
    for ph in (0.0, np.pi * 0.5):
        d = base + depth_ms / 1000 * SR * (0.5 + 0.5 * np.sin(2 * np.pi * rate * t + ph))
        idx = np.arange(n) - d
        if circular:
            idx %= n
        else:
            idx = np.maximum(idx, 0)
        i0 = np.floor(idx).astype(np.int64)
        fr = idx - i0
        i1 = (i0 + 1) % n
        out.append(xm[i0 % n] * (1 - fr) + xm[i1] * fr)
    wet = np.stack(out, axis=1)
    return stereo(x) * (1 - mix * 0.5) + wet * mix


def tremolo_pan(x, rate=4.0, depth=0.3, circular_len=None):
    """Gentle auto-pan (electric piano style). Rate is snapped so a loop stays seamless."""
    x = stereo(x)
    n = len(x)
    if circular_len:
        rate = max(1, round(rate * circular_len / SR)) * SR / circular_len
    t = np.arange(n) / SR
    p = depth * np.sin(2 * np.pi * rate * t)
    gl = np.sqrt(np.clip(1 - p, 0, 2) / 1.0)
    gr = np.sqrt(np.clip(1 + p, 0, 2) / 1.0)
    return x * np.stack([gl, gr], axis=1)


# ------------------------------------------------------------------ reverb
def make_ir(rt=1.8, dur=None, pre=0.02, lo_rt=None, hi_rt=None, bright=8000, size=1.0,
            early=10, seed=3, width_=1.0):
    """Synthetic stereo room IR: early reflections + a decorrelated diffuse tail whose
    decay time varies with frequency (lows ring longer, highs die faster, like air)."""
    r = np.random.default_rng(seed)
    lo_rt = lo_rt or rt * 1.25
    hi_rt = hi_rt or rt * 0.45
    dur = dur or rt * 1.5 + pre
    n = ns(dur)
    t = np.arange(n) / SR
    edges = [20, 180, 500, 1400, 3500, 8000, 20000]
    centres = np.sqrt(np.array(edges[:-1]) * np.array(edges[1:]))
    # decay time per band, interpolated over log frequency
    lg = np.log10(centres)
    rts = np.interp(lg, [np.log10(150), np.log10(1000), np.log10(10000)], [lo_rt, rt, hi_rt])
    chans = []
    for ch in range(2):
        z = r.standard_normal(n)
        Z = np.fft.rfft(z)
        f = _freqs(n)
        tail = np.zeros(n)
        for k in range(len(centres)):
            a, b = edges[k], edges[k + 1]
            H = (1 / np.sqrt(1 + (a / np.maximum(f, 1e-3)) ** 8)) * (1 / np.sqrt(1 + (f / b) ** 8))
            band = np.fft.irfft(Z * H, n)
            tail += band * np.exp(-6.9 * t / rts[k])
        tail = lp(tail, bright, 1)
        # diffuse build-up
        tail *= 1 - np.exp(-t / (0.012 * size + 0.004))
        ir = np.concatenate([np.zeros(ns(pre)), tail])[:n + ns(pre)]
        # early reflections (sparse taps, panned by channel)
        for k in range(early):
            d = pre * 0.3 + r.uniform(0.003, 0.045) * size
            g = r.uniform(0.25, 0.7) * (1 - d / (0.06 * size + 0.02))
            i = ns(d)
            if i < len(ir):
                ir[i] += g * (1 if r.random() > 0.5 else -1) * 6
        chans.append(ir / np.sqrt(np.sum(ir ** 2)))
    ir = np.stack(chans, axis=1)
    if width_ != 1.0:
        ir = width(ir, width_, 0)
    return ir


def convolve(x, ir, circular=False, keep_tail=False):
    """Stereo convolution. x mono/stereo; returns stereo wet signal (dry not included)."""
    x = stereo(x)
    n = len(x)
    if circular:
        L = n
        irc = ir[:n] if len(ir) > n else ir
        Xf = np.fft.rfft(x, L, axis=0)
        If = np.fft.rfft(irc, L, axis=0)
        # mild cross-feed so a hard-panned source still fills both sides
        yl = np.fft.irfft(Xf[:, 0] * If[:, 0] * 0.85 + Xf[:, 1] * If[:, 0] * 0.15, L)
        yr = np.fft.irfft(Xf[:, 1] * If[:, 1] * 0.85 + Xf[:, 0] * If[:, 1] * 0.15, L)
        return np.stack([yl, yr], axis=1)
    L = n + len(ir)
    Xf = np.fft.rfft(x, L, axis=0)
    If = np.fft.rfft(ir, L, axis=0)
    yl = np.fft.irfft(Xf[:, 0] * If[:, 0] * 0.85 + Xf[:, 1] * If[:, 0] * 0.15, L)
    yr = np.fft.irfft(Xf[:, 1] * If[:, 1] * 0.85 + Xf[:, 0] * If[:, 1] * 0.15, L)
    y = np.stack([yl, yr], axis=1)
    return y if keep_tail else y[:n]


def reverb_send(x, ir, wet=0.2, lo=200.0, hi=9000.0, circular=False):
    """Return dry + filtered reverb (the send is EQ'd like a real aux return)."""
    send = eq(stereo(x), circular, lo=lo, hi=hi)
    return stereo(x) + convolve(send, ir, circular) * wet


def tail_fx(x, ir, wet=0.2, tail=1.0, lo=200.0, hi=9000.0):
    """One-shot SFX: append a tail and add reverb; keeps mono/stereo of the input."""
    pad = np.zeros((ns(tail),) + x.shape[1:])
    xx = np.concatenate([x, pad])
    send = eq(stereo(xx), False, lo=lo, hi=hi)
    w = convolve(send, ir, False)
    y = stereo(xx) + w * wet
    if x.ndim == 1:
        y = y.mean(axis=1)
    return fades(y, 0.0002, min(0.4, tail * 0.6))


def delay(x, time_l, time_r=None, fb=0.35, mix=0.25, hi=5000.0, lo=300.0, repeats=7, circular=False):
    """Filtered stereo (ping-pong when the times differ) feedback delay, built repeat by repeat."""
    x = stereo(x)
    n = len(x)
    time_r = time_r if time_r is not None else time_l
    out = np.zeros_like(x)
    src = eq(x, circular, lo=lo, hi=hi)
    cur_l = src[:, 0] * 0.7 + src[:, 1] * 0.3
    cur_r = src[:, 1] * 0.7 + src[:, 0] * 0.3
    for k in range(1, repeats + 1):
        g = fb ** (k - 1)
        if g < 0.01:
            break
        # ping-pong: odd repeats left, even right when times differ
        dl = ns(time_l * k) if time_r == time_l else ns(time_l + (k - 1) * (time_l + time_r) / 2)
        dr = ns(time_r * k) if time_r == time_l else ns(time_r + (k - 1) * (time_l + time_r) / 2)
        for c, (cur, d) in enumerate(((cur_l, dl), (cur_r, dr))):
            if circular:
                out[:, c] += np.roll(cur, d) * g
            elif d < n:
                out[d:, c] += cur[:n - d] * g
        if k % 2 == 0:
            cur_l = lp(cur_l, hi * 0.8, 1, circular)
            cur_r = lp(cur_r, hi * 0.8, 1, circular)
    return x + out * mix


# --------------------------------------------------------------- dynamics
def _det(x, mode):
    a = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    if mode == "rms":
        k = ns(0.01)
        a = np.sqrt(np.convolve(a ** 2, np.ones(k) / k, mode="same"))
    return a


def compress(x, thr=-18.0, ratio=3.0, att=0.005, rel=0.15, knee=6.0, makeup=0.0,
             sidechain=None, circular=False, mode="rms", mix=1.0):
    """Feed-forward compressor with soft knee; sidechain may be any signal of the same length."""
    sc = x if sidechain is None else sidechain
    pre = min(ns(2.0), len(x)) if circular else 0
    scc = np.concatenate([sc[-pre:], sc]) if pre else sc
    lev = db(_det(scc, mode) + 1e-9)
    over = lev - thr
    gr = np.where(over <= -knee / 2, 0.0,
                  np.where(over >= knee / 2, over * (1 - 1 / ratio),
                           (1 - 1 / ratio) * (over + knee / 2) ** 2 / (2 * knee)))
    grs = onepole_env(gr, att, rel)[pre:]
    g = undb(-grs + makeup)
    y = x * (g if x.ndim == 1 else g[:, None])
    return y if mix >= 1 else x * (1 - mix) + y * mix


def duck_env(trigger, depth_db=-6.0, att=0.004, rel=0.18, circular=False):
    """Gain curve that dips whenever `trigger` (e.g. the kick bus) is loud (sidechain pump)."""
    a = _det(trigger, "peak")
    a = a / max(a.max(), 1e-9)
    pre = min(ns(1.0), len(a)) if circular else 0
    aa = np.concatenate([a[-pre:], a]) if pre else a
    e = onepole_env(aa, att, rel)[pre:]
    return undb(depth_db * np.clip(e, 0, 1))


def true_peak(x):
    """4x oversampled peak (dBTP), done in chunks."""
    x = stereo(x)
    best = 0.0
    C = 1 << 16
    for s in range(0, len(x), C):
        blk = x[s:s + C + 64]
        m = len(blk)
        X = np.fft.rfft(blk, axis=0)
        Y = np.zeros((m * 2 + 1, 2), dtype=complex)
        Y[:X.shape[0]] = X
        up = np.fft.irfft(Y, m * 4, axis=0) * 4
        best = max(best, float(np.abs(up).max()))
    return float(db(best))


def limit(x, ceiling=-1.2, rel=0.08, look=0.003, circular=False):
    """Look-ahead brick-wall limiter driven by an oversampled peak estimate."""
    xs = stereo(x)
    n = len(xs)
    c = undb(ceiling)
    pre = min(ns(1.0), n) if circular else 0
    xx = np.concatenate([xs[-pre:], xs]) if pre else xs
    # intersample-aware peak: max of |x| and |midpoint interpolation| * small margin
    a = np.abs(xx).max(axis=1)
    mid = np.abs((xx[1:] + xx[:-1]) * 0.5).max(axis=1)
    a[1:] = np.maximum(a[1:], mid * 1.08)
    L = max(1, ns(look))
    # running max over the look-ahead window (so gain is down before the peak arrives)
    pad = np.concatenate([a, np.zeros(L)])
    from numpy.lib.stride_tricks import sliding_window_view
    pk = sliding_window_view(pad, L + 1).max(axis=1)[:len(a)]
    need = np.minimum(1.0, c / np.maximum(pk, 1e-9))
    # smooth: instant attack (already looked ahead), exponential release
    gr = -db(need)
    g = undb(-onepole_env(gr, 0.0002, rel, decim=4))
    # smooth the attack edge with a short ramp (L samples) to avoid clicks
    k = np.hanning(2 * L + 1)
    k /= k.sum()
    gpad = np.concatenate([np.full(L, g[0]), g, np.full(L, g[-1])])
    gsm = np.minimum(g, np.convolve(gpad, k, mode="valid")[:len(g)])
    y = xx * gsm[:, None]
    y = y[pre:]
    y = np.clip(y, -c, c) if not circular else np.clip(y, -c, c)
    return y if x.ndim == 2 else y[:, 0]


# ---------------------------------------------------------------- loudness
def _kweight(f):
    """|H| of the BS.1770 K-weighting pre-filter (shelf + RLB high-pass) at SR."""
    def biquad_mag(b, a):
        w = 2 * np.pi * f / SR
        z = np.exp(-1j * w)
        return np.abs((b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z))
    G, Q, fc = 3.99984385397, 0.7071752369554193, 1681.9744509555319
    K = np.tan(np.pi * fc / SR)
    Vh = 10 ** (G / 20)
    Vb = Vh ** 0.4996667741545416
    a0 = 1 + K / Q + K * K
    b = [(Vh + Vb * K / Q + K * K) / a0, 2 * (K * K - Vh) / a0, (Vh - Vb * K / Q + K * K) / a0]
    a = [1, 2 * (K * K - 1) / a0, (1 - K / Q + K * K) / a0]
    h1 = biquad_mag(b, a)
    fc2, Q2 = 38.13547087613982, 0.5003270373253953
    K = np.tan(np.pi * fc2 / SR)
    a0 = 1 + K / Q2 + K * K
    a = [1, 2 * (K * K - 1) / a0, (1 - K / Q2 + K * K) / a0]
    h2 = biquad_mag([1, -2, 1], a)
    return h1 * h2


def lufs(x):
    """Integrated loudness (LUFS), BS.1770-4 gating."""
    x = stereo(x)
    y = shape_spectrum(x, _kweight, circular=False)
    B = ns(0.4)
    hop = ns(0.1)
    if len(y) < B:
        y = np.concatenate([y, np.zeros((B - len(y), 2))])
    ms = []
    for s in range(0, len(y) - B + 1, hop):
        blk = y[s:s + B]
        ms.append(float(np.mean(blk[:, 0] ** 2) + np.mean(blk[:, 1] ** 2)))
    ms = np.array(ms)
    ld = -0.691 + 10 * np.log10(np.maximum(ms, 1e-12))
    g1 = ms[ld > -70]
    if len(g1) == 0:
        return -70.0
    rel = -0.691 + 10 * np.log10(g1.mean()) - 10
    g2 = ms[(ld > -70) & (ld > rel)]
    return float(-0.691 + 10 * np.log10(g2.mean()))


def master(x, target=-14.0, ceiling=-1.3, glue=True, circular=True, tilt=None, drive=1.25, verbose=""):
    """Mastering chain for a music loop: glue compression, tape warmth, gentle tilt EQ,
    then gain + look-ahead limiting iterated until integrated loudness hits `target`
    with true peak at or below `ceiling`."""
    y = stereo(x)
    y = y / max(np.abs(y).max(), 1e-9) * 0.5
    if glue:
        y = compress(y, thr=-16.0, ratio=1.8, att=0.025, rel=0.35, knee=8.0, circular=circular)
    if tilt is not None:
        y = eq(y, circular, lowshelf=(120, tilt[0]), highshelf=(9000, tilt[1]))
    y = tape(y / max(np.abs(y).max(), 1e-9) * 0.7, drive=drive, bias=0.03, hf=17500, circular=circular)
    y = eq(y, circular, lo=28, order=2)
    gain = 0.0
    out = y
    for it in range(6):
        cur = limit(y * undb(gain), ceiling, circular=circular)
        L = lufs(cur)
        out = cur
        if abs(L - target) < 0.15:
            break
        gain += target - L
    tp = true_peak(out)
    if tp > ceiling + 0.2:
        out = out * undb(ceiling - tp)
    if verbose:
        print("    master %-22s %.1f LUFS  %.1f dBTP" % (verbose, lufs(out), true_peak(out)))
    return out


def norm_peak(x, peak_db=-1.0):
    m = np.abs(x).max()
    return x / max(m, 1e-9) * undb(peak_db)
