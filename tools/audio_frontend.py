"""Manny Kart front-end audio: launch ident and logo sting, title theme, menu loop, and the
UI sound set (move, select, back, toggle, start, whooshes).

Direction: soft, tactile, expensive. Warm felt-and-wood clicks, FM electric piano and bell
chords, airy low whooshes, a confident brass-and-keys title theme. All original, all
synthesised here; nothing sampled.
"""
import numpy as np
from audio_dsp import (SR, ns, T, mtof, fades, stereo, mono, place, pan, lp, hp, bp, eq, sweep,
                       tape, compress, duck_env, convolve, reverb_send, tail_fx, delay, width,
                       haas, chorus, tremolo_pan, make_ir, master, undb, limit, lufs, true_peak,
                       smooth_noise)
from audio_inst import (note, osc, env_adsr, epiano, fm_bell, ks, guitar, supersaw, pad_chord,
                        brass, sub_bass, pluck_bass, lead_line, drum, chord, voice, grid, hits,
                        Song)

IR_HALL = make_ir(rt=2.3, pre=0.025, bright=7500, size=1.6, seed=11)
IR_PLATE = make_ir(rt=1.5, pre=0.008, bright=9500, size=0.8, early=0, seed=21)
IR_ROOM = make_ir(rt=0.45, pre=0.003, bright=9000, size=0.5, seed=5)
IR_SMALL = make_ir(rt=0.22, pre=0.001, bright=8000, size=0.3, seed=7)


# =================================================================== UI sounds
def _felt_tok(f=520.0, d=0.12, bright=0.5, seed=1):
    """A warm wooden/felt 'tok': two damped body modes, a soft mallet transient."""
    r = np.random.default_rng(seed)
    t = T(d)
    y = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.06 * np.exp(-t * 120))) / SR) * np.exp(-t * 55)
    y += 0.35 * np.sin(2 * np.pi * f * 2.71 * t + 0.4) * np.exp(-t * 110)
    y += 0.12 * np.sin(2 * np.pi * f * 5.3 * t) * np.exp(-t * 200) * bright
    y += 0.3 * np.sin(2 * np.pi * f * 0.42 * t) * np.exp(-t * 70)
    y += bp(r.standard_normal(len(t)), 1800, 6500) * np.exp(-t * 900) * 0.25 * bright
    return fades(y, 0.0004, 0.01)


def grid_cues(save, want):
    # The paint sprayer, the garage latch, and the three notes of the start
    # signal share a pitched rubber mallet. Keep tails short for held inputs.
    def mallet(key, decay):
        t = T(0.28)
        phase = 2 * np.pi * np.cumsum(mtof(key) * (1 + .55 * np.exp(-t * 140))) / SR
        body = np.sin(phase) + .23 * np.sin(2.01 * phase) * np.exp(-t * 33)
        return fades(body * np.exp(-t * decay), .001, .025)

    if want("ui_paint"):
        hiss = bp(np.random.default_rng(41).standard_normal(ns(.16)), 1700, 5700)
        mist = fades(hiss * np.exp(-T(.16) * 22), .004, .03)
        y = mallet(76, 32)
        place(y, mist * .32, ns(.012))
        save("ui_paint", y, -9)
    if want("ui_lock"):
        y = mallet(48, 19)
        for at, f in ((0., 1650), (.033, 710), (.049, 420)):
            place(y, _felt_tok(f, d=.105, bright=.85) * .72, ns(at))
        save("ui_lock", y, -7)
    if want("ui_grid"):
        y = np.zeros((ns(.61), 2))
        for i, key in enumerate((63, 70, 75)):
            place(y, pan(mallet(key, 14 + 3 * i), (i - 1) * .34), ns(.07 * i))
        place(y, stereo(mallet(39, 12)) * .68, ns(.14))
        place(y, _whoosh(.28, 270, 2100, seed=51, low=False) * .55, 0)
        save("ui_grid", tail_fx(y, IR_ROOM, .21, .18), -6)


