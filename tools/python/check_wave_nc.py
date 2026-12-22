"""Independent check of IDL-converted ACE wave files (.wave.nc).

For each <base>.wave.nc: structure, value ranges, lat/lon vs the climatology,
and ann_coeffs recomputed from the climatology with numpy's FFT
(IDL harmfit2 convention: F = fft(y)/N; coeffs = [ReF1, -ImF1, ReF2, -ImF2, ReF0]).
"""
import glob, os, sys
import numpy as np
from netCDF4 import Dataset

WAVE_DIR, DATA_DIR = sys.argv[1], sys.argv[2]
PEAKS = [f"{p}peak{q}" for p in ("real", "imag") for q in ("periods", "dates", "amps", "sigs")]


def idl_coeffs(y):  # y: (t, lat, lon) -> (5, lat, lon)
    F = np.fft.fft(y, axis=0) / y.shape[0]
    return np.stack([2*F[1].real, -2*F[1].imag, 2*F[2].real, -2*F[2].imag, F[0].real])  # stored files hold FULL amplitudes


def as_tlatlon(v, names, latd="lat", lond="lon"):  # reorder to (x, lat, lon)
    order = [names.index(d) for d in names if d not in (latd, lond)]
    return np.transpose(v, order + [names.index(latd), names.index(lond)])


def check(path):
    base = os.path.basename(path)[: -len(".wave.nc")]
    notes = []
    with Dataset(path) as w:
        w.set_auto_mask(False)
        missing = [v for v in ["lon", "lat", "ann_coeffs"] + PEAKS if v not in w.variables]
        if missing:
            return base, "BAD", f"missing vars {missing}"
        lon, lat = w["lon"][:], w["lat"][:]
        ac = as_tlatlon(w["ann_coeffs"][:], list(w["ann_coeffs"].dimensions))
        npk = {p: w[p].shape for p in PEAKS}
        per = np.concatenate([w[p][:].ravel() for p in ("realpeakperiods", "imagpeakperiods")])
        dat = np.concatenate([w[p][:].ravel() for p in ("realpeakdates", "imagpeakdates")])
        sig = np.concatenate([w[p][:].ravel() for p in ("realpeaksigs", "imagpeaksigs")])
    if not np.all(np.isfinite(ac)):
        notes.append(f"{np.sum(~np.isfinite(ac))} non-finite coeffs")
    used = per != 0
    if used.any():
        if per[used].min() < 9.9 or per[used].max() > 181:
            notes.append(f"periods {per[used].min():.1f}-{per[used].max():.1f}")
        if dat[used].min() < 0 or dat[used].max() > 366:
            notes.append(f"dates {dat[used].min():.1f}-{dat[used].max():.1f}")
        if sig[used].min() < 0 or sig[used].max() > 1.0001:
            notes.append(f"sigs {sig[used].min():.3f}-{sig[used].max():.3f}")
    if np.all(ac[3:] == 0):
        notes.append("1-harmonic build")
    npeaks = max(s[0] if len(s) == 3 else 1 for s in npk.values())

    clim = sorted(glob.glob(os.path.join(DATA_DIR, base + ".*ltm.nc")))
    if not clim:
        return base, "NOCLIM", "; ".join(notes) + f" peaks<= {npeaks}"
    with Dataset(clim[0]) as c:
        c.set_auto_maskandscale(False)
        var = base.split(".")[0]
        if var not in c.variables:
            return base, "NOCLIM", f"no var {var} in {os.path.basename(clim[0])}"
        v = c[var]
        latd, lond = c["lat"].dimensions[0], c["lon"].dimensions[0]
        y = as_tlatlon(np.asarray(v[:], dtype=np.float64), list(v.dimensions), latd, lond)
        y = y.reshape(y.shape[0], *y.shape[-2:]) if y.ndim > 3 else y
        clat, clon = c["lat"][:], c["lon"][:]
        bad = getattr(v, "missing_value", None)
        sf, ao = float(getattr(v, "scale_factor", 1.0)), float(getattr(v, "add_offset", 0.0))
    if clat.shape == lat.shape and clat.size > 1 and np.allclose(clat[::-1], lat) \
            and not np.allclose(clat, lat):
        clat, y = clat[::-1], y[:, ::-1, :]
        notes.append("lat flipped vs clim")
    if clat.shape != lat.shape or clon.shape != lon.shape or \
            not (np.allclose(clat, lat) and np.allclose(clon, lon)):
        notes.append("lat/lon differ from climatology")
        return base, "MISMATCH", "; ".join(notes)
    ok = np.ones(y.shape[1:], bool)
    if bad is not None:
        ok &= ~np.any(y == bad, axis=0)
    ok &= np.all(np.isfinite(y), axis=0)
    y = y * sf + ao
    if y.shape[0] != 365:  # IDL REBIN(yearts,365): linear interp, x = i*n/365, clamped at the end
        n = y.shape[0]
        x = np.arange(365) * n / 365.0
        i0 = np.minimum(np.floor(x).astype(int), n - 1); i1 = np.minimum(i0 + 1, n - 1)
        f = (x - i0)[:, None, None]
        y = y[i0] * (1 - f) + y[i1] * f
        notes.append(f"REBIN {n}->365")
    ref = idl_coeffs(y)
    nh = 1 if "1-harmonic build" in notes else 2
    if nh == 1:  # mean stored in slot 2
        ref = np.stack([ref[0], ref[1], ref[4], 0 * ref[4], 0 * ref[4]])
    scale = np.max(np.abs(ref[:, ok])) or 1.0
    good = np.all(np.abs(ac - ref) <= 1e-4 * scale, axis=0) & ok
    frac = good.sum() / max(ok.sum(), 1)
    badrows = sorted({float(lat[i]) for i in np.where((~good & ok).any(axis=1))[0]})
    status = "OK" if frac == 1 else ("POLES" if all(abs(r) > 85 for r in badrows) else "COEFF_DIFF")
    notes.append(f"coef match {100*frac:.2f}% of {ok.sum()} px")
    if badrows:
        notes.append(f"bad lat rows {badrows[:6]}{'...' if len(badrows) > 6 else ''}")
    notes.append(f"peaks<= {npeaks}")
    return base, status, "; ".join(notes)


if __name__ == "__main__":
    files = sorted(glob.glob(os.path.join(WAVE_DIR, "*.wave.nc")))
    counts = {}
    for f in files:
        try:
            base, st, msg = check(f)
        except Exception as e:
            base, st, msg = os.path.basename(f), "ERROR", repr(e)
        counts[st] = counts.get(st, 0) + 1
        print(f"{st:10s} {base:35s} {msg}", flush=True)
    print("SUMMARY", counts)
