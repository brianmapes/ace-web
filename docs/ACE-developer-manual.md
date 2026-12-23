# ACE developer manual: build, curate and share your own Annual Cycle Explorer

This manual is for anyone who wants their own copy of ACE: your own datasets,
your own session library and your own public or private site. The user guide
(`USER-GUIDE.md`) explains how to use the app; this manual explains how the
pieces fit together and how to change them.

ACE is meant to be copied. The code is plain and has no build step. The data
format is documented here. Every view is a URL, and every saved view is a text
file. Nothing is hidden in a server or a database.

Contents

1. The pieces
2. Install
3. From a climatology to a store: `aceprep build`
4. The store format
5. Running the app locally: `aceprep serve`
6. Sessions and the library: `aceprep sessions`
7. Publishing a site: `editions.yaml` and `aceprep publish`
8. Adding model output and other new data
9. Inside the web app
10. Extending the app: displays and tabs
11. Testing: one algorithm, two languages
12. Figures and their embedded sessions
13. Legacy IDL material
14. Roadmap and open questions

---

## 1. The pieces

```
your climatology (.nc, 365 days)
        │  aceprep build          (Python: harmonics, wavelet survey, significance)
        ▼
ace_store/<dataset>/   Zarr v3 store + catalog.json
        │  aceprep serve           (local, "Pro mode")      aceprep publish <edition>
        ▼                                                    ▼
web/  (browser app: ES modules, canvas, no build)  ──►  static site (GitHub Pages or any web host)
        │
        ├── sessions (*.ace.json): saved views with notes, organised in a folder tree
        └── figures (SVG/PNG) that carry their own session and link
```

| Part | Where | What it is |
|---|---|---|
| `aceprep` | `tools/python/aceprep/` | Python command-line tool: builds stores, manages sessions, publishes sites |
| store | `ace_store/` (not in git) | one Zarr v3 group per dataset, plus `catalog.json` |
| web app | `web/` | `index.html`, `js/`, `css/`, `help.html`, `tests.html` |
| session library | `web/sessions/` | one `.ace.json` per session, plus `index.json` and `folders.json` |
| editions | `editions.yaml` | which datasets each published site carries |
| IDL tools | `tools/idl/` | converters for the 2006 wave files and session files |
| site | a separate repository | output of `aceprep publish`, served as static files |

Design rules the code follows:

- **The same algorithm everywhere.** The browser repeats, for any box you
  drag, exactly the analysis `aceprep` ran on every grid cell. Two
  implementations are kept in step by `tests.html` (section 11).
- **Static hosting only.** The app reads Zarr chunks over HTTP. Any host that
  serves files works: GitHub Pages, S3, a university web folder, or a laptop.
- **State is a URL.** Every view is fully described by the text after `#`.
  Sessions and figure links are the same text.
- **Files, not browser storage.** The browser keeps a scratch workspace and an
  auto-resume note; anything worth keeping is exported as a file.
- **Low maintenance.** No framework, no bundler and no npm. The one external
  dependency in the browser is the Zarr format itself, read by our own small
  reader (`web/js/zarr.js`).

## 2. Install

You need Python 3.10 or later and git. Conda is convenient but not required.

```bash
git clone https://github.com/brianmapes/ace-web.git    # the source repository
cd ace-web
conda create -n ace python=3.12 numpy scipy xarray netcdf4 zarr pyyaml -c conda-forge
conda activate ace
pip install -e tools/python          # installs the `aceprep` command
aceprep --help
```

The source is open under the MIT license (`LICENSE`): copy, modify and redistribute it freely.

The web app needs nothing installed: any modern browser (Chrome, Brave,
Firefox, Safari, Edge).

For development checks you will also want `pytest`. `tools/python/shoot.py`
takes headless screenshots and needs a Chromium-family browser.

## 3. From a climatology to a store: `aceprep build`

```bash
aceprep build path/to/olr.day.ltm.nc --name olr.0.NOAA --store ace_store
```

**Input.** A NetCDF file holding one 3-D variable with dimensions time, lat and
lon, in any order:

