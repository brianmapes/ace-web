import numpy as np
import pytest
from scipy.stats import chi2

from aceprep.harmonics import evaluate, fit_harmonics, to_legacy_order
from aceprep.io import to_365
from aceprep.peaks import find_peaks
from aceprep.significance import peak_significance
from aceprep.survey import _idl_keep_first, survey
from aceprep.wavelet import paul_daughters, transform, wavenumbers

T = np.arange(365)
W = 2 * np.pi / 365


def test_harmonics_recover_sinusoid():
    y = 3 + 2 * np.cos(W * T) - 1.5 * np.sin(W * T) + 0.5 * np.cos(2 * W * T) + 0.25 * np.sin(2 * W * T)
    c, r = fit_harmonics(y)
    np.testing.assert_allclose(c, [3, 2, -1.5, 0.5, 0.25], atol=1e-12)
    np.testing.assert_allclose(r, 0, atol=1e-12)
    np.testing.assert_allclose(evaluate(c), y, atol=1e-12)
    # harmfit2 convention: [a1/2, b1/2, a2/2, b2/2, mean]
    np.testing.assert_allclose(to_legacy_order(c), [1, -0.75, 0.25, 0.125, 3], atol=1e-12)


def test_one_harmonic_leaves_semiannual_in_residual():
    y = np.cos(W * T) + np.cos(2 * W * T)
    c, r = fit_harmonics(y, nharm=1)
    assert c[3] == 0 and c[4] == 0
    np.testing.assert_allclose(r, np.cos(2 * W * T), atol=1e-12)


def test_to_365_leap_and_pentads():
    y366 = np.arange(366.0)
    out = to_365(y366)
    assert out.size == 365 and 59 not in out and out[59] == 60
    # periodic interpolation keeps a constant and the annual mean of a pentad series
    p = np.random.default_rng(0).normal(size=73)
    d = to_365(p)
    assert d.shape == (365,)
    np.testing.assert_allclose(d.mean(), p.mean(), rtol=1e-12)
    np.testing.assert_allclose(d[2::5], p, atol=1e-12)        # pentad centres hit exactly
    # IDL REBIN: sample j at day 5j, clamped at the end
    di = to_365(p, idl_compat=True)
    np.testing.assert_allclose(di[::5], p, atol=1e-12)
    np.testing.assert_allclose(di[-4:], p[-1], atol=1e-12)


def test_daughter_normalization():
    scale, period, psi = paul_daughters(365)
    assert scale.size == 61 and np.isclose(scale[0], 2.0)
    energy = (np.abs(psi) ** 2).sum(1) / 365
    mid = (period > 10) & (period < 180)
    np.testing.assert_allclose(energy[mid], 1.0, rtol=0.02)


def test_peak_found_at_burst():
    scale, period, psi = paul_daughters(365)
    burst = np.exp(-0.5 * ((T - 200) / 12) ** 2) * np.cos(2 * np.pi * (T - 200) / 40)
    wave = transform(burst[None], psi)
    pw = wave.real.astype(np.float64) ** 2
    p, js, d = find_peaks(pw, period)
    best = np.argmax(pw[p, js, d])
    assert abs(d[best] - 200) <= 3
    assert 25 < period[js[best]] < 60


def test_peak_wrap_in_time():
    power = np.zeros((1, 61, 365))
    _, period, _ = paul_daughters(365)
    j = int(np.argmin(abs(period - 30)))
    power[0, j, 0], power[0, j, 364] = 2.0, 1.0
    p, js, d = find_peaks(power, period)
    sel = js == j
    assert 0 in d[sel] and 364 not in d[sel]   # day 364 is beaten by day 0 across the wrap


def test_significance_matches_chi2():
    rng = np.random.default_rng(1)
    resid = rng.normal(size=(3, 365))
    _, period, psi = paul_daughters(365)
    pix = np.array([0, 1, 2]); day = np.array([10, 180, 360]); js = np.array([20, 30, 40])
    amp = np.array([0.5, 1.0, 2.0])
    sig = peak_significance(resid, pix, day, amp, np.abs(psi) ** 2, js)
    # direct computation for one peak
    k = wavenumbers(365)
    win = resid[1, (180 + np.arange(-45, 46)) % 365]
    w1 = resid[1, (180 + np.arange(-45, 46) - 1) % 365]
    w2 = resid[1, (180 + np.arange(-45, 46) - 2) % 365]
    a = min(0.5 * (np.corrcoef(win, w1)[0, 1] + np.sqrt(max(np.corrcoef(win, w2)[0, 1], 0))), 0.995)
    red = (1 - a**2) / (1 - 2 * a * np.cos(k) + a**2)
    theor = (np.abs(psi[30]) ** 2 * red).sum() / 365 * win.var(ddof=1)
    assert sig[1] == pytest.approx(chi2.cdf(1.0 / theor, 1), rel=1e-10)