def ui_sounds(save):
    # move: a muted, warm tok with a breath of room
    y = _felt_tok(560, 0.1, 0.45, 1)
    y = tail_fx(y, IR_SMALL, 0.22, 0.14, lo=300, hi=7000)
    y = eq(y, lo=180, hi=9000, peaks=((560, 1.5, 1.0),))
    save("menu_move", y, -9.0)

    # toggle: a premium two-part switch click (press + settle), very short
    a = _felt_tok(1250, 0.04, 0.9, 2)
    b = _felt_tok(820, 0.05, 0.6, 3)
    y = np.zeros(ns(0.09))
    place(y, a, 0)
    place(y, b * 0.6, ns(0.018))
    y = tail_fx(y, IR_SMALL, 0.15, 0.1, lo=400, hi=8000)
    save("ui_toggle", y, -10.0)

    # select: a soft tok, then a rich FM e-piano chord (Eb add9 / maj7) with a bell on top
    n = ns(0.7)
    y = np.zeros((n, 2))
    place(y, stereo(_felt_tok(470, 0.1, 0.5, 4)) * 0.7, 0)
    for k, m in enumerate((63, 70, 74, 77, 82)):  # Eb4 Bb4 D5 F5 Bb5
        e = epiano(mtof(m), 0.32, 0.55 + 0.05 * k, rel=0.3, bright=0.8)
        place(y, pan(e, (k - 2) * 0.18) * 0.32, ns(0.012 + k * 0.011))
    bel = fm_bell(mtof(94), 0.6, 0.5, 3.5, 1.4, 4.5)
    place(y, pan(bel, 0.2) * 0.07, ns(0.05))
    y = eq(y, lo=140, hi=11000)
    y = tail_fx(y, IR_PLATE, 0.2, 0.55, lo=300, hi=8000)
    save("menu_select", y, -7.0)

    # back: a gentle falling two-note felt figure, darker and quieter than select
    n = ns(0.45)
    y = np.zeros((n, 2))
    place(y, stereo(_felt_tok(430, 0.09, 0.35, 5)) * 0.6, 0)
    for k, m in enumerate((74, 67)):  # D5 -> G4
        e = epiano(mtof(m), 0.14, 0.45, rel=0.2, bright=0.6)
        place(y, pan(e, 0.15 - 0.3 * k) * 0.42, ns(0.01 + k * 0.075))
    y = eq(y, lo=150, hi=7000)
    y = tail_fx(y, IR_PLATE, 0.16, 0.4, lo=300, hi=6000)
    save("menu_back", y, -9.0)

    # whooshes: low airy air movement, panning across, no harsh top
    save("ui_whoosh", _whoosh(0.85, 260, 1900, seed=9, low=True), -8.0)
    save("whoosh", _whoosh(0.6, 380, 2600, seed=10, low=False), -8.0)

    # start: commit to the race. Rising air into a warm brass+keys chord with a soft low hit.
    save("ui_start", _ui_start(), -4.5)

    # ident: the studio monogram's soft tone (a warm dyad, a breath of shimmer)
    save("ident", _ident(), -9.0)


def _whoosh(d, f_lo, f_hi, seed=1, low=True):
    r = np.random.default_rng(seed)
    n = ns(d)
    t = np.arange(n) / SR
    peak = 0.55 * d
    shape = np.where(t < peak, (t / peak) ** 2.2, np.exp(-(t - peak) / (d * 0.18)))
    cut = f_lo + (f_hi - f_lo) * shape
    z = np.stack([r.standard_normal(n), r.standard_normal(n)], axis=1)
    y = sweep(z, cut, "bp", q=1.1)
    body = sweep(np.stack([r.standard_normal(n)] * 2, axis=1), cut * 0.45, "bp", q=1.6) * (0.9 if low else 0.5)
    y = (y + body) * shape[:, None]
    # travel left -> right with the peak
    p = np.clip((t - peak) / (d * 0.6), -1, 1) * 0.6
    gl = np.cos((p + 1) * np.pi / 4) * np.sqrt(2)
    gr = np.sin((p + 1) * np.pi / 4) * np.sqrt(2)
    y = y * np.stack([gl, gr], axis=1)
    if low:
        y += stereo(np.sin(2 * np.pi * np.cumsum(55 + 25 * shape) / SR) * shape ** 1.5 * 0.35)
    y = eq(y, lo=60, hi=7000)
    y = fades(y, 0.01, 0.12)
    return tail_fx(y, IR_ROOM, 0.18, 0.25, lo=200, hi=5000)


