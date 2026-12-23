"""Interannual store: each year's daily values beside a dataset's climatology.

ace_store/<name>/interann/data  (lat, lon, year, 365) float32, chunks (8, 8, nyear, 365)
ace_store/<name>/interann/years (year,) int32

- Same grid as the dataset (lat ascending, lon as in <name>/lon); input files on any
  grid order are matched to it cell by cell (an error if a cell is missing).
- Day index 0 = 1 January, 365 days a year: 29 February is dropped, as in clim_ts.
- Values are the data themselves, not anomalies. The app subtracts the dataset's own
  harmonic fit (harm), so the climatology should be built from the same years.
- One chunk is a column of 8 x 8 cells holding every day of every year, so a box
  fetches a few chunks.

The catalog entry gains "interann": {"years": [first, last], "nyears": n}.
`aceprep build` replaces the whole dataset group, so rerun `aceprep interann` after it.
"""
from __future__ import annotations

import os
import sys

import numpy as np
import zarr
from netCDF4 import Dataset, num2date

from .io import LAT_NAMES, LON_NAMES, guess_var
from .store import GZ, _update_catalog, read_catalog

NDAYS = 365
CHUNK = 8
_CUM = np.cumsum([0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30])   # day index of the 1st of each month


def _coord(ds, names):
    for n in names:
        if n in ds.variables:
            v = ds.variables[n]
            return v.dimensions[0], np.asarray(v[:], dtype=np.float64)
    raise ValueError(f"no coordinate variable among {names}")


def _scan(path, var):
    """Dimensions, grid and dates (year, day index; Feb 29 -> -1) of one file."""
    with Dataset(path) as ds:
        var = var or guess_var(ds)
        v = ds.variables[var]
        latd, lat = _coord(ds, LAT_NAMES)
        lond, lon = _coord(ds, LON_NAMES)
        dims = list(v.dimensions)
        tdims = [d for d in dims if d not in (latd, lond) and ds.dimensions[d].size > 1]
        if len(tdims) != 1:
            raise ValueError(f"{path}: expected one time dimension besides lat/lon, got {tdims}")
        td = tdims[0]
        tv = ds.variables[td]
        dates = num2date(tv[:], tv.units, getattr(tv, "calendar", "standard"))
        ym = np.array([[d.year, d.month, d.day] for d in np.atleast_1d(dates)])
        doy = _CUM[ym[:, 1] - 1] + ym[:, 2] - 1
        doy[(ym[:, 1] == 2) & (ym[:, 2] == 29)] = -1
        units = str(getattr(v, "units", "unknown"))
        return dict(path=path, var=var, dims=dims, latd=latd, lond=lond, td=td,
                    lat=lat, lon=lon, year=ym[:, 0], doy=doy, units=units)


def _match(target, source, tol, periodic=False):
    """Index into source for each target coordinate (error if any is missing)."""
    s = np.mod(source, 360.0) if periodic else source
    t = np.mod(target, 360.0) if periodic else target
    d = np.abs(t[:, None] - s[None, :])
    if periodic:
        d = np.minimum(d, 360.0 - d)
    i = d.argmin(1)
    bad = d[np.arange(t.size), i] > tol
    if bad.any():
        raise ValueError(f"input grid lacks {bad.sum()} of the dataset's cells, e.g. {target[bad][:3]}")
    return i


