# ACE: the Annual Cycle Explorer

ACE shows where and when the climatological seasonal cycle departs from smooth annual and
semiannual harmonics: rapid monsoon onsets, midsummer droughts and other "steps" and "stumbles"
in the march of the seasons. Drag a box on the map to see its daily climatology and wavelet
analysis; drag a date range on the time series to map it.

**Try it:** https://brianmapes.github.io/ace/

| | |
|---|---|
| `web/` | the browser app (plain ES modules, no build step) |
| `tools/python/aceprep/` | `aceprep`: builds ACE datasets from daily climatologies, manages session libraries, publishes sites |
| `docs/` | [user guide](docs/ACE-user-guide.md), [developer manual](docs/ACE-developer-manual.md), [session format](docs/session-format.md) |
| `legacy_idl/` | the original 2004–2006 IDL version, for reference |
| `tools/idl/` | converters for the IDL wave files and session files |
| `editions.yaml` | which datasets each published site carries |

Quick start for developers:

```bash
conda env create -f environment.yml && conda activate ace
pip install -e tools/python
aceprep build my_climatology.nc --name precip.0.MYDATA   # a (365, lat, lon) daily climatology
aceprep serve
```

See the developer manual to publish your own copy with your own datasets and session library.

ACE was written by Brian Mapes; the 2006 IDL interface was by Doug Dirks. MIT license (see `LICENSE`).
