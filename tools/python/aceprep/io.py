"""Read a climatology file and normalize it to (365, lat S->N, lon) float."""
from __future__ import annotations

import os
from dataclasses import dataclass, field

import numpy as np
from netCDF4 import Dataset

NDAYS = 365
LAT_NAMES = ("lat", "latitude", "LAT", "LATITUDE", "y_lat")
LON_NAMES = ("lon", "longitude", "LON", "LONGITUDE", "x_lon")


@dataclass
class Climatology:
    data: np.ndarray            # (365, nlat, nlon) float64, lat ascending (S->N)
    lat: np.ndarray             # (nlat,) ascending
    lon: np.ndarray             # (nlon,)
    var: str
    units: str = "unknown"
    n_input_times: int = NDAYS  # 365, 366, 73, ...
    source: str = ""
    attrs: dict = field(default_factory=dict)


def guess_var(ds: Dataset) -> str:
    """The data variable: the highest-dimensional variable that is not a coordinate."""
    cands = [n for n, v in ds.variables.items() if v.ndim >= 3]
    if not cands:
        raise ValueError("no variable with 3 or more dimensions")
    return max(cands, key=lambda n: ds.variables[n].ndim)


def _coord(ds: Dataset, names) -> tuple[str, np.ndarray]:
    for n in names:
        if n in ds.variables:
            v = ds.variables[n]
            return v.dimensions[0], np.asarray(v[:], dtype=np.float64)
    raise ValueError(f"no coordinate variable among {names}")


def read_climatology(path: str, var: str | None = None, idl_compat: bool = False) -> Climatology:
    """Read a NetCDF climatology with any dimension names and order.

    scale_factor / add_offset are applied. Missing values become NaN, except in
    idl_compat mode where they are left as stored (the IDL survey did not mask).
    """
    with Dataset(os.path.expanduser(path)) as ds:
        ds.set_auto_maskandscale(False)
        var = var or guess_var(ds)
        v = ds.variables[var]
        latd, lat = _coord(ds, LAT_NAMES)
        lond, lon = _coord(ds, LON_NAMES)
        dims = list(v.dimensions)
        raw = np.asarray(v[:], dtype=np.float64)
        # squeeze singleton dims (e.g. a level axis) other than lat/lon
        keep = [i for i, d in enumerate(dims) if d in (latd, lond) or raw.shape[i] > 1]
        raw = raw.reshape([raw.shape[i] for i in keep])
        dims = [dims[i] for i in keep]
        tdims = [d for d in dims if d not in (latd, lond)]
        if len(tdims) != 1:
            raise ValueError(f"expected one time dimension besides lat/lon, got {tdims}")
        y = np.transpose(raw, [dims.index(tdims[0]), dims.index(latd), dims.index(lond)])
        attrs = {a: v.getncattr(a) for a in v.ncattrs()}
    missing = [attrs[a] for a in ("missing_value", "_FillValue") if a in attrs]
    bad = np.zeros(y.shape, bool)
    for m in missing:
        bad |= np.isclose(y, np.float64(np.asarray(m).ravel()[0]), rtol=1e-6)
    y = y * float(attrs.get("scale_factor", 1.0)) + float(attrs.get("add_offset", 0.0))
    if not idl_compat:
        y[bad | ~np.isfinite(y)] = np.nan
    if lat[0] > lat[-1]:
        lat, y = lat[::-1].copy(), y[:, ::-1, :]
    n_in = y.shape[0]
    y = to_365(y, idl_compat=idl_compat)
    return Climatology(
        data=np.ascontiguousarray(y), lat=lat, lon=lon, var=var,
        units=str(attrs.get("units", "unknown")), n_input_times=n_in,
        source=os.path.basename(path),
        attrs={k: (v.tolist() if hasattr(v, "tolist") else v) for k, v in attrs.items()},
    )


def to_365(y: np.ndarray, idl_compat: bool = False) -> np.ndarray:
    """Bring axis 0 to 365 days.

    366 days: drop Feb 29 (index 59). Other lengths (e.g. 73 pentads):
      clean mode   - periodic linear interpolation, with each input sample at the
                     centre of its interval (pentad j covers days 5j..5j+4);
      idl_compat   - IDL REBIN(yearts,365): sample j at day j*365/n, linear,
                     clamped (not wrapped) after the last sample.
    """
    n = y.shape[0]
    if n == NDAYS:
        return y
    if n == NDAYS + 1:
        return np.delete(y, 59, axis=0)
    t = np.arange(NDAYS, dtype=np.float64)
    if idl_compat:
        x = t * n / NDAYS
        i0 = np.minimum(np.floor(x).astype(int), n - 1)
        i1 = np.minimum(i0 + 1, n - 1)
        f = x - i0
    else:
        c0 = 0.5 * NDAYS / n - 0.5          # day position of sample 0's centre
        x = (t - c0) * n / NDAYS            # fractional sample index (may be < 0)
        fl = np.floor(x)
        f = x - fl
        i0 = fl.astype(int) % n
        i1 = (i0 + 1) % n
    f = f.reshape(-1, *([1] * (y.ndim - 1)))
    return y[i0] * (1 - f) + y[i1] * f