def _ui_start():
    n = ns(2.4)
    y = np.zeros((n, 2))
    hit = 0.32
    # rising air into the hit
    w = _whoosh(0.5, 300, 3200, seed=12, low=False)
    place(y, w * 0.6, 0)
    # chord at the hit: Eb maj9 spread wide, brass + e-piano + bell sparkle
    for k, m in enumerate((51, 58, 63, 67, 70, 74)):
        b = brass(mtof(m + 12 if m < 60 else m), 0.55, 0.8)
        place(y, pan(b, (k - 2.5) * 0.15) * 0.16, ns(hit + k * 0.006))
        e = epiano(mtof(m + 12), 0.5, 0.7, rel=0.6)
        place(y, pan(e, (2.5 - k) * 0.15) * 0.16, ns(hit + 0.004 + k * 0.009))
    for k, m in enumerate((82, 86, 89, 94)):
        place(y, pan(fm_bell(mtof(m), 1.2, 0.55, 3.5, 1.6, 3.2), (k - 1.5) * 0.4) * 0.05, ns(hit + 0.03 + k * 0.035))
    place(y, stereo(drum("boom", 1)) * 0.4, ns(hit))
    place(y, stereo(sub_bass(mtof(39), 0.4, 0.9)) * 0.18, ns(hit))
    y = eq(y, lo=35, hi=13000)
    y = reverb_send(y, IR_HALL, 0.22)
    y = compress(y, -16, 2.0, 0.01, 0.25)
    return fades(y, 0.002, 0.5)


def _ident():
    n = ns(2.6)
    y = np.zeros((n, 2))
    for k, (m, g) in enumerate(((63, 0.35), (70, 0.3), (79, 0.12))):
        e = epiano(mtof(m), 1.2, 0.45, rel=1.0, bright=0.6)
        place(y, pan(e, (k - 1) * 0.3) * g, ns(0.02 + k * 0.03))
    place(y, pan(fm_bell(mtof(87), 2.0, 0.35, 3.5, 1.0, 1.8), 0.25) * 0.05, ns(0.08))
    y = eq(y, lo=120, hi=9000)
    y = reverb_send(y, IR_HALL, 0.3)
    return fades(y, 0.002, 0.8)


# =================================================================== boot sting
def boot_sting(save):
    """Under the logo reveal: a warm pad swell with a reversed shimmer rising into a soft,
    low impact on the reveal (~0.95 s), a confident chord, metallic sparkle, long warm tail."""
    d = 4.6
    n = ns(d)
    hit = 0.95
    r = np.random.default_rng(42)
    y = np.zeros((n, 2))
    t = np.arange(n) / SR
    # 1) pad swell: Eb add9 (Eb Bb F G Bb D) rising from nothing, filter opening into the hit
    freqs = [mtof(m) for m in (46, 53, 58, 62, 65, 70, 74)]
    pd = np.zeros((n, 2))
    for i, f in enumerate(freqs):
        pd += supersaw(f, n, 5, 0.007, 10, 7 + i) * (0.8 if f < 200 else 1.0)
    cut = 250 + 2600 * np.clip(t / hit, 0, 1) ** 2.2 * np.exp(-np.maximum(t - hit, 0) * 0.9) + 500
    pd = sweep(pd, cut, "lp", 2, reso=1.0)
    env = np.where(t < hit, (t / hit) ** 2.0, np.exp(-(t - hit) / 1.5))
    env *= np.clip((d - t) / 1.2, 0, 1)
    y += pd * env[:, None] * 0.18
    # 2) reversed shimmer into the hit (bells through the hall, played backwards)
    sh = np.zeros((ns(1.4), 2))
    for k, m in enumerate((82, 86, 89, 94, 98)):
        place(sh, pan(fm_bell(mtof(m), 1.0, 0.6, 3.5, 2.0, 2.5, 0.25), (k - 2) * 0.4), ns(k * 0.04))
    sh = convolve(sh, IR_HALL) * 0.9 + sh * 0.3
    sh = sh[::-1]
    sh = fades(sh, 0.3, 0.004)
    place(y, sh * 0.25, ns(hit) - len(sh))
    # air riser
    rs = _whoosh(hit + 0.05, 300, 5200, seed=43, low=False)
    place(y, rs[:ns(hit + 0.05)] * 0.32, 0)
    # 3) the reveal: low impact + sub + confident chord (brass + e-piano), sparkle
    bm = drum("boom", 2)
    bm = bm * np.exp(-np.arange(len(bm)) / SR * 1.4)  # tighter tail: an impact, not a rumble
    place(y, stereo(bm) * 0.55, ns(hit))
    place(y, stereo(sub_bass(mtof(39), 0.7, 1.0, rel=0.6)) * 0.22, ns(hit))
    for k, m in enumerate((51, 58, 63, 67, 70, 74, 79)):
        b = brass(mtof(m), 1.0, 0.75)
        place(y, pan(b, (k - 3) * 0.14) * 0.11, ns(hit + 0.004 * k))
        e = epiano(mtof(m + 12), 1.0, 0.65, rel=1.4)
        place(y, pan(e, (3 - k) * 0.14) * 0.11, ns(hit + 0.01 + 0.012 * k))
    for k, m in enumerate((86, 91, 94, 98, 103, 98, 94)):
        b = fm_bell(mtof(m), 2.0, 0.5, 3.5, 1.8, 2.2, metal=0.35)
        place(y, pan(b, np.sin(k * 1.7) * 0.7) * 0.07, ns(hit + 0.06 + k * 0.07 + r.uniform(0, 0.015)))
    # starlight: a slow cascade of high twinkles drifting across the field after the reveal
    star = [94, 98, 101, 103, 106, 101, 98, 103, 108, 106, 103, 99]  # Eb major pentatonic, high
    for k, m in enumerate(star):
        at = hit + 0.25 + k * 0.17 + r.uniform(-0.03, 0.03)
        b = fm_bell(mtof(m), 1.6, 0.4 + 0.2 * r.random(), 3.5, 1.2, 3.0, metal=0.2)
        place(y, pan(b, r.uniform(-0.85, 0.85)) * 0.05 * (1 - k / 16), ns(at))
    # metallic shimmer wash (high noise ring)
    shim = sweep(np.stack([r.standard_normal(n), r.standard_normal(n)], axis=1), 7500, "bp", q=1.2)
    se = np.where(t > hit, np.exp(-(t - hit) / 0.7), 0) * (1 - np.exp(-np.maximum(t - hit, 0) / 0.02))
    y += shim * se[:, None] * 0.06
    y = eq(y, lo=28, hi=14500, peaks=((250, -1.5, 1.0),))
    y = reverb_send(y, IR_HALL, 0.3)
    y = compress(y, -18, 2.0, 0.02, 0.4, makeup=0)
    y = tape(y / np.abs(y).max() * 0.8, 1.2, 0.02, 16000)
    y = fades(y, 0.05, 1.0)
    save("boot_sting", y, -3.0)