- 365 days, or 366 (Feb 29 is dropped), or 73 pentads (expanded to 365 days);
- regular latitude-longitude grid, in either latitude order;
- any units (they are copied from the `units` attribute; override with `--units`).

**Dataset names** follow `field.level.source`, for example `uwnd.200.NCEP` or
`precip.0.CMAP`. Level 0 means surface or column. The app builds its cascading
Source → Field → Level menus by splitting the name at the dots, so keep to this
pattern. Names must be unique across all the sources a site reads.

**What it computes, for each grid cell:**

1. **Harmonics.** FFT of the 365-day series gives the mean and the annual and
   semiannual cosine and sine coefficients `[mean, a1, b1, a2, b2]`, as full
   amplitudes, with ω = 2π/365.
2. **HF residual.** The data minus the 2-harmonic fit.
3. **Wavelet.** A Paul wavelet (order m = 4) transform of the HF residual, with
   the smallest scale s0 = 2 days, 8 scales per octave (dj = 1/8) and 61 scales.
   The record is treated as periodic: the climatological year wraps.
4. **Peaks.** Local maxima, over the 8 neighbours in (day, period), of the
   squared real part (kind 0: crests where the amplitude is positive, dips where
   negative) and of the squared imaginary part (kind 1: rises where the
   amplitude is negative, falls where positive). Periods 10–180 days are kept.
5. **Significance I_sig.** Each peak is compared with red noise fitted to the HF
   residual in a 91-day window around it, using a chi-square test with 1 degree
   of freedom. Peaks with I_sig ≥ `--minsig` (default 0.80) are stored.

Options:

| option | meaning |
|---|---|
| `--var` | the variable, if the file has more than one 3-D variable |
| `--name` | dataset name (default: from the file name) |
| `--store` | store folder (default `ace_store`) |
| `--units` | override the units attribute |
| `--minsig` | lowest I_sig stored (default 0.80). The app filters further. |
| `--idl-compat` | reproduce the 2006 IDL survey exactly (REBIN-style expansion of pentads, minsig 0.85), used only for checking against the legacy wave files |

A 2.5° global grid (144 × 73 cells) takes about a minute on a laptop.

Other commands that read stores:

```bash
aceprep list --store ace_store            # datasets, grid, peaks, build date
aceprep compare-legacy clim.nc --wave old.wave.nc   # check an --idl-compat survey against IDL
aceprep export-test --store ace_store     # write web/tests/golden.json (section 11)
```

## 4. The store format

Each dataset is a Zarr v3 group under the store folder. Everything is ordinary
Zarr, so xarray, zarr-python or any Zarr reader can open it.

```
ace_store/
  catalog.json                 list of datasets with their attributes
  olr.0.NOAA/
    zarr.json                  group attributes (below)
    lat, lon                   1-D coordinates
    clim_ts   (lat, lon, 365)  chunks 16 × 16 × 365   ← a box's series in a few reads
    clim_map  (365, lat, lon)  chunks 5 × lat × lon   ← one day's map in one read
    harm      (5, lat, lon)    mean, a1, b1, a2, b2
    peaks/                     sparse table, one row per stored peak, sorted by cell
      ilat, ilon               cell indices
      kind                     0 = real part (crest/dip), 1 = imaginary part (rise/fall)
      period                   days
      day                      day of year, 0 = Jan 1
      amp                      signed wavelet amplitude (data units)
      sig                      I_sig
      pix_offset               (nlat·nlon + 1) start offsets: rows of cell k are
                               pix_offset[k] … pix_offset[k+1]−1
    interann/                  optional: each year's daily data (aceprep interann)
      data    (lat, lon, year, 365)  chunks 8 × 8 × nyear × 365  ← a box in a few reads
      years   (year,)
```

The climatology is stored twice, chunked two ways. Dragging a box reads a few
time-series tiles; dragging an interval reads a few day-maps. This doubles the
size but keeps both interactions fast over a slow connection.

Group attributes (also copied into `catalog.json`): `name`, `var`, `units`,
`source`, `nlat`, `nlon`, `lat_range`, `lon_range`, `input_times`, `n_peaks`,
`minsig`, `idl_compat`, `built`, `aceprep_version`. Unknown attributes are
carried along, so you can add `long_name`, `citation`, `tags` or `years`.