def write_interann(store: str, name: str, files: list[str], var: str | None = None,
                   round_to: float | None = None, min_days: int = NDAYS,
                   max_bytes: float = 2e9, log=print) -> dict:
    store = os.path.expanduser(store)
    root = zarr.open_group(store, mode="a", zarr_format=3)
    if name not in root:
        raise SystemExit(f"{name} is not in {store}: run aceprep build first")
    g = root[name]
    lat = np.asarray(g["lat"][:], np.float64)
    lon = np.asarray(g["lon"][:], np.float64)
    nlat, nlon = lat.size, lon.size
    dlat = np.median(np.diff(lat)) if nlat > 1 else 1.0
    dlon = np.median(np.diff(lon)) if nlon > 1 else 1.0

    infos = [_scan(os.path.expanduser(f), var) for f in sorted(files)]
    count = {}
    for f in infos:
        for y, d in zip(f["year"], f["doy"]):
            if d >= 0:
                count[int(y)] = count.get(int(y), 0) + 1
    years = sorted(y for y, n in count.items() if n >= min_days)
    dropped = sorted(set(count) - set(years))
    if dropped:
        log(f"  skipping years with fewer than {min_days} days: {dropped}")
    if not years:
        raise SystemExit("no complete years in the input")
    yi = {y: k for k, y in enumerate(years)}
    ny = len(years)
    for f in infos:
        f["ilat"] = _match(lat, f["lat"], 0.01 * abs(dlat))
        f["ilon"] = _match(lon, f["lon"], 0.01 * abs(dlon), periodic=True)

    if "interann" in g:
        del g["interann"]
    ig = g.create_group("interann")
    yarr = ig.create_array(name="years", shape=(ny,), dtype="int32", chunks=(ny,), compressors=GZ,
                           dimension_names=["year"], fill_value=0)
    yarr[...] = np.array(years, np.int32)
    units = infos[0]["units"]
    arr = ig.create_array(name="data", shape=(nlat, nlon, ny, NDAYS), dtype="float32",
                          chunks=(CHUNK, CHUNK, ny, NDAYS), compressors=GZ,
                          dimension_names=["lat", "lon", "year", "day"], fill_value=np.nan)
    arr.attrs.update({
        "units": units,
        "description": "daily values for each year; day 0 = 1 Jan, Feb 29 dropped; not anomalies",
        "sources": [os.path.basename(f["path"]) for f in infos],
        **({"rounded_to": round_to} if round_to else {}),
    })

    per_row = nlon * ny * NDAYS * 4
    band = max(CHUNK, int(max_bytes // per_row) // CHUNK * CHUNK)
    for r0 in range(0, nlat, band):
        r1 = min(nlat, r0 + band)
        buf = np.full((r1 - r0, nlon, ny, NDAYS), np.nan, np.float32)
        for f in infos:
            rows = f["ilat"][r0:r1]
            lo_, hi_ = int(rows.min()), int(rows.max()) + 1
            with Dataset(f["path"]) as ds:
                v = ds.variables[f["var"]]
                v.set_auto_maskandscale(True)
                sl = [slice(None)] * len(f["dims"])
                sl[f["dims"].index(f["latd"])] = slice(lo_, hi_)
                blk = v[tuple(sl)]
                blk = np.ma.filled(np.ma.asarray(blk, dtype=np.float32), np.nan)
                main = (f["td"], f["latd"], f["lond"])
                extra = tuple(i for i, d in enumerate(f["dims"]) if d not in main)   # singleton axes, e.g. level
                if extra:
                    blk = blk.squeeze(axis=extra)
                order = [d for d in f["dims"] if d in main]
                blk = np.transpose(blk, [order.index(f["td"]), order.index(f["latd"]), order.index(f["lond"])])
                blk = blk[:, rows - lo_][:, :, f["ilon"]]                   # (time, band rows, nlon)
            for t, (y, d) in enumerate(zip(f["year"], f["doy"])):
                if d >= 0 and int(y) in yi:
                    buf[:, :, yi[int(y)], d] = blk[t]
        if round_to:
            buf = (np.round(buf / round_to) * round_to).astype(np.float32)
        arr[r0:r1] = buf
        log(f"  rows {r0}-{r1 - 1} of {nlat} written")

    entry = next((d for d in read_catalog(store) if d["name"] == name), None)
    if entry is None:
        raise SystemExit(f"{name} missing from catalog.json")
    entry["interann"] = {"years": [years[0], years[-1]], "nyears": ny}
    g.attrs.update({"interann": entry["interann"]})
    _update_catalog(store, entry)
    return entry


def cmd_interann(a):
    entry = write_interann(a.store, a.name, a.files, var=a.var, round_to=a.round,
                           min_days=a.min_days, log=lambda m: print(m, file=sys.stderr, flush=True))
    ia = entry["interann"]
    print(f"{a.name}: interannual data for {ia['nyears']} years ({ia['years'][0]}-{ia['years'][1]}) "
          f"written to {os.path.join(a.store, a.name, 'interann')}")
