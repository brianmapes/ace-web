"""Per-pixel survey: harmonics + wavelet peaks with significance, in batches.

Port of legacy_idl/ace_wavelet_survey.pro + the survey path of ace_wavelet_calc.pro.
"""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from .harmonics import fit_harmonics
from .peaks import find_peaks
from .significance import peak_significance
from .wavelet import paul_daughters, transform

MINSIG_CLEAN = 0.80
MINSIG_IDL = 0.85
REAL, IMAG = 0, 1


@dataclass
class SurveyResult:
    harm: np.ndarray     # (5, nlat, nlon) [mean, a1, b1, a2, b2], full amplitudes
    peaks: dict          # columns: ilat, ilon, kind, period, day, amp, sig (sorted by pixel, kind)
    minsig: float
    idl_compat: bool


def survey(data: np.ndarray, idl_compat: bool = False, minsig: float | None = None,
           nharm: int = 2, batch: int = 1000, progress=None) -> SurveyResult:
    """data: (365, nlat, nlon)."""
    nday, nlat, nlon = data.shape
    minsig = (MINSIG_IDL if idl_compat else MINSIG_CLEAN) if minsig is None else minsig
    scale, period, psi = paul_daughters(nday)
    psi_abs2 = np.abs(psi) ** 2
    ts = data.reshape(nday, -1).T                      # (npix, 365), pixel = ilat*nlon + ilon
    if idl_compat:
        ts = ts.astype(np.float32).astype(np.float64)  # IDL survey works in single precision
    harm = np.full((5, ts.shape[0]), np.nan)
    cols = {k: [] for k in ("pix", "kind", "period", "day", "amp", "sig")}

    for b0 in range(0, ts.shape[0], batch):
        y = ts[b0:b0 + batch]
        finite = np.all(np.isfinite(y), axis=1)
        coeffs, resid = fit_harmonics(np.where(finite[:, None], y, 0.0), nharm)
        coeffs[:, ~finite] = np.nan
        harm[:, b0:b0 + y.shape[0]] = coeffs
        valid = finite & (y.std(axis=1) > 0)           # constant series: no peaks
        if idl_compat:
            resid = resid.astype(np.float32).astype(np.float64)
        vidx = np.nonzero(valid)[0]
        if vidx.size:
            r = resid[vidx]
            wave = transform(r, psi, single=True)
            for kind, part in ((REAL, wave.real), (IMAG, wave.imag)):
                pw = part * part
                p, js, d = find_peaks(pw, period, wrap_period=idl_compat)
                amp = part[p, js, d]
                sig = peak_significance(r, p, d, amp, psi_abs2, js)
                keep = sig >= minsig
                if idl_compat:
                    keep = _idl_keep_first(p, keep)
                cols["pix"].append(b0 + vidx[p[keep]])
                cols["kind"].append(np.full(keep.sum(), kind, np.uint8))
                cols["period"].append(period[js[keep]].astype(np.float32))
                cols["day"].append(d[keep].astype(np.int16))
                cols["amp"].append(amp[keep].astype(np.float32))
                cols["sig"].append(sig[keep].astype(np.float32))
        if progress:
            progress(min(b0 + batch, ts.shape[0]), ts.shape[0])

    cat = {k: np.concatenate(v) if v else np.empty(0) for k, v in cols.items()}
    order = np.lexsort((cat["day"], cat["period"], cat["kind"], cat["pix"]))
    cat = {k: v[order] for k, v in cat.items()}
    pix = cat.pop("pix").astype(np.int64)
    peaks = {"ilat": (pix // nlon).astype(np.int16), "ilon": (pix % nlon).astype(np.int16), **cat}
    peaks["pix_offset"] = np.searchsorted(pix, np.arange(nlat * nlon + 1)).astype(np.int32)
    return SurveyResult(harm.reshape(5, nlat, nlon), peaks, minsig, idl_compat)


def _idl_keep_first(pix: np.ndarray, keep: np.ndarray) -> np.ndarray:
    """IDL: wh = WHERE(sig GE minsig) > 0 -> if a pixel has no significant peak,
    its first in-range peak (lowest scale, then day) is kept anyway."""
    if pix.size == 0:
        return keep
    starts = np.flatnonzero(np.r_[True, pix[1:] != pix[:-1]])
    any_keep = np.maximum.reduceat(keep.astype(np.int8), starts).astype(bool)
    keep = keep.copy()
    keep[starts[~any_keep]] = True
    return keep