A source is any URL (or folder) holding `catalog.json` plus the dataset groups.
`catalog.json` is rewritten by every `aceprep build` into that store.

**Interannual data** (`interann/`) are the daily values of each year on the
dataset's own grid, not anomalies: the app subtracts the dataset's harmonic fit,
so build the climatology from the same years. Day 0 is 1 January and 29 February
is dropped, as in `clim_ts`. Add them after `aceprep build` (which replaces the
whole group) from any NetCDF files with a time coordinate, typically one per year:

```bash
aceprep interann precip.0.IMERG yearly/imerg_1deg_*.nc --round 0.01
```

Files on another grid order (descending latitude, longitudes −180…180) are
matched cell by cell; a missing cell is an error. Years with fewer than
`--min-days` days (default 365) are skipped. `--round` quantizes values before
compression (IMERG at 1°, 27 years: 2.5 GB raw, 805 MB stored with 0.01 mm/day).
The catalog entry gains `"interann": {"years": [first, last], "nyears": n}`.
`aceprep publish` leaves `interann/` out unless the edition lists the dataset
under `interann:`, because these arrays are large.

## 5. Running the app locally: `aceprep serve`

```bash
aceprep serve                                  # web/ plus the sources in web/config.json
aceprep serve --source ~/Box/ACE/store_models  # add a local store ("Pro mode")
```

`serve` binds to 127.0.0.1 only and opens your browser. It answers
`/config.json` with the configured sources followed by each `--source` folder,
so a model store on Box appears next to the published observations. A
dataset is taken from the first source that has it.

Without `aceprep`, any static server works:

```bash
cd ace-web && python -m http.server 8000     # then open http://localhost:8000/web/
```

`web/config.json` lists the sources for development:

```json
{ "sources": [ {"name": "Dev store (repo ace_store/)", "url": "../ace_store"} ] }
```

A published site's `config.json` is written by `aceprep publish` and also
carries `publicUrl`, the address that figure links and copied links point to.

## 6. Sessions and the library: `aceprep sessions`

A session is a saved view with a title, notes and a folder. The format is
specified in `docs/session-format.md`. In short:

```json
{"format": "ace-session/1",
 "sessions": [{"id": "uuid", "title": "…", "folder": "Start here", "notes": "Markdown…",
               "author": "…", "state": {"ds": "olr.0.NOAA", "box": [10,20,65,75], "int": [150,81], "disp": "onset"}}]}
```

`state` holds exactly the keys of the URL. Unknown fields are kept on every
import and export, so the format can grow.

**In the app**

- *Save view* stores the current view in the Workspace (this browser).
- *Export* writes chosen sessions to one `.ace.json` file. *Export for library*
  lets you set each session's library folder first.
- *Import* (or dropping files on the page) reads `.ace.json` files, and also
  PNG and SVG figures made by ACE, which carry their session.
- A library entry is a real link: Cmd-click or middle-click opens it in a new tab.
- Short links: `#s=lib:start-here/2.-asian-monsoon-onset.ace.json` opens a
  library session by path.

**The library on disk** is `web/sessions/<folder>/<slug>.ace.json`, one session
per file, so git history shows each change.

```bash
aceprep sessions add export.ace.json            # split a collection into the folder tree
aceprep sessions add *.ace.json --folder "Monsoons/Asia"
aceprep sessions index                          # rewrite index.json (static sites cannot list folders)
aceprep sessions check                          # validate every file; report datasets not in any store
aceprep sessions import-idl idl_json/           # convert 2006 IDL sessions (section 13)
```

`--lib` (default `web/sessions`) and `--store` (repeatable) choose which
library and which stores to check against.

`web/sessions/folders.json` sets the order of top-level folders, e.g.
`{"order": ["Start here", "Monsoons"]}`. Folders not listed there follow
in alphabetical order. Within a folder, sessions sort by
their `order` field, then by title.

**The curating loop**

