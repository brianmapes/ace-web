# ACE session files (`ace-session/1`)

A **session** is a saved view of the Annual Cycle Explorer: dataset, box,
interval, display and so on, plus a title and notes. Sessions are plain JSON
text files ending in `.ace.json`. You can email them, keep them in Box or git,
diff them and edit them in a text editor. The browser keeps only a scratch
copy (the *Workspace*) and a note of where you left off; the files are the
real record.

## A file

One file holds one session or a collection of them:

```json
{
  "format": "ace-session/1",
  "sessions": [
    {
      "id": "6f1c2a9e-3b0d-4c4e-9a51-0f7d2c1e8b44",
      "title": "India monsoon onset: OLR drop at Mumbai",
      "folder": "Monsoons/Asia",
      "notes": "OLR falls sharply in the first days of June...\n\nSee *Wang & LinHo 2002*.",
      "author": "B. Mapes",
      "created": "2006-10-29T22:34:02Z",
      "modified": "2026-12-21T20:10:34Z",
      "state": { "ds": "olr.0.NOAA", "box": [17.5, 17.5, 72.5, 72.5], "int": [152, 66], "disp": "onset" }
    }
  ]
}
```

| field | required | meaning |
|---|---|---|
| `format` | yes | always `"ace-session/1"` for this version |
| `sessions` | yes | list of sessions (may have one entry) |
| `id` | yes | unique id (a UUID); used to spot duplicates when importing |
| `title` | yes | short name shown in menus |
| `folder` | no | menu folder; `/` separates levels, e.g. `Monsoons/Asia`. Empty = top level |
| `notes` | no | free text. Simple Markdown is shown: `*italic*`, `**bold**`, `` `code` ``, links `[text](https://...)`, blank line = new paragraph |
| `author` | no | who wrote it |
| `created`, `modified` | no | ISO 8601 times |
| `state` | yes | the view, exactly the keys of the app's URL (below) |
| `source` | no | where the session came from, e.g. `{"idl_file": "Miscellaneous/x.ACE.sav"}` |
| `order` | no | number; sorts sessions within a folder (otherwise by title) |

**Unknown fields are kept.** The app and `aceprep` preserve any field they do
not recognise, in a session or in `state`, when they import, edit and export,
so later versions can add fields without breaking old files.

A link to the app is the same `state` written in the URL after `#`:
`index.html#ds=olr.0.NOAA&box=17.5,17.5,72.5,72.5&int=152,66&disp=onset`.

## The `state` object

Keys left out take their default value. Days are 0 = 1 January … 364 =
31 December (a 365-day year). Longitudes are degrees east and may run past 360
when a box crosses the map seam.

| key | default | meaning |
|---|---|---|
| `ds` | first dataset | dataset name `field.level.source`, e.g. `uwnd.200.NCEP` (level 0 = surface or column) |
| `box` | `[40, 50, 270, 285]` | analysis box `[lat0, lat1, lon0, lon1]`, grid-cell **centres** (inclusive) |
| `mapzoom` | none (full map) | lat-lon view: extent `[lat0, lat1, lon0, lon1]`; polar views: `[radius]` |
| `lonc` | `180` | longitude at the centre of the map |
| `proj` | `ll` | `ll` lat-lon, `np` north polar, `sp` south polar (Lambert equal-area) |
| `pedge` | `20` | polar views: outer latitude (degrees from the equator) |
| `int` | `[181, 41]` | time interval `[centre day, span in days]`; may run across 31 Dec |
| `tszoom` | none (full year) | time-axis extent `[day0, day1]` (day1 may exceed 365) |
| `t0` | `0` | first day shown on the time axes (181 = 1 July) |
| `disp` | `mean` | map display: `mean`, `anom`, `onset`, `a1amp`, `a1phase`, `a2amp`, `a2phase` |
| `nharm` | `2` | harmonics in the fit: 1 (annual) or 2 (annual + semiannual) |
| `kind` | `rise` | onset map event: `rise`, `fall`, `crest`, `dip` |
| `band` | `[25, 140]` | onset map: wavelet periods (days) |
| `sig` | `0.8` | wavelet peaks shown, and onset events used, at this significance index (I_sig) or above. A screening aid, not a p-value |
| `bg` | `white` | onset map background: `white` or `black` |
| `tab` | `lattime` | lower tab: `lattime`, `lontime`, `eof`, `interann` |
| `tfield` | `total` | lat-time / lon-time field: `total` or `dev` (the HF component: data minus the harmonic fit) |
| `efield` | `dev` | EOF field: `dev` or `total` |
| `emode` | `1` | EOF mode shown: 1, 2 or 3 |
| `ifield` | `dev` | Interannual field: `dev` (each day minus the climatological harmonic fit) or `total` |
| `ismooth` | `1` | Interannual display smoothing: running-mean width in days (1 = none) |
| `icomp` | `zero` | Interannual bars: `zero` (interval mean), `before` or `after` (interval minus the equal span before/after it) |
| `iyears` | none | Interannual years used for the statistics, `[first, last]`; absent = all |