# =================================================================== music
def _bass_tok(tok, sym):
    root, iv, bass = chord(sym)
    base = 36 + (bass - 36) % 12  # C2..B2
    if base > 43:
        base -= 12
    if tok == "R":
        return base
    if tok == "8":
        return base + 12
    if tok == "5":
        return base + ((root + 7 - bass) % 12)
    if tok == "3":
        return base + ((root + iv[1] - bass) % 12)
    if tok == "b7":
        return base + ((root + 10 - bass) % 12)
    if tok == "r":  # chord root even over a slash bass
        return base + (root - bass) % 12
    return base


def _bar_chords(spec):
    """'Cm7 F7' -> [(0, 'Cm7'), (8, 'F7')]; one symbol fills the bar."""
    parts = spec.split()
    step = 16 // len(parts)
    return [(i * step, p) for i, p in enumerate(parts)]


def _chord_at(chords, step):
    cur = chords[0][1]
    for s, c in chords:
        if step >= s:
            cur = c
    return cur


def _harm_below(m, sym):
    root, iv, _ = chord(sym)
    pcs = {(root + x) % 12 for x in iv}
    for d in range(3, 10):
        if (m - d) % 12 in pcs:
            return m - d
    return m - 5


TITLE_A = ["Ebmaj7", "Bb/D", "Cm7", "Abmaj7 Bb", "Ebmaj7", "Bb/D", "Cm7 F7", "Abmaj7 Bb7sus4"]
TITLE_B = ["Abmaj7", "Bb", "Gm7", "Cm7", "Abmaj7", "Bb/Ab", "Gm7 C7", "Fm7 Bb7sus4"]
MEL_A = [
    "Bb4 . . . Eb5 . . . G5 . . . . . F5 .",
    "F5 . . . . . . . D5 . Eb5 . F5 . . .",
    "G5 . . . . . Bb5 . . . G5 . F5 . Eb5 .",
    "C5 . . . . . . . D5 . . . Eb5 . F5 .",
    "G5 . . . Bb5 . . . Eb6 . . . . . D6 .",
    "Bb5 . . . . . . . F5 . G5 . Bb5 . . .",
    "C6 . . . . . Bb5 . A5 . . . F5 . G5 .",
    "Ab5 . . . . . . . G5 . . . F5 . . .",
]
MEL_B = [
    "Eb5 . . . . . F5 . G5 . . . C6 . . .",
    "Bb5 . . . . . . . F5 . . . D5 . . .",
    "D5 . . . . . F5 . G5 . . . Bb5 . . .",
    "C6 . . . . . . . Bb5 . G5 . Eb5 . . .",
    "Eb5 . . . . . F5 . G5 . . . Eb6 . . .",
    "D6 . . . . . C6 . Bb5 . . . F5 . . .",
    "G5 . . . . . Bb5 . E5 . . . G5 . C6 .",
    "Ab5 . . . . . G5 . F5 . . . Eb5 . D5 .",
]