1. Explore. *Save view* whenever something is worth a note; write notes as you go.
2. Collect sessions from colleagues by email or Box; *Import* them into your
   Workspace, where duplicates (same id) are flagged.
3. *Export for library*, choosing folders.
4. `aceprep sessions add` → `aceprep sessions index` → `aceprep sessions check`.
5. `git commit`, then `aceprep publish` (section 7).

## 7. Publishing a site: `editions.yaml` and `aceprep publish`

An **edition** is a named selection of datasets published as one static site.
`editions.yaml` at the repository root:

```yaml
starter:
  url: https://YOURNAME.github.io/ace/    # public address; links and figures point here
  source_name: ACE library
  datasets:
    - olr.0.NOAA
    - precip.0.CMAP
    - insol.0.AD2000
```

```bash
aceprep publish starter --out ../ace-site --store ace_store
```

writes into `../ace-site`:

- the web app (everything in `web/` except the development `config.json`);
- `data/store/` with the chosen datasets and a filtered `catalog.json`;
- `config.json` with `publicUrl` and the single source `data/store`;
- the whole session library, with a report of any session whose dataset is
  not in this edition;
- `USER-GUIDE.md`, `DEVELOPER-MANUAL.md`, `img/`, `README.md` and `.nojekyll`.

The output folder is cleared first, except `.git`, `.gitignore` and `CNAME`,
so it can be a clone of the site repository.

**GitHub Pages, step by step**

```bash
gh repo create YOURNAME/ace --public
git clone https://github.com/YOURNAME/ace.git ../ace-site
aceprep publish starter --out ../ace-site
cd ../ace-site
git config http.postBuffer 524288000       # the first push is a few hundred MB
git add -A && git commit -m "Publish ACE" && git push
gh api repos/YOURNAME/ace/pages -X POST -f source[branch]=main -f source[path]=/
```

After a minute the site is at `https://YOURNAME.github.io/ace/`. GitHub Pages
has a soft limit of 1 GB per site; a 2.5° dataset is about 20 MB, so a few
dozen datasets fit. Larger collections belong on an object store (S3, Source
Cooperative, a university server) with CORS enabled: add it as a second source
in the published `config.json`.

**Any other host.** Copy the output folder to any web server. Two
requirements: files must be served with correct `Content-Length`, and if the
data live on a different host from the app, that host must send
`Access-Control-Allow-Origin`.

## 8. Adding model output and other new data

`aceprep build` wants a 365-day climatology. From multi-year daily data, make
one first with xarray. This handles leap years properly:

```python
import xarray as xr
ds = xr.open_mfdataset("pr_day_MODEL_*.nc")           # daily, several years
x = ds["pr"] * 86400                                  # kg m-2 s-1 → mm/day
t = x.time.dt
doy = t.dayofyear - ((t.year % 4 == 0) & (t.month > 2))   # 1..365, Feb 29 shares Feb 28's index
x = x.where(~((t.month == 2) & (t.day == 29)), drop=True)
clim = x.groupby(doy.sel(time=x.time)).mean("time").rename(group="time")
clim.attrs["units"] = "mm/day"
clim.to_dataset(name="pr").to_netcdf("pr.0.MODEL.day.ltm.nc")
```

then

```bash
aceprep build pr.0.MODEL.day.ltm.nc --var pr --name precip.0.MODEL
```

Notes:

- **Calendars.** For 365-day ("noleap") model calendars use `t.dayofyear`
  directly. For 360-day calendars, interpolate to 365 days first.
- **Grids.** The app expects a regular lat-lon grid. Regrid curvilinear or
  unstructured output first, for example with xESMF (conservative) or CDO
  (`cdo remapcon,r144x73`). Matching the observations' grid makes side-by-side
  comparison easiest.
- **Derived fields** (insolation, wave-activity diagnostics and so on) are just
  more climatologies. Write a script that produces the (365, lat, lon) array,
  save it as NetCDF and build it. Keep the script beside the data so others can
  rerun it.
- **Comparison.** Open two browser tabs on the same session with different
  datasets. Every session and link is a URL, so switching tabs is the comparison.

A future `aceprep ingest` will fold the steps above (multi-year averaging,
regridding, and an optional interannual anomaly store) into one command.