def test_idl_keep_first():
    pix = np.array([0, 0, 1, 1, 2])
    keep = np.array([False, False, False, True, False])
    np.testing.assert_array_equal(_idl_keep_first(pix, keep), [True, False, False, True, True])


def test_survey_nan_and_constant_pixels():
    rng = np.random.default_rng(2)
    data = rng.normal(size=(365, 2, 2)) + 5 * np.cos(W * T)[:, None, None]
    data[:, 0, 1] = 7.0
    data[100, 1, 0] = np.nan
    r = survey(data)
    assert np.isnan(r.harm[:, 1, 0]).all()
    assert r.harm[0, 0, 1] == pytest.approx(7.0)
    pixels = set(zip(r.peaks["ilat"].tolist(), r.peaks["ilon"].tolist()))
    assert (0, 1) not in pixels and (1, 0) not in pixels and (0, 0) in pixels
    off = r.peaks["pix_offset"]
    assert off[0] == 0 and off[-1] == r.peaks["sig"].size
    assert r.peaks["sig"].min() >= 0.80


# ---------------------------------------------------------------- sessions
def _idl_session(tmp_path, name="Miscellaneous/x_Test_onset_see_timelat.session.json", **over):
    import json as _json
    info = {"var": "olr", "level": "0", "dataset": "NCEP", "minlat": [16.25, 6.25], "maxlat": [18.75, 33.75],
            "minlon": [71.25, 46.25], "maxlon": [73.75, 101.25], "dates": [255, 28], "timeshift": 182,
            "lonshift": 180, "plot_type": 5, "peaktype": 2, "shortcut": 25, "longcut": 140, "siglevel": ".95",
            "remove_semiannual": 1, "zoomed": 1, "dx": 2.5, "dy": 2.5, "windflag": 0, "anim": 0}
    info.update(over)
    p = tmp_path / "idl" / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(_json.dumps({"format": "ace-idl-session/1", "source_file_modified": "Thu Aug 10 12:55:32 2006",
                              "variables": {"info": info}}))
    return tmp_path / "idl"


def test_import_idl_mapping(tmp_path):
    from aceprep import sessions as S
    src = _idl_session(tmp_path)
    lib = tmp_path / "lib"
    (dest, s), = S.import_idl(str(src), str(lib), stores=[])
    st = s["state"]
    assert st["ds"] == "olr.0.NCEP"                      # no store: kept, flagged in notes
    assert st["int"] == [73, 28] and st["t0"] == 181     # (255 - 182) % 365, timeshift -> 1 Jul
    assert st["box"] == [17.5, 17.5, 72.5, 72.5]          # padded edges -> cell centre
    assert st["lonc"] == 0 and st["mapzoom"] == [6.25, 33.75, 46.25, 101.25]
    assert st["disp"] == "onset" and st["kind"] == "fall" and st["sig"] == 0.95 and st["nharm"] == 2
    assert st["tab"] == "lattime"
    assert s["folder"] == "IDL sessions (2006)/Miscellaneous" and s["title"] == "Test onset see timelat"
    assert s["order"] == ord("x") - ord("a")
    assert "Needs dataset olr.0.NCEP" in s["notes"]
    # stable ids: importing again replaces rather than duplicates
    (_, s2), = S.import_idl(str(src), str(lib), stores=[])
    assert s2["id"] == s["id"]
    assert not S.check_session(s)


def test_sessions_add_index_check(tmp_path):
    import json as _json
    from aceprep import sessions as S
    lib = tmp_path / "lib"
    f = tmp_path / "in.ace.json"
    f.write_text(_json.dumps({"format": "ace-session/1", "sessions": [
        {"id": "a", "title": "One", "folder": "Start here", "state": {"ds": "x.0.Y", "box": [0, 1, 2, 3]}, "extra": 5},
        {"id": "b", "title": "Two", "folder": "Monsoons/Asia", "state": {"ds": "x.0.Y", "disp": "nope"}}]}))
    paths = S.add([str(f)], str(lib))
    assert len(paths) == 2 and all(p.endswith(".ace.json") for p in paths)
    (lib / "folders.json").write_text('{"order": ["Start here"]}')
    idx = S.build_index(str(lib))
    assert idx["folders"][0] == "Start here" and "Monsoons/Asia" in idx["folders"]
    one = [e for e in idx["sessions"] if e["id"] == "a"][0]
    assert one["extra"] == 5                            # unknown fields kept
    probs = S.check_library(str(lib), stores=[])
    assert any("disp" in e for _, e in probs)          # invalid display flagged
    # same id, new title and folder: the old file is replaced
    f.write_text(_json.dumps({"format": "ace-session/1", "sessions": [
        {"id": "a", "title": "One renamed", "folder": "Elsewhere", "state": {"ds": "x.0.Y"}}]}))
    S.add([str(f)], str(lib))
    files = [p for p in S.library_files(str(lib)) if S.read_sessions(p)[0]["id"] == "a"]
    assert len(files) == 1 and "elsewhere" in files[0]