def _melody(song, bars_mel, bar0):
    out = []
    for b, line in enumerate(bars_mel):
        for st, ln, m, v in grid(line):
            out.append((song.time(bar0 + b, st), ln * song.beat / 4, m, v))
    return out


def _render_lead(song, notes, busname, voice_, gain, seed, oct_=0, glide=0.035):
    nn = [(s, d * 0.97, m + oct_, v) for s, d, m, v in notes]
    y = lead_line(nn, song.n, voice_, glide=glide, seed=seed)
    song.bus(busname)[:] += stereo(y) * gain


def title_theme(save, name="music_title"):
    """Confident, warm 'broadcast opener': brass + soft-lead melody, e-piano comp, pluck bass,
    tight live-feeling drums. 32 bars: A, B, A' (fuller, harmonised), B' (lift, fill into top)."""
    s = Song(100, 32, seed=5, swing=0.06)
    sections = [(0, TITLE_A, MEL_A, 0), (8, TITLE_B, MEL_B, 1), (16, TITLE_A, MEL_A, 2), (24, TITLE_B, MEL_B, 3)]
    prev_v = None
    lead_notes, harm_notes = [], []
    for bar0, prog, mel, sec in sections:
        for b in range(8):
            bar = bar0 + b
            chs = _bar_chords(prog[b])
            last_bar = bar == 31
            # ---------------- drums
            kick = "X . . . . . . x X . x . . . . ." if b % 2 == 0 else "X . . . . . . . X . x . . . x ."
            snare = ". . . . X . . o . . . . X . . o" if sec != 1 else ". . . . X . . . . . . o X . . ."
            hat = "x . x o x . x . x . x o x . x o"
            if last_bar:
                kick = "X . . . . . . . X . . . . . . ."
                snare = ". . . . X . . . . . . . . . . ."
            for st, v in hits(kick):
                s.put("kick", drum("kick", st + bar, v), s.time(bar, st), 0.95 * v, human=0.0015)
            for st, v in hits(snare):
                nm = "snare" if v > 0.6 else "snare"
                s.put("snare", drum(nm, st + bar, v), s.time(bar, st), (0.8 if v > 0.6 else 0.22), human=0.003)
            if sec == 2:
                for st, v in hits("x . x . x . x . x . x . x . x ."):
                    s.put("cym", drum("ride", st, v), s.time(bar, st), 0.16 * v, p=0.3, human=0.004)
                for st, v in hits(". . . . x . . . . . . . x . . ."):
                    s.put("cym", drum("pedal", st, v), s.time(bar, st), 0.18, p=0.25)
            else:
                for st, v in hits(hat):
                    s.put("cym", drum("hat", st + bar, v), s.time(bar, st), 0.28 * v, p=0.25, human=0.005)
            if b == 0 and sec in (0, 2):
                s.put("cym", drum("crash", bar), s.time(bar, 0), 0.32, p=-0.35, human=0.0)
            if sec == 3 and b == 4:
                s.put("cym", drum("crash", bar + 1), s.time(bar, 0), 0.2, p=0.35, human=0.0)
            if last_bar:  # tom fill into the top of the loop
                for k, st in enumerate((8, 10, 11, 12, 14, 15)):
                    s.put("snare", drum("tom", (k // 2) % 4, 0.9), s.time(bar, st), 0.5, p=0.3 - k * 0.12)
            # shaker in B sections for lift
            if sec in (1, 3):
                for st in range(16):
                    s.put("perc", drum("shaker", st), s.time(bar, st), 0.07 if st % 2 else 0.12, p=-0.4, human=0.006)
            # ---------------- bass
            bpat = ["R . . . . . . R R . . . 5 . 8 .", "R . . . . . . R R . . . . . b7 .",
                    "R . . . . . R . . . R . 5 . R .", "R . . . . . . R R . . 5 . . 8 ."][(b + sec) % 4]
            if last_bar:
                bpat = "R . . . . . . . R . . . - - - -"
            toks = bpat.split()
            for st, tok in enumerate(toks):
                if tok in (".", "-"):
                    continue
                ln = 1
                while st + ln < 16 and toks[st + ln] == ".":
                    ln += 1
                sym = _chord_at(chs, st)
                m = _bass_tok(tok, sym)
                key = ("bass", m, ln)
                sig = s.cached(key, lambda m=m, ln=ln: pluck_bass(mtof(m), ln * s.beat / 4 * 0.92, 0.85, 0.55))
                s.put("bass", sig, s.time(bar, st), 0.8, human=0.003)
            # ---------------- e-piano comp
            comp = ["x . . . . . x . . . x . . . . .", ". . x . . . x . . . . . x . . .",
                    "x . . . . . . x . . x . . . . .", ". . x . . . x . . . x . . . x ."][(b + bar0 // 8) % 4]
            ctoks = comp.split()
            for st, tok in enumerate(ctoks):
                if tok != "x":
                    continue
                ln = 1
                while st + ln < 16 and ctoks[st + ln] == ".":
                    ln += 1
                sym = _chord_at(chs, st)
                v = voice(sym, 58, 76, prev_v, drop_root=True, max_notes=4)
                prev_v = v
                dur = min(ln, 6) * s.beat / 4 * 0.9
                vel = 0.55 + 0.1 * s.rng.random()
                for k, m in enumerate(v):
                    sig = s.cached(("ep", m, round(dur, 2), round(vel, 1)), lambda m=m, d=dur, ve=vel: epiano(mtof(m), d, ve, 0.3))
                    s.put("keys", sig, s.time(bar, st) + k * 0.007, 0.3, p=(k - 1.5) * 0.15, human=0.004)
            # ---------------- pad (soft bed), per chord
            for i, (st, sym) in enumerate(chs):
                ln = (chs[i + 1][0] if i + 1 < len(chs) else 16) - st
                v = voice(sym, 51, 70, None, max_notes=4)
                key = ("pad", sym, ln)
                sig = s.cached(key, lambda v=v, ln=ln: pad_chord([mtof(m) for m in v], ln * s.beat / 4, 0.4, 0.9, 500, 1800 if sec in (0, 1) else 2600, seed=len(v)))
                s.put("pad", sig, s.time(bar, st), 0.5, human=0.0, vel_j=0.0)
            # ---------------- guitar chops (B sections + A')
            if sec >= 1:
                for st in (2, 6, 10, 14) if sec != 2 else (2, 6, 10, 14, 15):
                    sym = _chord_at(chs, st)
                    v = voice(sym, 64, 79, None, max_notes=3)
                    for k, m in enumerate(v):
                        sig = s.cached(("gch", m, st % 4), lambda m=m, st=st: guitar(mtof(m), 0.25, 0.7, mute=0.6, seed=m + st))
                        s.put("gtr", sig, s.time(bar, st) + k * 0.006, 0.5, human=0.004)
            # ---------------- starlight twinkles over the A sections (the game's night-sky motif)
            if sec in (0, 2) and b % 2 == 1:
                sym = _chord_at(chs, 8)
                v = voice(sym, 86, 101, None, max_notes=4)
                for k, st in enumerate((8, 11, 14)):
                    m = v[(k + b) % len(v)]
                    sig = s.cached(("tw", m), lambda m=m: fm_bell(mtof(m), 1.4, 0.4, 3.5, 1.0, 3.0, metal=0.15))
                    s.put("bells", sig, s.time(bar, st), 0.07, p=(-0.6, 0.1, 0.6)[k])
            # ---------------- bell arpeggio counterline (B')
            if sec == 3:
                sym = _chord_at(chs, 0)
                v = voice(sym, 79, 96, None, max_notes=4)
                for k, st in enumerate(range(0, 16, 2)):
                    sym = _chord_at(chs, st)
                    v = voice(sym, 79, 96, None, max_notes=4)
                    m = v[k % len(v)] if (bar % 2 == 0) else v[-1 - k % len(v)]
                    sig = s.cached(("bell", m), lambda m=m: fm_bell(mtof(m), 0.9, 0.45, 3.5, 1.3, 4.0))
                    s.put("bells", sig, s.time(bar, st), 0.12, p=0.5 if k % 2 else -0.5)
        mel = _melody(s, mel, bar0)
        lead_notes += mel
        if sec >= 2:
            for st, du, m, v in mel:
                bar = int(st / (4 * s.beat))
                stp = int(round((st / s.beat - bar * 4) * 4))
                sym = _chord_at(_bar_chords((TITLE_A if sec == 2 else TITLE_B)[bar - bar0]), stp)
                harm_notes.append((st, du, _harm_below(m, sym), v * 0.9))
    # ---------------- leads: brass lead + soft-lead doubling an octave up in A' / B'
    _render_lead(s, lead_notes, "lead", "brass", 0.5, 3)
    soft = [n for n in lead_notes if n[0] >= s.time(16, 0)]
    _render_lead(s, soft, "lead2", "soft", 0.32, 4, oct_=12)
    _render_lead(s, harm_notes, "harm", "brass", 0.32, 6)
    return _mix_title(s, name)


def _mix_title(s, name, lead_gain=1.0, tilt=(-0.5, 1.5), cym=0.9):
    circ = True
    kick = s.buses.get("kick", np.zeros((s.n, 2)))
    duck = duck_env(kick, -4.0, 0.003, 0.16, circular=True)[:, None]
    B = s.buses
    out = np.zeros((s.n, 2))
    if "kick" in B:
        k = eq(B["kick"], circ, lo=30, peaks=((60, 2, 1.0), (350, -3, 1.0), (3500, 2, 1.0)))
        out += k * 1.0
    if "snare" in B:
        sn = eq(B["snare"], circ, lo=90, peaks=((200, 1.5, 1.0), (5500, 2, 1.0)))
        sn = reverb_send(sn, IR_PLATE, 0.22, 250, 8000, circ)
        out += sn * 0.85
    drums_ = out.copy()
    if "cym" in B:
        out += eq(B["cym"], circ, lo=400, hi=15000) * cym
    if "perc" in B:
        out += reverb_send(B["perc"], IR_ROOM, 0.25, circular=circ) * 0.9
    out = compress(out, -14, 2.5, 0.012, 0.12, circular=circ)
    out = reverb_send(out, IR_ROOM, 0.08, 300, 7000, circ)
    if "bass" in B:
        bs = eq(B["bass"], circ, lo=32, hi=5000, peaks=((900, 1.5, 1.0),))
        bs = compress(bs, -16, 3, 0.006, 0.1, circular=circ) * duck
        out += mono(bs)[:, None] * np.array([[0.52, 0.52]])
    if "keys" in B:
        k = eq(B["keys"], circ, lo=110, hi=12000, peaks=((2500, 1.0, 1.5),))
        k = tremolo_pan(k, 4.1, 0.25, s.n)
        k = chorus(k, 2.0, 0.5, 0.3, circular=circ)
        k = reverb_send(k, IR_PLATE, 0.22, circular=circ)
        out += k * 0.6
    if "pad" in B:
        p = eq(B["pad"], circ, lo=180, hi=7000) * duck
        p = reverb_send(width(p, 1.3, 200, circ), IR_HALL, 0.4, circular=circ)
        out += p * 0.35
    if "gtr" in B:
        g = haas(mono(B["gtr"]), 14, 0.8, circular=circ)
        g = reverb_send(g, IR_PLATE, 0.18, circular=circ)
        out += g * 0.42
    if "bells" in B:
        bl = delay(B["bells"], s.beat * 0.75, s.beat * 0.5, 0.35, 0.25, circular=circ)
        out += reverb_send(bl, IR_HALL, 0.35, circular=circ) * 0.8
    for ln, g_, wet in (("lead", 0.62, 0.2), ("lead2", 0.38, 0.32), ("harm", 0.34, 0.25)):
        if ln in B:
            L = eq(B[ln], circ, lo=180, hi=11000, peaks=((3000, 1.0, 1.5),))
            L = compress(L, -18, 2.5, 0.01, 0.15, circular=circ)
            L = delay(L, s.beat * 0.75, s.beat * 0.75, 0.3, 0.14, circular=circ)
            L = reverb_send(L, IR_HALL, wet, circular=circ)
            if ln == "harm":
                L = pan(mono(L), -0.25)
            out += L * g_ * lead_gain
    y = master(out, -14.0, -1.3, circular=True, tilt=tilt, verbose=name)
    save_music(name, y)
    return y


def menu_theme(save, name="music_menu"):
    """Relaxed menu loop built on the title's harmony: brushed groove, e-piano, muted guitar,
    glass-bell motif fragments. Sits under navigation without stealing attention."""
    s = Song(92, 16, seed=8, swing=0.1)
    prog = TITLE_A + TITLE_B
    prev_v = None
    motif = [
        "- - - - - - - - Bb5 . . . G5 . . .", "F5 . . . . . . . - - - - - - - -",
        "- - - - - - - - G5 . Bb5 . C6 . . .", "Bb5 . . . . . . . - - - - - - - -",
        "- - - - - - - - Bb5 . . . G5 . . .", "F5 . . . . . . . - - - - D5 . F5 .",
        "G5 . . . . . . . - - - - - - - -", "- - - - - - - - - - - - - - - -",
        "- - - - - - - - Eb6 . . . C6 . . .", "Bb5 . . . . . . . - - - - - - - -",
        "- - - - - - - - D6 . . . Bb5 . . .", "G5 . . . . . . . - - - - - - - -",
        "- - - - - - - - Eb6 . . . C6 . . .", "D6 . . . . . . . F5 . . . . . . .",
        "G5 . . . . . . . E5 . . . . . . .", "- - - - - - - - - - - - - - - -",
    ]
    for bar in range(16):
        chs = _bar_chords(prog[bar])
        for st, v in hits("X . . . . . . . . . x . . . . ."):
            s.put("kick", drum("kick", bar + st, v), s.time(bar, st), 0.7 * v, human=0.002)
        for st, v in hits(". . . . x . . . . . . . x . . o"):
            s.put("snare", drum("rim", bar + st, v), s.time(bar, st), 0.35 * v, human=0.004)
        for st in range(16):
            s.put("cym", drum("shaker", st), s.time(bar, st), 0.09 if st % 2 else 0.14, p=0.3, human=0.006)
        for st, v in hits("x . . . x . . . x . . . x . . ."):
            s.put("cym", drum("pedal", st, v), s.time(bar, st), 0.1, p=-0.3)
        # bass: long, round notes
        for st, tok in ((0, "R"), (7, "R"), (10, "5")):
            sym = _chord_at(chs, st)
            m = _bass_tok(tok, sym)
            ln = {0: 6, 7: 3, 10: 5}[st]
            sig = s.cached(("b", m, ln), lambda m=m, ln=ln: pluck_bass(mtof(m), ln * s.beat / 4 * 0.9, 0.75, 0.35))
            s.put("bass", sig, s.time(bar, st), 0.8)
        # e-piano: lush sustained chords on 1 and the "and" of 2
        for st, ln in ((0, 6), (6, 10)) if len(chs) == 1 else ((0, 8), (8, 8)):
            sym = _chord_at(chs, st)
            v = voice(sym, 57, 77, prev_v, drop_root=False, max_notes=5)
            prev_v = v
            for k, m in enumerate(v):
                sig = s.cached(("ep", m, ln), lambda m=m, ln=ln: epiano(mtof(m), ln * s.beat / 4, 0.55, 0.5, 1.1))
                s.put("keys", sig, s.time(bar, st) + k * 0.012, 0.3, p=(k - 2) * 0.15)
        # muted guitar on the off-beats, sparse
        for st in (6, 14):
            sym = _chord_at(chs, st)
            for k, m in enumerate(voice(sym, 64, 79, None, max_notes=3)):
                sig = s.cached(("g", m), lambda m=m: guitar(mtof(m), 0.22, 0.55, mute=0.7, seed=m))
                s.put("gtr", sig, s.time(bar, st) + k * 0.008, 0.45)
        for i, (st, sym) in enumerate(chs):
            ln = (chs[i + 1][0] if i + 1 < len(chs) else 16) - st
            v = voice(sym, 51, 70, None, max_notes=4)
            sig = s.cached(("pad", sym, ln), lambda v=v, ln=ln: pad_chord([mtof(m) for m in v], ln * s.beat / 4, 0.6, 1.0, 450, 1400, seed=3))
            s.put("pad", sig, s.time(bar, st), 0.45, human=0.0, vel_j=0.0)
        for st, ln, m, v in grid(motif[bar]):
            sig = s.cached(("bell", m), lambda m=m: fm_bell(mtof(m), 1.6, 0.5, 3.5, 1.1, 2.4))
            s.put("bells", sig, s.time(bar, st), 0.2 * v / 0.8, p=0.2)
    return _mix_title(s, name, tilt=(-1.5, 3.5), cym=1.6)


_SAVE_MUSIC = None


def save_music(name, y):
    _SAVE_MUSIC(name, y)


def build(save_sfx, save_music_fn, want):
    global _SAVE_MUSIC
    _SAVE_MUSIC = save_music_fn
    grid_cues(save_sfx, want)
    if any(want(n) for n in ("menu_move", "menu_select", "menu_back", "ui_toggle", "ui_whoosh", "whoosh", "ui_start", "ident")):
        ui_sounds(save_sfx)
    if want("boot_sting"):
        boot_sting(save_sfx)
    if want("music_title"):
        title_theme(save_sfx)
    if want("music_menu"):
        menu_theme(save_sfx)