## 9. Inside the web app

```
web/js/
  main.js           start-up; wires the state to the views
  state.js          the state object, its DEFAULTS, change events, toHash/parseHash
  data.js           sources, catalog, Dataset objects: boxBlock, meanMap, harm, peaks; chunk cache
  zarr.js           minimal Zarr v3 reader (bytes + gzip codecs, as aceprep writes them)
  displays.js       map display registry
  tabs.js           lower-tab registry (Lat–time, Lon–time, EOF, Interannual)
  analysis/         fft.js, core.js (harmonics, wavelet, peaks, I_sig), eof.js, worker.js
  views/            mapView, seriesView, waveletView, hovView, eofView, projection,
                    colormaps, timeaxis, text
  ui/               controls, sessions (library, workspace, import/export), about, resize
  figure/           figure.js (dialog), svgctx.js (SVG recording context), png.js (metadata)
```

**State.** `state.js` holds one object, with these keys and defaults:

| key | default | meaning |
|---|---|---|
| `ds` | first dataset | dataset name |
| `box` | `[40,50,270,285]` | analysis box `[lat0, lat1, lon0, lon1]`; longitudes may exceed 360 across the seam |
| `mapzoom` | `null` | map extent, or `null` for the full map |
| `lonc` | 180 | longitude at the map centre |
| `proj` | `ll` | `ll`, `np` (north polar) or `sp` (south polar), Lambert equal-area |
| `pedge` | 20 | outer latitude of a polar view |
| `int` | `[181,41]` | interval `[centre day, span]`, day 0 = Jan 1; may wrap the year |
| `tszoom` | `null` | time-axis extent |
| `t0` | 0 | first day shown on time axes (181 suits southern summers) |
| `disp` | `mean` | map display id (section 10) |
| `nharm` | 2 | harmonics in the fit (1 or 2) |
| `kind`, `band`, `sig`, `bg` | `rise`, `[25,140]`, 0.8, `white` | onset-map filters |
| `tab` | `lattime` | lower tab |
| `tfield`, `efield`, `emode` | `total`, `dev`, 1 | lower-tab options |
| `ifield`, `ismooth`, `icomp`, `iyears` | `dev`, 1, `zero`, none | Interannual tab: field, display smoothing (days), bars, years for the statistics |

`toHash` writes only keys that differ from the defaults; `parseHash` ignores
unknown keys. Adding a key means adding it to `DEFAULTS` (and to `ARRAY_KEYS`
or `NUM_KEYS` if it is not a string); old links and sessions keep working.

**Data flow.** Views subscribe to state changes. A box change makes
`data.js` fetch the needed `clim_ts` tiles, form the cos(lat)-weighted box mean,
and hand it to the worker (`analysis/worker.js`) for harmonics, wavelet, peaks
and I_sig. An interval change fetches `clim_map` chunks for the days in the
interval. Chunks are cached, so moving back and forth costs nothing.

**Drawing.** Every view draws on its own `<canvas>` through the standard 2-D
context API. That is what makes figure export possible (section 12): the same
drawing code renders into an SVG-recording context.

## 10. Extending the app: displays and tabs

**A new map display** is one entry in `DISPLAYS` (`web/js/displays.js`):

```js
{
  id: 'a1frac', label: 'Annual harmonic / mean', cmap: 'sequential',
  async compute(ds, st) {
    const h = await ds.harm(), n = ds.nlat * ds.nlon, out = new Float32Array(n);
    for (let i = 0; i < n; i++) out[i] = Math.hypot(h[n + i], h[2 * n + i]) / Math.abs(h[i]);
    return { field: out, units: '', title: `${ds.name} annual amplitude / |mean|` };
  },
},
```

`cmap` is `sequential`, `diverging` (add `symmetric: true` to centre on zero) or
`cyclic`. The menu, colour bar, hover readout, sessions and figure export pick
it up with no other change.

**A new lower tab** is one entry in `TABS` (`web/js/tabs.js`):

