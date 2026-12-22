"""Box-mean time series from a store, with the same cell selection and
cos(lat) weighting as the web app (web/js/data.js boxCells / boxSeries)."""
from __future__ import annotations

import numpy as np
import zarr


def box_cells(lat: np.ndarray, lon: np.ndarray, box) -> tuple[list[int], list[int]]:
    la0, la1, lo0, lo1 = box
    lats = [j for j in range(lat.size)
            if min(la0, la1) - 1e-6 <= lat[j] <= max(la0, la1) + 1e-6]
    nlon = lon.size
    dlon = (lon[-1] - lon[0]) / (nlon - 1) if nlon > 1 else 360.0
    is_global = abs(dlon * nlon - 360) < 1e-3 * 360
    a, b = min(lo0, lo1), max(lo0, lo1)
    lons, seen = [], set()
    k = int(np.ceil((a - lon[0]) / dlon - 1e-6))
    while lon[0] + k * dlon <= b + 1e-6:
        i = k % nlon
        if (is_global or 0 <= k < nlon) and i not in seen:
            seen.add(i)
            lons.append(i)
        k += 1
    return lats, lons


def box_series(group, box) -> np.ndarray:
    """group: an opened zarr group for one dataset. Returns (365,) float64."""
    lat = group["lat"][:].astype(np.float64)
    lon = group["lon"][:].astype(np.float64)
    lats, lons = box_cells(lat, lon, box)
    if not lats or not lons:
        raise ValueError(f"box {box} contains no grid cells")
    ts = group["clim_ts"].oindex[lats, lons, :].astype(np.float64)   # (nla, nlo, 365)
    w = np.cos(np.deg2rad(lat[lats]))[:, None, None] * np.ones((1, len(lons), 1))
    ok = np.isfinite(ts)
    num = np.where(ok, ts * w, 0).sum((0, 1))
    den = np.where(ok, w, 0).sum((0, 1))
    with np.errstate(invalid="ignore"):
        return num / den


def open_dataset_group(store: str, name: str):
    return zarr.open_group(store, mode="r")[name]


# ---------------------------------------------------------------- EOF over a box
# Same steps as web/js/analysis/eof.js (prepareEOF + eofModes); see the comments
# there. The window is the interval's centre +/- 1.5 span (3*span days, at most 365).

MAX_EOF_CELLS = 250


def interval_days(centre: int, span: int) -> np.ndarray:
    n = max(1, min(365, int(span)))
    start = int(np.floor(centre - (n - 1) / 2 + 0.5))      # JS Math.round
    return (start + np.arange(n)) % 365


def box_block(group, box):
    lat = group["lat"][:].astype(np.float64)
    lon = group["lon"][:].astype(np.float64)
    lats, lons = box_cells(lat, lon, box)
    if not lats or not lons:
        raise ValueError(f"box {box} contains no grid cells")
    ts = group["clim_ts"].oindex[lats, lons, :].astype(np.float64)
    return lat, lon, lats, lons, ts


def deviations(group, lats, lons, ts, nharm):
    h = group["harm"].oindex[:, lats, lons].astype(np.float64)    # (5, nla, nlo)
    t = np.arange(365)
    w = 2 * np.pi / 365
    fit = h[0][..., None] + h[1][..., None] * np.cos(w * t) + h[2][..., None] * np.sin(w * t)
    if nharm == 2:
        fit = fit + h[3][..., None] * np.cos(2 * w * t) + h[4][..., None] * np.sin(2 * w * t)
    return ts - fit


def reduce_cells(lat, lats, ts, max_cells=MAX_EOF_CELLS):
    """Block-average (nla, nlo, 365) by a factor f in both directions so at most
    max_cells blocks remain; cos(lat)-weighted, NaN-aware. Returns
    (blocks (nb, 365), block_lat (nb,), f, (nby, nbx))."""
    nla, nlo, _ = ts.shape
    f = 1
    while -(-nla // f) * -(-nlo // f) > max_cells:
        f += 1
    nby, nbx = -(-nla // f), -(-nlo // f)
    cl = np.cos(np.deg2rad(lat[lats]))
    out = np.full((nby * nbx, 365), np.nan)
    blat = np.zeros(nby * nbx)
    for by in range(nby):
        rows = slice(by * f, min(nla, by * f + f))
        w_rows = cl[rows]
        bl = float((w_rows * lat[lats][rows]).sum() / w_rows.sum())
        for bx in range(nbx):
            cols = slice(bx * f, min(nlo, bx * f + f))
            x = ts[rows, cols, :]
            w = np.broadcast_to(w_rows[:, None, None], x.shape)
            ok = np.isfinite(x)
            num = np.where(ok, x * w, 0).sum((0, 1))
            den = np.where(ok, w, 0).sum((0, 1))
            with np.errstate(invalid="ignore", divide="ignore"):
                out[by * nbx + bx] = np.where(den > 0, num / den, np.nan)
            blat[by * nbx + bx] = bl
    return out, blat, f, (nby, nbx)


def eof_modes(Z, blat, nmodes=3):
    """Z: (nc, nt) with complete rows. Returns list of dicts {frac, pc, map}
    and the index of kept cells."""
    keep = np.all(np.isfinite(Z), axis=1)
    Zk = Z[keep]
    Zk = Zk - Zk.mean(axis=1, keepdims=True)
    nc, nt = Zk.shape
    sw = np.sqrt(np.cos(np.deg2rad(blat[keep])))
    Zw = Zk * sw[:, None]
    if nc <= nt:
        C = Zw @ Zw.T / (nt - 1)
        vals, vecs = np.linalg.eigh(C)
        order = np.argsort(vals)[::-1]
        E = vecs[:, order]
    else:
        C = Zw.T @ Zw / (nt - 1)
        vals, vecs = np.linalg.eigh(C)
        order = np.argsort(vals)[::-1]
        E = Zw @ vecs[:, order]
        E = E / np.maximum(np.linalg.norm(E, axis=0), 1e-300)
    vals = vals[order]
    total = np.trace(C)
    cl = np.cos(np.deg2rad(blat[keep]))
    modes = []
    for k in range(min(nmodes, nc, nt)):
        pc = E[:, k] @ Zw
        sd = pc.std(ddof=1)
        pcs = pc / sd if sd > 0 else pc * 0
        m = Zk @ pcs / (nt - 1)
        if (m * cl).sum() < 0:
            m, pcs = -m, -pcs
        modes.append({"frac": float(vals[k] / total) if total > 0 else 0.0, "pc": pcs, "map": m})
    return modes, keep


def box_eof(group, box, centre, span, nharm=2, field="dev", nmodes=3):
    lat, lon, lats, lons, ts = box_block(group, box)
    if field == "dev":
        ts = deviations(group, lats, lons, ts, nharm)
    blocks, blat, f, shape = reduce_cells(lat, lats, ts)
    days = interval_days(centre, 3 * span)
    modes, keep = eof_modes(blocks[:, days], blat, nmodes)
    return {"days": days, "factor": f, "shape": shape, "keep": keep, "modes": modes}