## Where sessions live

* **Library** (published, read-only in the app): `web/sessions/<folder>/<name>.ace.json`,
  one session per file so the history reads well in git, plus
  `web/sessions/index.json`, which lists them all (a static web site cannot list
  its own folders). Optional `web/sessions/folders.json`,
  `{"order": ["Start here", "Monsoons", ...]}`, puts folders in a chosen order;
  others follow alphabetically.
* **Workspace** (this browser): sessions you save in the app. Export them to a
  file to keep or share them; the app shows how many are not yet exported.
* **Files**: anything you export, email or receive. Drag `.ace.json` files onto
  the app, or use *Import…*, to bring them into the Workspace.

## Curating the library

```
aceprep sessions add export.ace.json      # split a collection into web/sessions/<folder>/
aceprep sessions index                    # rewrite web/sessions/index.json
aceprep sessions check                    # validate every file; flag datasets not in any store
aceprep sessions import-idl DIR           # convert IDL session JSON (ace_sessions_to_json.pro output)
```

In the app, *Export for library…* writes a collection with the folder you
choose for each session, ready for `aceprep sessions add`.

## Old IDL sessions

`tools/idl/ace_sessions_to_json.pro` turns the IDL `*.ACE.sav` files into
`*.session.json` (format `ace-idl-session/1`, the raw IDL `info` structure).
`aceprep sessions import-idl` maps them:

| IDL `info` | `state` |
|---|---|
| `var`, `level`, `dataset` | `ds` = `var.level.dataset` |
| `minlat/maxlat/minlon/maxlon[0]` (padded cell edges) | `box`, snapped to the cell centres inside |
| same, index `[1]`, when `zoomed` | `mapzoom` |
| `dates` = [centre, span] counted from `timeshift` | `int` = [(centre − timeshift) mod 365, span] |
| `timeshift` (0 or 182) | `t0` (0 or 181) |
| `lonshift` (0 or 180) | `lonc` = 180 − lonshift |
| `plot_type` 1–8 | `disp`: S1a→`a1amp`, S1p→`a1phase`, S2a→`a2amp`, S2p→`a2phase`, chron→`onset`, mean→`mean`, anom→`anom`, norm_anom→`anom` (noted) |
| `plot_type` 0 (npeaks) | `mean` (npeaks display not built yet; noted) |
| `peaktype` 0–3 | `kind`: 0 `rise`, 1 `crest`, 2 `fall`, 3 `dip` (as in IDL's menu and ace_isochrones.pro; the `peaktypestr` list stored in the sessions is mislabeled) |
| `shortcut`, `longcut` | `band` |
| `siglevel` | `sig` |
| `remove_semiannual` | `nharm` = 2 if set, else 1 |

The title is the file name with underscores as spaces; hints in the name
(`see timelat`, `see EOF`, …) choose the lower tab. The notes record the
original file and anything the new app cannot show yet (wind vectors,
animation).