- `id` and `label`;
- `keys`: the state keys whose change should refresh it;
- `toolbar(st)`: HTML for its controls (elements with `data-key` set state);
- `create(el, ctx)`: returns a view object;
- `refresh(view, st, ctx)`: fetches data (`ctx.dataset()`) and calls the view.

Only the visible tab is built and refreshed. `HovView` (a pixel image over
y × day of year), `EofView` and `InterannView` (year × day image plus per-year
bars) are reusable for new tabs. The Interannual tab reads `interann/` through
`Dataset.boxInterann(box)`; its statistics (t-test, sign test, running mean) are
in `analysis/stats.js` and are checked in `tests.html` against scipy.

**Help text** lives in `web/help.html`; the About box in `web/js/ui/about.js`.

## 11. Testing: one algorithm, two languages

The analysis exists twice, in Python (`tools/python/aceprep/`) and JavaScript
(`web/js/analysis/`). They are kept identical by reference answers:

```bash
aceprep export-test --store ace_store       # writes web/tests/golden.json
aceprep serve                                # then open http://127.0.0.1:8765/tests.html
```

`tests.html` checks box series, harmonic coefficients, wavelet peaks (period,
day, amplitude, I_sig) and EOF variance against `golden.json`, to 1e-4, with
identical peak sets. It also checks URL round-trips, projections and the
session format. All 35 should pass. In the app itself, a one-cell box
reproduces that cell's stored peaks exactly, a visible check of the same thing.

Python tests:

```bash
cd tools/python && pytest -q
```

Screenshots for checking layout (any Chromium browser):

```bash
python tools/python/shoot.py "http://127.0.0.1:8765/#ds=olr.0.NOAA&disp=onset" out.png --size 1400x900 --wait 4
```

If you change the algorithm, change both implementations, rebuild the stores,
re-run `export-test`, and commit `golden.json` with the change.

## 12. Figures and their embedded sessions

*Figure…* opens a dialog to compose panels (map, series, wavelet, current lower
tab) at a journal width (8.5, 12 or 17.5 cm), text size 7–10 pt, as SVG or as
PNG at 300 or 600 dpi.

- **SVG** is produced by replaying the views' drawing code into `SvgContext`
  (`web/js/figure/svgctx.js`), which records canvas calls as SVG elements.
  Lines and text are vectors; pixel maps are embedded PNG images with
  `image-rendering: pixelated`. The session is stored in
  `<metadata id="ace-session">`.
- **PNG** carries `pHYs` (dpi) and UTF-8 `iTXt` chunks: `Title`, `Source`
  (the reproduction link), `Description` (the caption), `Software` and
  `ace-session` (the full session JSON).
- Dropping such a figure on ACE imports its session, so a figure in a paper
  is also its own reproduction recipe.
- The link points at `publicUrl` from the site's `config.json`, so figures
  made from a local copy still link to the public site.

## 13. Legacy IDL material

The 2006 IDL ACE stored a per-cell "wave file" and `.ACE.sav` session files.

- `tools/idl/ace_wavefile_to_netcdf.pro` converts wave files to NetCDF;
  `aceprep compare-legacy` checks an `--idl-compat` build against them.
- `tools/idl/ace_sessions_to_json.pro` converts session files to JSON;
  `aceprep sessions import-idl` turns those into `ace-session/1` files.
- `tools/idl/RUN_ME_IDL.txt` has the commands to paste into IDL.

You need these only to bring old IDL material forward. New work starts
from NetCDF climatologies.

## 14. Roadmap and open questions

Not built yet, with the hooks already in place:

- `aceprep ingest`: multi-year daily data → climatology plus `interann/` in one
  step, with optional regridding (today: make the climatology yourself, then
  `aceprep build` and `aceprep interann`).
- Interannual: a per-cell year-consistency map display (t across years of the
  interval-minus-span anomaly), and composites by an index such as ENSO.
- A large-collection tier on an object store, with a Zenodo snapshot and DOI.
- An Editions page in Pro mode for choosing datasets per edition by checkbox.
- Locked colour scales across tabs, wind vectors, animation, difference maps.

Everything here is open to change. If you build something useful (a display,
a tab, a dataset, a curated library), please share it back: a pull request, a
session file or an email.
