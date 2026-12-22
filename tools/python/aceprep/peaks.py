"""Local maxima of wavelet Re^2 and Im^2 (ace_wavelet_calc.pro, 'FIND WAVELET POWER PEAKS').

A point is a peak when it is >= all 8 neighbours in (scale, day). The day axis
always wraps (the climatological year is periodic). IDL's SHIFT also wrapped the
scale axis; with the 10-180 day period window that never affects a kept peak,
but wrap_period=True reproduces it anyway.
"""
from __future__ import annotations

import numpy as np

MINPERIOD, MAXPERIOD = 10.0, 180.0


def find_peaks(power: np.ndarray, period: np.ndarray, wrap_period: bool = False,
               minperiod: float = MINPERIOD, maxperiod: float = MAXPERIOD):
    """power: (npix, nscale, nday). Returns (pix, iscale, day) int arrays,
    ordered by pixel, then scale, then day (IDL's WHERE order within a pixel)."""
    p = power
    if not wrap_period:
        pad = np.full(p.shape[:1] + (1,) + p.shape[2:], -np.inf, dtype=p.dtype)
        q = np.concatenate([pad, p, pad], axis=1)
    else:
        q = np.concatenate([p[:, -1:], p, p[:, :1]], axis=1)
    is_peak = np.ones(p.shape, bool)
    for ds in (-1, 0, 1):
        rows = q[:, 1 + ds: 1 + ds + p.shape[1]]
        for dd in (-1, 0, 1):
            if ds == 0 and dd == 0:
                continue
            is_peak &= p >= np.roll(rows, -dd, axis=2)
    inrange = (period >= minperiod) & (period <= maxperiod)
    is_peak &= inrange[None, :, None]
    pix, iscale, day = np.nonzero(is_peak)
    return pix, iscale, day
