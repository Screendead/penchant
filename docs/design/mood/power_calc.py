"""Smallest partial correlation found with 80% power, for a group test over several kernels.

Private design aid for engine.md (never copy into the public repo).
A pair is tested by a chi-square with `kernels` degrees of freedom (large-sample form of the F test);
the true effect sits on one kernel. Critical values and power are by Monte Carlo.
"""
import numpy as np

rng = np.random.default_rng(20261215)
DRAWS = 2_000_000


def needed_r(tests, true_links, days, held_fixed, kernels, q=0.1, power=0.8):
    p = q * true_links / tests
    resid_df = days - held_fixed - kernels - 1
    if resid_df < 10:
        return p, resid_df, None
    null = rng.chisquare(kernels, DRAWS)
    crit = np.quantile(null, 1 - p)
    rest = rng.chisquare(kernels - 1, DRAWS) if kernels > 1 else 0.0
    z = rng.normal(size=DRAWS)
    lo, hi = 0.0, 80.0
    for _ in range(30):  # bisect the noncentrality
        mid = (lo + hi) / 2
        got = np.mean((z + np.sqrt(mid)) ** 2 + rest > crit)
        lo, hi = (mid, hi) if got < power else (lo, mid)
    lam = (lo + hi) / 2
    f2 = lam / resid_df
    return p, resid_df, float(np.sqrt(f2 / (1 + f2)))


if __name__ == "__main__":
    rows = [
        ("as first written: 21 nodes, 6 kernels, yesterday of every node + 9 held fixed", 400, 30, 6),
        ("joint, 3 kernels", 400, 30, 3),
        ("staged start: 2 kernels, 14 held fixed (today's style of adjustment)", 400, 14, 2),
        ("one kernel, 14 held fixed", 400, 14, 1),
    ]
    for label, tests, held, kernels in rows:
        print(label)
        for days in (90, 180, 365):
            p, df, r = needed_r(tests, 20, days, held, kernels)
            print(f"   {days} days: residual df {df}, partial r >= {'n/a' if r is None else f'{r:.2f}'}")
