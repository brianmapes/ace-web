"""Compare a survey against a converted legacy wave file (<name>.wave.nc)."""
from __future__ import annotations

from collections import defaultdict

import numpy as np
from netCDF4 import Dataset

from .harmonics import to_legacy_order


def load_legacy(path: str) -> dict:
    with Dataset(path) as w:
        w.set_auto_mask(False)
        out = {"lat": w["lat"][:], "lon": w["lon"][:], "ann_coeffs": w["ann_coeffs"][:]}
        for pre in ("real", "imag"):
            for q in ("periods", "dates", "amps", "sigs"):
                out[pre + q] = w[f"{pre}peak{q}"][:]
    return out


def infer_minsig(leg: dict) -> float:
    """The cutoff used for a legacy build: the smallest significance among pixels
    with 2+ peaks (single peaks may be IDL's keep-one quirk), rounded down to 0.05."""
    mins = []
    for pre in ("real", "imag"):
        p, s = leg[pre + "periods"], leg[pre + "sigs"]
        multi = (p != 0).sum(0) >= 2
        sel = (p != 0) & multi[None]
        if sel.any():
            mins.append(s[sel].min())
    return float(np.floor(min(mins) / 0.05 + 1e-6) * 0.05) if mins else 0.8


def compare(result, lat: np.ndarray, leg: dict, polar_cut: float = 85.0) -> dict:
    """Harmonics (amplitude convention detected) and per-pixel peak sets."""
    rep = {}
    if not np.allclose(lat, leg["lat"]):
        raise ValueError("latitudes differ from the legacy file")
    inner = np.abs(lat) < polar_cut
    mine = to_legacy_order(result.harm)[:, inner]
    ac = leg["ann_coeffs"][:, inner]
    ok = np.isfinite(mine).all(0)
    ratio = np.median(np.hypot(ac[0], ac[1])[ok] / np.maximum(np.hypot(mine[0], mine[1])[ok], 1e-30))
    conv = 2.0 if abs(ratio - 2) < 0.01 else 1.0
    rep["amplitude_convention"] = "full" if conv == 2 else "half"
    scale = np.nanmax(np.abs(ac))
    rep["harm_max_reldiff"] = float(np.nanmax(np.abs(ac[:4] - conv * mine[:4])) / scale)
    rep["mean_max_reldiff"] = float(np.nanmax(np.abs(ac[4] - mine[4])) / scale)

    P = result.peaks
    match = total = 0
    amp_d, sig_d, boundary_sigs, examples = [], [], [], []
    for kind, pre in ((0, "real"), (1, "imag")):
        mineset = defaultdict(dict)
        for i in np.nonzero(P["kind"] == kind)[0]:
            key = (round(float(P["period"][i]), 2), int(P["day"][i]))
            mineset[(int(P["ilat"][i]), int(P["ilon"][i]))][key] = (P["amp"][i], P["sig"][i])
        lp, ld, la, ls = (leg[pre + q] for q in ("periods", "dates", "amps", "sigs"))
        for j in np.nonzero(inner)[0]:
            for i in range(lp.shape[2]):
                u = lp[:, j, i] != 0
                lg = {(round(float(a), 2), int(b)): (x, y)
                      for a, b, x, y in zip(lp[u, j, i], ld[u, j, i], la[u, j, i], ls[u, j, i])}
                me = mineset.get((int(j), i), {})
                total += 1
                if lg.keys() == me.keys():
                    match += 1
                    for k in lg:
                        amp_d.append(abs(lg[k][0] - me[k][0]))
                        sig_d.append(abs(lg[k][1] - me[k][1]))
                else:
                    boundary_sigs += [float(me[k][1]) for k in me.keys() - lg.keys()]
                    boundary_sigs += [float(lg[k][1]) for k in lg.keys() - me.keys()]
                    if len(examples) < 5:
                        examples.append({"kind": pre, "ilat": int(j), "ilon": i,
                                         "legacy_only": sorted(lg.keys() - me.keys()),
                                         "new_only": sorted(me.keys() - lg.keys())})
    rep.update({
        "pixels_compared": total, "pixels_matching": match,
        "match_pct": 100.0 * match / max(total, 1),
        "peak_amp_maxdiff": float(max(amp_d)) if amp_d else None,
        "peak_sig_maxdiff": float(max(sig_d)) if sig_d else None,
        "mismatch_peak_sigs": sorted(boundary_sigs)[:20],
        "examples": examples,
    })
    return rep
