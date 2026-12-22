# aceprep — build the ACE browser database

`aceprep` turns a daily climatology (lat, lon, 365) into what the ACE web app
reads. For each pixel it computes:

- the annual + semiannual harmonic fit,
- a Paul wavelet transform of the residual,
- the wavelet peaks, each with a local red-noise significance.

It replaces the old IDL survey and wave `.sav` files, and is a port of
`legacy_idl/ace_wavelet_calc.pro`, `wavelet.pro` and `harmfit2.pro`.

## Setup (once)

```sh
conda env create -f environment.yml      # from the repo root; creates env "ace"
conda activate ace
pip install -e tools/python
```

## Add a dataset

```sh
aceprep build mydata.nc                     # name taken from the file: var.level.source
aceprep build precip.0.CMAP.pentad.ltm.nc --units "cm/day"
aceprep build anything.nc --var t2m --name t2m.0.ERA5
aceprep list                                # what is in the store
```

The input is a NetCDF file holding one variable with a time axis plus `lat`
and `lon` coordinates. The dimensions can be in any order and have any names.
Accepted time axes:

| Time steps | What happens |
|---|---|
| 365 | used as is |
| 366 | Feb 29 is dropped |
| 73 (pentads) | interpolated to 365 days |

`scale_factor`, `add_offset` and missing values are handled. Latitude can run
in either direction.

A global 2.5° grid takes about 15 s and about 20–25 MB in the store.

Options:

- `--minsig` sets the significance cutoff (default 0.80).
- `--idl-compat` reproduces the legacy IDL survey; see below.

## Store layout (`ace_store/`, Zarr v3, gzip)

| Path | Shape / content |
|---|---|
| `catalog.json` | list of datasets with units, grid, number of peaks and build date |
| `<name>/clim_ts` | (lat, lon, 365), chunked 16×16 tiles, for box time series |
| `<name>/clim_map` | (365, lat, lon), chunked 5 days, for date-range maps |
| `<name>/harm` | (5, lat, lon): `mean, a1, b1, a2, b2`, **full** amplitudes |
| `<name>/peaks/*` | one row per peak: `ilat, ilon, kind` (0 real, 1 imag), `period, day, amp, sig` |
| `<name>/peaks/pix_offset` | the peaks of pixel `p = ilat*nlon + ilon` are rows `offset[p]:offset[p+1]` |

The fit is
`fit(t) = mean + a1 cos(wt) + b1 sin(wt) + a2 cos(2wt) + b2 sin(2wt)`,
with `w = 2π/365` and `t = 0` on Jan 1.

What a peak means, using ACE's event names:

- real part > 0: crest
- real part < 0: dip
- imaginary part > 0: fall
- imaginary part < 0: rise

## How it compares with the IDL wave files

`aceprep compare-legacy CLIM.nc --wave NAME.wave.nc` rebuilds a dataset in
`--idl-compat` mode and compares it with a converted legacy file.

Results for NCEP uwnd 200 hPa and CMAP precip:

- **Harmonics:** agree to within 1e-6 relative error.
- **Peak sets:** identical at 99.97–99.99% of pixels.
- **Peak values:** where the peaks match, amplitude agrees to within 1e-4 and
  significance to within 1e-5.
- **Rows at ±87.5° and ±90°:** not compared; the legacy files differ there.

Things the legacy files did differently:

- The significance cutoff varied by build (0.80 for most, 0.90 for NCEP
  uwnd 200 hPa).
- Most legacy files store full amplitudes, but a few later builds store half
  amplitudes.
- IDL kept one insignificant peak when a pixel had none.

How the default (clean) mode differs from `--idl-compat`:

- **Daily data:** results are identical in both modes.
- **Pentad data:**
  - Each pentad is placed at its centre (day 5j+2) and interpolated across the
    year end. IDL placed it at day 5j and clamped it at Dec 31, so its pentad
    events came out about 2 days early.
  - The 0.80 cutoff is applied strictly, with no kept insignificant peak.
- **Missing values:** become NaN, and those pixels get no peaks.

## Tests

```sh
cd tools/python && python -m pytest -q
```
