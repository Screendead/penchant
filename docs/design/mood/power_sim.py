"""Recovery of planted lag-1 edges by per-target least squares + Benjamini-Hochberg.

Private design aid for engine.md (never copy into the public repo).
Usage: python3 power_sim.py [reps]
"""
import sys
import numpy as np

from math import lgamma, exp, log


def _betacf(a, b, x):
    tiny = 1e-300
    c, d = 1.0, 1.0 - (a + b) * x / (a + 1.0)
    d = 1.0 / (d if abs(d) > tiny else tiny)
    h = d
    for m in range(1, 300):
        m2 = 2 * m
        aa = m * (b - m) * x / ((a + m2 - 1) * (a + m2))
        d = 1.0 + aa * d
        d = 1.0 / (d if abs(d) > tiny else tiny)
        c = 1.0 + aa / c
        c = c if abs(c) > tiny else tiny
        h *= d * c
        aa = -(a + m) * (a + b + m) * x / ((a + m2) * (a + m2 + 1))
        d = 1.0 + aa * d
        d = 1.0 / (d if abs(d) > tiny else tiny)
        c = 1.0 + aa / c
        c = c if abs(c) > tiny else tiny
        delta = d * c
        h *= delta
        if abs(delta - 1.0) < 1e-12:
            break
    return h


def _betai(a, b, x):
    if x <= 0:
        return 0.0
    if x >= 1:
        return 1.0
    front = exp(lgamma(a + b) - lgamma(a) - lgamma(b) + a * log(x) + b * log(1 - x))
    if x < (a + 1) / (a + b + 2):
        return front * _betacf(a, b, x) / a
    return 1.0 - front * _betacf(b, a, 1 - x) / b


def two_sided(t, df):
    """Exact two-sided Student t p-value."""
    return _betai(df / 2.0, 0.5, df / (df + t * t))


def person(rng, n_nodes, days, edges, confounded):
    """Simulate one person: AR(1) nodes, planted lag-1 edges, weekend shift, one hidden driver."""
    burn = 60
    total = days + burn
    x = np.zeros((total, n_nodes))
    hidden = np.zeros(total)
    weekend = (np.arange(total) % 7 >= 5).astype(float)
    b = np.zeros((n_nodes, n_nodes))  # b[target, source]
    for (s, t, w) in edges:
        b[t, s] = w
    for d in range(1, total):
        hidden[d] = 0.5 * hidden[d - 1] + rng.normal()
        x[d] = 0.3 * x[d - 1] + b @ x[d - 1] + rng.normal(size=n_nodes)
        x[d, :4] += 0.5 * weekend[d]
        for c in confounded:
            x[d, c] += 0.4 * hidden[d]
    return x[burn:], weekend[burn:]


def fit(x, weekend, missing_cols, rng):
    days, n = x.shape
    obs = x.copy()
    for c in missing_cols:  # 15% of days missing in "Health" columns
        gone = rng.random(days) < 0.15
        obs[gone, c] = np.nan
    lag = obs[:-1]
    now = obs[1:]
    lag_filled = np.where(np.isnan(lag), np.nanmean(lag, axis=0), lag)
    trend = np.linspace(-1, 1, days - 1)
    design = np.column_stack([np.ones(days - 1), weekend[1:], trend, lag_filled])
    pvals = {}
    for t in range(n):
        keep = ~np.isnan(now[:, t])
        a, y = design[keep], now[keep, t]
        df = a.shape[0] - a.shape[1]
        if df < 5:
            continue
        gram_inv = np.linalg.inv(a.T @ a)
        beta = gram_inv @ a.T @ y
        resid = y - a @ beta
        s2 = resid @ resid / df
        se = np.sqrt(s2 * np.diag(gram_inv))
        for s in range(n):
            if s == t:
                continue
            j = 3 + s
            pvals[(s, t)] = (two_sided(beta[j] / se[j], df), beta[j])
    return pvals


def bh(pvals, q):
    items = sorted(pvals.items(), key=lambda kv: kv[1][0])
    m = len(items)
    cut = 0
    for i, (_, (p, _)) in enumerate(items, 1):
        if p <= q * i / m:
            cut = i
    return {k for k, _ in items[:cut]}


def run(n_nodes, days, reps, seed):
    rng = np.random.default_rng(seed)
    sizes = [0.15, 0.25, 0.40]
    found = {w: 0 for w in sizes}
    planted = {w: 0 for w in sizes}
    false_share, shown, sign_ok, sign_n, hidden_hits = [], [], 0, 0, 0
    for _ in range(reps):
        # 12 edges, 4 of each size, including two feedback loops (0<->1, 2<->3)
        pairs = [(0, 1), (1, 0), (2, 3), (3, 2)]
        while len(pairs) < 12:
            s, t = rng.integers(0, 14, 2)  # planted among the first 14 nodes
            if s != t and (s, t) not in pairs:
                pairs.append((int(s), int(t)))
        signs = rng.choice([-1, 1], 12)
        edges = [(s, t, signs[i] * sizes[i % 3]) for i, (s, t) in enumerate(pairs)]
        truth = {(s, t): w for s, t, w in edges}
        confounded = (12, 13)
        x, weekend = person(rng, n_nodes, days, edges, confounded)
        pv = fit(x, weekend, missing_cols=(4, 5, 6, 7), rng=rng)
        hits = bh(pv, 0.1)
        for k, w in truth.items():
            planted[abs(w)] += 1
            if k in hits:
                found[abs(w)] += 1
                sign_n += 1
                sign_ok += int(np.sign(pv[k][1]) == np.sign(w))
        wrong = [k for k in hits if k not in truth]
        hidden_hits += sum(1 for k in wrong if set(k) == set(confounded))
        shown.append(len(hits))
        false_share.append(len(wrong) / len(hits) if hits else 0.0)
    recall = {w: found[w] / planted[w] for w in sizes}
    return recall, float(np.mean(false_share)), float(np.mean(shown)), sign_ok / max(sign_n, 1), hidden_hits / reps


if __name__ == "__main__":
    reps = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    print("nodes days | recall b=0.15 0.25 0.40 | mean false share | mean shown | sign ok | hidden-driver false edges per person")
    for n_nodes in (14, 21, 40):
        for days in (90, 180, 365):
            r, fdp, shown, sign, hid = run(n_nodes, days, reps, seed=20261215)
            print(f"{n_nodes:5d} {days:4d} | {r[0.15]:.2f} {r[0.25]:.2f} {r[0.40]:.2f} | {fdp:.3f} | {shown:.1f} | {sign:.3f} | {hid:.2f}")
