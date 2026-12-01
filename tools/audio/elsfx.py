import numpy as np, soundfile as sf, sys
SR = 44100
out = sys.argv[1]
def t(d): return np.arange(int(SR * d)) / SR
def env(n, a, d):  # attack seconds, exp decay time constant
    x = np.arange(n) / SR
    e = np.minimum(1, x / max(a, 1e-4)) * np.exp(-x / d)
    return e
def onepole_lp(x, fc):
    a = np.exp(-2 * np.pi * np.asarray(fc) / SR) * np.ones_like(x)
    y = np.zeros_like(x); s = 0.0
    for i in range(len(x)): s = (1 - a[i]) * x[i] + a[i] * s; y[i] = s
    return y
def bp(x, fc, q=2.0):
    fc = np.asarray(fc) * np.ones_like(x)
    y = np.zeros_like(x); z1 = z2 = 0.0
    for i in range(len(x)):
        w = 2 * np.pi * fc[i] / SR; al = np.sin(w) / (2 * q); c = np.cos(w)
        b0, b2 = al, -al; a0, a1, a2 = 1 + al, -2 * c, 1 - al
        yi = (b0 * x[i] + z1) / a0
        z1 = 0 * x[i] - a1 / a0 * yi * a0 / a0 + z2 if False else (0 - a1 * yi / 1) / 1
        y[i] = yi
    return y
def svf_bp(x, fc, q=2.0):
    fc = np.asarray(fc) * np.ones_like(x)
    lp = bpv = 0.0; y = np.zeros_like(x); damp = 1 / q
    for i in range(len(x)):
        f = 2 * np.sin(np.pi * min(fc[i], SR / 6) / SR)
        hp = x[i] - lp - damp * bpv
        bpv += f * hp; lp += f * bpv
        y[i] = bpv
    return y
def norm(x, peak=0.89):
    x = x - np.mean(x)
    return x / (np.max(np.abs(x)) + 1e-9) * peak
def fade(x, d=0.02):
    n = int(SR * d); x[-n:] *= np.linspace(1, 0, n); return x

def fire(rng):
    d = 0.42; n = len(t(d)); w = rng.standard_normal(n)
    sweep = np.geomspace(3200, 500, n)
    body = svf_bp(w, sweep, 1.2) * env(n, 0.004, 0.12)
    crack = np.zeros(n)
    for _ in range(40):
        i = rng.integers(0, int(n * 0.9)); L = rng.integers(20, 90)
        crack[i:i + L] += rng.standard_normal(min(L, n - i)) * np.exp(-np.arange(min(L, n - i)) / 15) * rng.uniform(0.3, 1)
    crack *= np.exp(-np.arange(n) / SR / 0.18)
    whoomp = np.sin(2 * np.pi * np.cumsum(np.geomspace(140, 55, n)) / SR) * env(n, 0.006, 0.09)
    return fade(norm(body * 1.0 + crack * 0.35 + whoomp * 0.7))

def thunder(rng):
    d = 0.34; n = len(t(d))
    f = 90 + 60 * np.repeat(rng.uniform(0, 1, n // 300 + 1), 300)[:n]
    ph = np.cumsum(f) / SR
    saw = 2 * (ph % 1) - 1
    buzz = np.tanh(4 * saw * (1 + 0.8 * np.sin(2 * np.pi * 37 * t(d)[:n])))
    gate = (rng.uniform(0, 1, n // 200 + 1) > 0.35).repeat(200)[:n].astype(float)
    hiss = svf_bp(rng.standard_normal(n), 5000, 0.8)
    snap = rng.standard_normal(n) * env(n, 0.0005, 0.008)
    x = (buzz * 0.6 * gate + hiss * 0.5 * gate) * env(n, 0.002, 0.11) + snap * 1.2
    return fade(norm(np.tanh(2.2 * x)))

def void(rng):
    d = 0.55; n = len(t(d)); x = t(d)[:n]
    f = np.geomspace(220, 38, n)
    sub = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.01, 0.22)
    ring = sub * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * x))
    dark = svf_bp(rng.standard_normal(n), np.geomspace(900, 120, n), 1.5) * env(n, 0.003, 0.15)
    suck = svf_bp(rng.standard_normal(n), 2500, 3) * np.clip(1 - x / 0.06, 0, 1) * 0.6
    return fade(norm(np.tanh(1.6 * (ring * 0.9 + dark * 0.6 + suck))))

def wind(rng):
    d = 0.32; n = len(t(d)); x = t(d)[:n]
    c = 700 + 2600 * np.sin(np.pi * np.clip(x / 0.2, 0, 1)) ** 1.5
    sw = svf_bp(rng.standard_normal(n), c, 3.5)
    e = np.sin(np.pi * np.clip(x / 0.26, 0, 1)) ** 2
    whistle = np.sin(2 * np.pi * np.cumsum(c * 0.98) / SR) * e * 0.08
    hit = svf_bp(rng.standard_normal(n), 1800, 1) * env(n, 0.001, 0.02)
    return fade(norm(sw * e + whistle + hit * 0.8))

def ice(rng):
    d = 0.4; n = len(t(d)); y = np.zeros(n)
    for k in range(22):
        i = int(rng.exponential(0.06) * SR) if k else 0
        if i >= n - 10: continue
        f = rng.uniform(2200, 7500); L = n - i; xx = np.arange(L) / SR
        y[i:] += np.sin(2 * np.pi * f * xx) * np.exp(-xx / rng.uniform(0.015, 0.06)) * rng.uniform(0.3, 1)
    crack = svf_bp(rng.standard_normal(n), 4000, 0.7) * env(n, 0.0005, 0.02)
    body = svf_bp(rng.standard_normal(n), 1200, 1.2) * env(n, 0.001, 0.04)
    return fade(norm(y * 0.6 + crack * 1.0 + body * 0.5))

def star(rng):
    d = 0.7; n = len(t(d)); x = t(d)[:n]; y = np.zeros(n)
    base = rng.choice([1046.5, 1174.7, 1318.5])
    for m, a, dec in [(1, 1, 0.35), (2.76, 0.5, 0.2), (5.4, 0.3, 0.12), (8.93, 0.15, 0.07)]:
        y += a * np.sin(2 * np.pi * base * m * x) * np.exp(-x / dec)
    y2 = np.zeros(n); dly = int(0.045 * SR)
    y2[dly:] = 0.6 * np.sin(2 * np.pi * base * 1.5 * x[:n - dly]) * np.exp(-x[:n - dly] / 0.25)
    sh = svf_bp(rng.standard_normal(n), 9000, 2) * env(n, 0.002, 0.15) * 0.25
    tr = svf_bp(rng.standard_normal(n), 2500, 1) * env(n, 0.0005, 0.01)
    return fade(norm((y + y2) * env(n, 0.002, 10) + sh + tr * 0.7))

for name, fn in [("elFire", fire), ("elThunder", thunder), ("elVoid", void), ("elWind", wind), ("elIce", ice), ("elStar", star)]:
    for v in range(3):
        sf.write(f"{out}/sfx_{name}_{v}.wav", fn(np.random.default_rng(100 * v + len(name))), SR, subtype="PCM_16")
print("ok")
