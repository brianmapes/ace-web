"""Annual + semiannual harmonic fit (port of legacy_idl/harmfit2.pro).

Coefficients are FULL amplitudes, in the order [mean, a1, b1, a2, b2]:
    fit(t) = mean + a1 cos(wt) + b1 sin(wt) + a2 cos(2wt) + b2 sin(2wt),
    w = 2 pi / 365, t = day index 0..364 (0 = Jan 1).
(harmfit2 stored half amplitudes in the order [a1/2, b1/2, a2/2, b2/2, mean].)
"""
from __future__ import annotations

import numpy as np

COEF_NAMES = ("mean", "a1", "b1", "a2", "b2")


def fit_harmonics(y: np.ndarray, nharm: int = 2) -> tuple[np.ndarray, np.ndarray]:
    """y: (..., n) with time last. Returns coeffs (5, ...) and residual (..., n)."""
    n = y.shape[-1]
    F = np.fft.rfft(y, axis=-1) / n
    if nharm not in (1, 2):
        raise ValueError("nharm must be 1 or 2")
    coeffs = np.zeros((5,) + y.shape[:-1])  # always 5 slots; a2=b2=0 when nharm=1
    coeffs[0] = F[..., 0].real
    t = np.arange(n) * 2 * np.pi / n
    fit = np.repeat(coeffs[0][..., None], n, axis=-1)
    for k in range(1, nharm + 1):
        a, b = 2 * F[..., k].real, -2 * F[..., k].imag
        coeffs[2 * k - 1], coeffs[2 * k] = a, b
        fit = fit + a[..., None] * np.cos(k * t) + b[..., None] * np.sin(k * t)
    return coeffs, y - fit


def evaluate(coeffs: np.ndarray, n: int = 365) -> np.ndarray:
    """Rebuild the fit, (5, ...) -> (..., n)."""
    t = np.arange(n) * 2 * np.pi / n
    c = np.moveaxis(coeffs, 0, -1)[..., None]
    return (c[..., 0, :] + c[..., 1, :] * np.cos(t) + c[..., 2, :] * np.sin(t)
            + c[..., 3, :] * np.cos(2 * t) + c[..., 4, :] * np.sin(2 * t))


def to_legacy_order(coeffs: np.ndarray) -> np.ndarray:
    """[mean,a1,b1,a2,b2] full -> harmfit2 [a1,b1,a2,b2,mean] half amplitudes."""
    return np.stack([coeffs[1] / 2, coeffs[2] / 2, coeffs[3] / 2, coeffs[4] / 2, coeffs[0]])
