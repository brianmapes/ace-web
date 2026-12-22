"""`aceprep export-test`: reference answers for the web app's test page
(web/tests.html). For a few boxes: the box series, harmonics and the full
peak list from the Python survey, plus the stored peaks of one-cell boxes."""
from __future__ import annotations

import json
import os

import numpy as np

from .box import box_cells, box_eof, box_series, open_dataset_group
from .survey import survey

DEFAULT_CASES = [
    ("uwnd.200.NCEP", [15, 20, 70, 75], "Arabian Sea / Mumbai box"),
    ("uwnd.200.NCEP", [-10, 10, 170, 200], "box crossing the dateline"),
    ("uwnd.200.NCEP", [40, 40, 270, 270], "single cell"),
    ("uwnd.200.NCEP", [65, 80, 0, 357.5], "polar cap, all longitudes"),
    ("precip.0.CMAP", [8.75, 23.75, 71.25, 88.75], "India rainfall box"),
    ("precip.0.CMAP", [31.25, 31.25, 131.25, 131.25], "single cell, southern Japan"),
]


# EOF cases: (dataset, box, interval [centre, span], field, nharm, label)
EOF_CASES = [
    ("precip.0.CMAP", [-31.25, 41.25, 61.25, 148.75], [150, 40], "dev", 2, "Indian Ocean-W Pacific, reduced 3x3"),
    ("uwnd.200.NCEP", [15, 20, 70, 75], [181, 41], "dev", 2, "9 cells, space covariance"),
    ("precip.0.CMAP", [-8.75, 11.25, 61.25, 101.25], [100, 20], "total", 1, "153 cells x 60 days, time covariance"),
]


def export_eof(store, cases=EOF_CASES):
    out = []
    for name, box, interval, field, nharm, label in cases:
        g = open_dataset_group(store, name)
        r = box_eof(g, box, interval[0], interval[1], nharm=nharm, field=field)
        out.append({
            "name": name, "box": box, "int": interval, "field": field, "nharm": nharm, "label": label,
            "factor": r["factor"], "nkeep": int(r["keep"].sum()), "days": [int(d) for d in r["days"]],
            "modes": [{"frac": m["frac"], "pc": [float(v) for v in m["pc"]],
                       "map": _map_full(m["map"], r["keep"])} for m in r["modes"]],
        })
    return out


def _map_full(m, keep):
    full = [None] * keep.size
    for v, k in zip(m, np.flatnonzero(keep)):
        full[int(k)] = float(v)
    return full


def export(store: str, out: str, cases=DEFAULT_CASES, nharm: int = 2) -> dict:
    results = []
    for name, box, label in cases:
        g = open_dataset_group(store, name)
        y = box_series(g, box)
        r = survey(y.reshape(365, 1, 1), nharm=nharm)
        P = r.peaks
        case = {
            "name": name, "box": box, "label": label, "nharm": nharm,
            "series": [float(v) for v in y],
            "coeffs": [float(v) for v in r.harm[:, 0, 0]],
            "peaks": [{"kind": int(k), "period": float(p), "day": int(d), "amp": float(a), "sig": float(s)}
                      for k, p, d, a, s in zip(P["kind"], P["period"], P["day"], P["amp"], P["sig"])],
        }
        lat, lon = g["lat"][:], g["lon"][:]
        lats, lons = box_cells(lat, lon, box)
        if len(lats) == 1 and len(lons) == 1:      # stored per-pixel peaks for the self-check
            p = lats[0] * lon.size + lons[0]
            off = g["peaks/pix_offset"][p:p + 2]
            sl = slice(int(off[0]), int(off[1]))
            case["stored_peaks"] = [
                {"kind": int(k), "period": float(pp), "day": int(d), "amp": float(a), "sig": float(s)}
                for k, pp, d, a, s in zip(g["peaks/kind"][sl], g["peaks/period"][sl], g["peaks/day"][sl],
                                          g["peaks/amp"][sl], g["peaks/sig"][sl])]
        results.append(case)
    doc = {"about": "Reference answers from aceprep (Python) for web/tests.html", "cases": results,
           "eof_cases": export_eof(store)}
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with open(out, "w") as f:
        json.dump(doc, f)
    return doc
