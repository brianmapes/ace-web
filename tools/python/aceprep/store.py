"""Write a surveyed dataset into the Zarr v3 store read by the browser app.

ace_store/catalog.json                 list of datasets (browser entry point)
ace_store/<name>/lat, lon              1-D coordinates (lat ascending, S->N)
ace_store/<name>/clim_ts   (lat,lon,365)  chunks (16,16,365): a box drag fetches a few tiles
ace_store/<name>/clim_map  (365,lat,lon)  chunks (5,lat,lon): a date range fetches a few days
ace_store/<name>/harm      (coef,lat,lon) [mean,a1,b1,a2,b2], FULL amplitudes
ace_store/<name>/peaks/{ilat,ilon,kind,period,day,amp,sig}  sparse table, sorted by pixel, kind
ace_store/<name>/peaks/pix_offset (lat*lon+1): pixel p = ilat*nlon+ilon owns rows offset[p]:offset[p+1]
"""
from __future__ import annotations

import datetime
import json
import os

import numpy as np
import zarr
from zarr.codecs import GzipCodec

from . import __version__
from .harmonics import COEF_NAMES

GZ = GzipCodec(level=5)
PEAK_CHUNK = 65536


def _arr(group, name, data, chunks, dims, attrs=None):
    a = group.create_array(name=name, shape=data.shape, dtype=data.dtype, chunks=chunks,
                           compressors=GZ, dimension_names=dims, overwrite=True,
                           fill_value=np.nan if data.dtype.kind == "f" else 0)
    a[...] = data
    if attrs:
        a.attrs.update(attrs)
    return a


def write_dataset(store: str, name: str, clim, result, units: str | None = None,
                  meta: dict | None = None) -> dict:
    root = zarr.open_group(os.path.expanduser(store), mode="a", zarr_format=3)
    if name in root:
        del root[name]
    g = root.create_group(name)
    nlat, nlon = clim.lat.size, clim.lon.size
    units = units or clim.units
    y = clim.data.astype(np.float32)                     # (365, lat, lon)

    _arr(g, "lat", clim.lat.astype(np.float32), (nlat,), ["lat"], {"units": "degrees_north"})
    _arr(g, "lon", clim.lon.astype(np.float32), (nlon,), ["lon"], {"units": "degrees_east"})
    _arr(g, "clim_ts", np.ascontiguousarray(y.transpose(1, 2, 0)), (16, 16, 365),
         ["lat", "lon", "day"], {"units": units})
    _arr(g, "clim_map", y, (5, nlat, nlon), ["day", "lat", "lon"], {"units": units})
    _arr(g, "harm", result.harm.astype(np.float32), (5, nlat, nlon), ["coef", "lat", "lon"],
         {"units": units, "coef_order": list(COEF_NAMES),
          "description": "fit(t) = mean + a1 cos(wt) + b1 sin(wt) + a2 cos(2wt) + b2 sin(2wt), "
                         "w = 2 pi/365, t = day index 0..364 (0 = Jan 1). Full amplitudes."})

    pg = g.create_group("peaks")
    P = result.peaks
    npk = P["sig"].size
    pdesc = {
        "ilat": "row index into lat", "ilon": "column index into lon",
        "kind": "0 = real part (crest > 0, dip < 0), 1 = imaginary part (fall > 0, rise < 0)",
        "period": "wavelet period, days", "day": "day index of the peak, 0 = Jan 1",
        "amp": f"signed wavelet amplitude (real or imaginary part), {units}",
        "sig": "local red-noise significance (chi-square CDF, 1 dof)",
    }
    for col, desc in pdesc.items():
        _arr(pg, col, np.ascontiguousarray(P[col]), (max(min(npk, PEAK_CHUNK), 1),),
             ["peak"], {"description": desc})
    _arr(pg, "pix_offset", P["pix_offset"], (P["pix_offset"].size,), ["pixel_edge"],
         {"description": "peaks of pixel p = ilat*nlon + ilon are rows offset[p]:offset[p+1]"})

    entry = {
        "name": name, "var": clim.var, "units": units, "source": clim.source,
        "nlat": nlat, "nlon": nlon,
        "lat_range": [float(clim.lat[0]), float(clim.lat[-1])],
        "lon_range": [float(clim.lon[0]), float(clim.lon[-1])],
        "input_times": clim.n_input_times, "n_peaks": int(npk),
        "minsig": result.minsig, "idl_compat": result.idl_compat,
        "built": datetime.datetime.now().isoformat(timespec="seconds"),
        "aceprep_version": __version__, **(meta or {}),
    }
    g.attrs.update(entry)
    _update_catalog(os.path.expanduser(store), entry)
    return entry


def _update_catalog(store: str, entry: dict) -> None:
    path = os.path.join(store, "catalog.json")
    cat = {"datasets": []}
    if os.path.exists(path):
        with open(path) as f:
            cat = json.load(f)
    cat["datasets"] = [d for d in cat["datasets"] if d["name"] != entry["name"]] + [entry]
    cat["datasets"].sort(key=lambda d: d["name"])
    with open(path, "w") as f:
        json.dump(cat, f, indent=1)


def read_catalog(store: str) -> list[dict]:
    path = os.path.join(os.path.expanduser(store), "catalog.json")
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return json.load(f)["datasets"]
