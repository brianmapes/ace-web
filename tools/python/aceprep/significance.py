"""Local red-noise significance of wavelet peaks (ace_wavelet_calc.pro, 'significance OF peaks').

For a peak at day d and scale s on residual series x:
  window   = days d-45 .. d+45 (91 days, periodic year)
  lag1     = 0.5 * (corr(x_w, x_{w-1}) + sqrt(max(corr(x_w, x_{w-2}), 0))), capped at 0.995
  red(k)   = (1 - a^2) / (1 - 2 a cos(k dt) + a^2)
  theor    = var_w * sum_k |psi_s(k)|^2 red(k) / n        (var_w = sample variance, n-1)
  sig      = chi2_1 CDF(amp^2 / theor) = erf(sqrt(x / 2))
"""
from __future__ import annotations

import numpy as np
from scipy.special import erf

from .wavelet import wavenumbers

LAGWIN = 90
HALF = LAGWIN // 2


def _rowcorr(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    a = a - a.mean(axis=1, keepdims=True)
    b = b - b.mean(axis=1, keepdims=True)
    with np.errstate(invalid="ignore", divide="ignore"):
        return (a * b).sum(1) / np.sqrt((a * a).sum(1) * (b * b).sum(1))


def peak_significance(resid: np.ndarray, pix: np.ndarray, day: np.ndarray,
                      amp: np.ndarray, psi_abs2: np.ndarray, iscale: np.ndarray,
                      chunk: int = 20000) -> np.ndarray:
    """resid (npix, n); per-peak pix, day, amp, iscale; psi_abs2 = |psi_fft|^2 (nscale, n)."""
    n = resid.shape[1]
    off = np.arange(-HALF, HALF + 1)
    cosk = np.cos(wavenumbers(n))
    out = np.empty(pix.size, dtype=np.float64)
    for s in range(0, pix.size, chunk):
        sl = slice(s, s + chunk)
        p, d = pix[sl], day[sl]
        idx = (d[:, None] + off[None, :]) % n
        x0 = resid[p[:, None], idx]
        x1 = resid[p[:, None], (idx - 1) % n]
        x2 = resid[p[:, None], (idx - 2) % n]
        r1, r2 = _rowcorr(x0, x1), _rowcorr(x0, x2)
        lag1 = np.minimum(0.5 * (r1 + np.sqrt(np.maximum(r2, 0.0))), 0.995)
        a = lag1[:, None]
        red = (1 - a**2) / (1 - 2 * a * cosk[None, :] + a**2)
        theor = (psi_abs2[iscale[sl]] * red).sum(1) / n
        theor *= x0.var(axis=1, ddof=1)
        with np.errstate(invalid="ignore", divide="ignore"):
            out[sl] = erf(np.sqrt(amp[sl].astype(np.float64) ** 2 / theor / 2))
    return out
