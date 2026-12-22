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