def _write_year_nc(path, year, lat, lon, value_fn, ndays=None):
    import datetime as dt
    import netCDF4
    days = [dt.date(year, 1, 1) + dt.timedelta(i) for i in range(366)]
    days = [d for d in days if d.year == year][: ndays]
    with netCDF4.Dataset(path, "w") as nc:
        nc.createDimension("time", None); nc.createDimension("lat", lat.size); nc.createDimension("lon", lon.size)
        t = nc.createVariable("time", "f8", ("time",)); t.units = "days since 1990-01-01"; t.calendar = "standard"
        t[:] = [(d - dt.date(1990, 1, 1)).days for d in days]
        nc.createVariable("lat", "f4", ("lat",))[:] = lat
        nc.createVariable("lon", "f4", ("lon",))[:] = lon
        v = nc.createVariable("pr", "f4", ("time", "lat", "lon")); v.units = "mm/day"
        v[:] = np.array([value_fn(d) for d in days], np.float32)[:, None, None] + 0 * lat[:, None] + 0.001 * lon[None, :]


def test_interann_matches_grid_drops_feb29_and_partial_years(tmp_path):
    import datetime as dt
    import netCDF4
    import zarr
    from aceprep.interann import write_interann
    from aceprep.io import read_climatology
    from aceprep.store import read_catalog, write_dataset
    # dataset grid: lat ascending, lon 0..360
    lat = np.array([-10.0, 0.0, 10.0]); lon = np.array([0.0, 90.0, 180.0, 270.0])
    clim_nc = tmp_path / "x.day.ltm.nc"
    with netCDF4.Dataset(clim_nc, "w") as nc:
        nc.createDimension("time", 365); nc.createDimension("lat", 3); nc.createDimension("lon", 4)
        nc.createVariable("lat", "f4", ("lat",))[:] = lat
        nc.createVariable("lon", "f4", ("lon",))[:] = lon
        v = nc.createVariable("pr", "f4", ("time", "lat", "lon")); v.units = "mm/day"
        v[:] = np.cos(2 * np.pi * np.arange(365) / 365)[:, None, None] + np.zeros((1, 3, 4))
    clim = read_climatology(str(clim_nc))
    write_dataset(str(tmp_path / "store"), "pr.0.TEST", clim, survey(clim.data))
    # yearly files on another grid order: lat descending, lon -180..180 (cells permuted)
    flat, flon = lat[::-1], np.array([-180.0, -90.0, 0.0, 90.0])
    doy = lambda d: (d - dt.date(d.year, 1, 1)).days
    for y, nd in ((2000, None), (2001, None), (2002, 100)):                 # 2000 is a leap year; 2002 incomplete
        _write_year_nc(tmp_path / f"y{y}.nc", y, flat, flon, lambda d, y=y: y + doy(d) / 1000, nd)
    write_interann(str(tmp_path / "store"), "pr.0.TEST", [str(p) for p in sorted(tmp_path.glob("y*.nc"))],
                   log=lambda m: None)
    g = zarr.open_group(str(tmp_path / "store" / "pr.0.TEST"), mode="r")
    assert list(g["interann/years"][:]) == [2000, 2001]
    d = g["interann/data"][:]                                                 # (3, 4, 2, 365)
    assert d.shape == (3, 4, 2, 365)
    # lon offset 0.001*lon identifies the source column; dataset lon 270 is input lon -90
    np.testing.assert_allclose(d[:, 3, 1, 0] - 2001, 0.001 * -90, atol=3e-4)
    np.testing.assert_allclose(d[:, 0, 1, 0] - 2001, 0.0, atol=3e-4)
    # leap year: day index 59 is 1 March (input day of year 60, Feb 29 dropped)
    np.testing.assert_allclose(d[0, 0, 0, 58], 2000 + 58 / 1000, atol=3e-4)
    np.testing.assert_allclose(d[0, 0, 0, 59], 2000 + 60 / 1000, atol=3e-4)
    entry = next(e for e in read_catalog(str(tmp_path / "store")) if e["name"] == "pr.0.TEST")
    assert entry["interann"] == {"years": [2000, 2001], "nyears": 2}
