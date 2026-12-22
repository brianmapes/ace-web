"""Paul (m=4) continuous wavelet transform of a periodic 365-day series.

Port of legacy_idl/wavelet.pro (Torrence & Compo 1998) with ACE's settings:
dt=1 day, s0=2 dt, dj=1/8, J=fix(log2(n dt/s0)/dj), no padding.
IDL: yfft = FFT(y,-1) (x 1/n); wave = FFT(yfft*psi,+1) (no 1/n)
 =>  numpy: wave = ifft(fft(y) * psi).
"""
from __future__ import annotations

from math import factorial

import numpy as np

M = 4
DJ = 0.125
DT = 1.0
S0 = 2 * DT
FOURIER_FACTOR = 4 * np.pi / (2 * M + 1)
CDELTA = 1.132
PSI0 = 2.0**M * factorial(M) / np.sqrt(np.pi * factorial(2 * M))


def wavenumbers(n: int) -> np.ndarray:
    """k array of wavelet.pro, Eqn (5): 2 pi * fftfreq(n) / dt."""
    return 2 * np.pi * np.fft.fftfreq(n, d=DT)


def scales_periods(n: int = 365) -> tuple[np.ndarray, np.ndarray]:
    J = int(np.log2(n * DT / S0) / DJ)
    scale = S0 * 2.0 ** (np.arange(J + 1) * DJ)
    return scale, scale * FOURIER_FACTOR


def paul_fft(scale, k: np.ndarray) -> np.ndarray:
    """Paul daughter in Fourier space; scale may be an array -> (nscale, n)."""
    scale = np.atleast_1d(np.asarray(scale, dtype=np.float64))[:, None]
    n = k.size
    dt = 2 * np.pi / (n * k[1])
    norm = np.sqrt(2 * np.pi * scale / dt) * (2.0**M / np.sqrt(M * factorial(2 * M - 1)))
    sk = scale * np.where(k > 0, k, 0.0)
    expnt = -sk
    with np.errstate(over="ignore", under="ignore"):
        psi = norm * sk**M * np.exp(np.maximum(expnt, -100.0)) * (expnt > -100)
    return psi * (k > 0)


def paul_daughters(n: int = 365):
    """(scale, period, psi_fft (nscale, n))."""
    scale, period = scales_periods(n)
    return scale, period, paul_fft(scale, wavenumbers(n))


def transform(resid: np.ndarray, psi: np.ndarray, single: bool = True) -> np.ndarray:
    """resid (npix, n) -> wave (npix, nscale, n) complex.

    The mean of each series is removed first, as wavelet.pro does.
    single=True rounds to complex64, as IDL stores WAVE in a COMPLEXARR.
    """
    y = resid - resid.mean(axis=-1, keepdims=True)
    yf = np.fft.fft(y, axis=-1)
    wave = np.fft.ifft(yf[:, None, :] * psi[None, :, :], axis=-1)
    return wave.astype(np.complex64) if single else wave
