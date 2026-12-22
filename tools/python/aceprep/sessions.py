"""`aceprep sessions`: manage the published session library (web/sessions/).

Format: docs/session-format.md ("ace-session/1"). One session per file in the
library, web/sessions/<folder>/<name>.ace.json, plus index.json listing them all.
Unknown fields are preserved everywhere.
"""
from __future__ import annotations

import datetime as dt
import glob
import json
import os
import re
import uuid

FORMAT = "ace-session/1"
INDEX_FORMAT = "ace-session-index/1"

# keys of the app's URL state (web/js/state.js DEFAULTS) and their shapes
STATE_KEYS = {
    "ds": str, "box": 4, "mapzoom": (1, 4), "lonc": float, "proj": ("ll", "np", "sp"), "pedge": float,
    "int": 2, "tszoom": 2, "t0": float, "disp": ("mean", "anom", "onset", "a1amp", "a1phase", "a2amp", "a2phase"),
    "nharm": (1, 2), "kind": ("rise", "fall", "crest", "dip"), "band": 2, "sig": float, "bg": ("white", "black"),
    "tab": ("lattime", "lontime", "eof", "interann"), "tfield": ("total", "dev"), "efield": ("total", "dev"),
    "emode": (1, 2, 3),
}

NS = uuid.UUID("0b6f4f2e-6c55-4a0c-9d3e-9f6a1b2ace00")     # for stable ids of imported sessions


# ---------------------------------------------------------------- files
def read_sessions(path: str) -> list[dict]:
    with open(path) as f:
        doc = json.load(f)
    if isinstance(doc, dict) and "sessions" in doc:
        if doc.get("format", FORMAT) != FORMAT:
            raise ValueError(f"{path}: format {doc.get('format')!r}, expected {FORMAT!r}")
        return list(doc["sessions"])
    if isinstance(doc, dict) and "state" in doc:          # a bare session
        return [doc]
    raise ValueError(f"{path}: not an {FORMAT} file")


def write_sessions(path: str, sessions: list[dict]):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w") as f:
        f.write(dumps({"format": FORMAT, "sessions": sessions}) + "\n")


def dumps(doc) -> str:
    """Indented JSON with short lists of numbers or strings kept on one line."""
    text = json.dumps(doc, indent=2, ensure_ascii=False)
    return re.sub(r"\[\s*((?:-?[\d.eE+-]+|\"[^\"\n]*\"|null)(?:,\s*(?:-?[\d.eE+-]+|\"[^\"\n]*\"|null))*)\s*\]",
                  lambda m: "[" + re.sub(r",\s+", ", ", m.group(1)) + "]", text)


def slug(text: str) -> str:
    s = re.sub(r"[^A-Za-z0-9._-]+", "-", text.strip()).strip("-._")
    return s[:80] or "session"


def folder_dir(folder: str) -> str:
    return "/".join(slug(p).lower() for p in folder.split("/") if p.strip())


def library_files(lib: str) -> list[str]:
    return sorted(glob.glob(os.path.join(lib, "**", "*.ace.json"), recursive=True))


def now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


# ---------------------------------------------------------------- datasets
def known_datasets(stores: list[str]) -> set[str]:
    names = set()
    for s in stores:
        p = os.path.join(s, "catalog.json")
        if os.path.exists(p):
            with open(p) as f:
                names |= {d["name"] for d in json.load(f).get("datasets", [])}
    return names


def default_stores(repo: str = ".") -> list[str]:
    return [p for p in (os.path.join(repo, "ace_store"), os.path.join(repo, "web", "data", "store"))
            if os.path.isdir(p)]


# ---------------------------------------------------------------- check
def check_session(s: dict, datasets: set[str] | None = None) -> list[str]:
    errs = []
    for k in ("id", "title", "state"):
        if k not in s:
            errs.append(f"missing {k!r}")
    st = s.get("state", {})
    if not isinstance(st, dict):
        return errs + ["state is not an object"]
    for k, v in st.items():
        rule = STATE_KEYS.get(k)
        if rule is None:
            continue                                          # unknown keys are allowed (kept)
        if v is None:
            continue
        if rule is str and not isinstance(v, str):
            errs.append(f"state.{k} should be text")
        elif rule is float and not isinstance(v, (int, float)):
            errs.append(f"state.{k} should be a number")
        elif isinstance(rule, int) and not (isinstance(v, list) and len(v) == rule):
            errs.append(f"state.{k} should be a list of {rule} numbers")
        elif isinstance(rule, tuple) and isinstance(rule[0], int) and k == "mapzoom":
            if not (isinstance(v, list) and len(v) in rule):
                errs.append("state.mapzoom should have 1 or 4 numbers")
        elif isinstance(rule, tuple) and k != "mapzoom" and v not in rule:
            errs.append(f"state.{k}={v!r} is not one of {list(rule)}")
    if datasets is not None and st.get("ds") and st["ds"] not in datasets:
        errs.append(f"dataset {st['ds']} is not in the store(s)")
    return errs


def check_library(lib: str, stores: list[str]) -> list[tuple[str, str]]:
    datasets = known_datasets(stores) if stores else None
    problems, ids = [], {}
    for path in library_files(lib):
        rel = os.path.relpath(path, lib)
        try:
            ss = read_sessions(path)
        except Exception as e:
            problems.append((rel, str(e)))
            continue
        if len(ss) != 1:
            problems.append((rel, f"library files hold one session each (found {len(ss)})"))
        for s in ss:
            for e in check_session(s, datasets):
                problems.append((rel, e))
            if s.get("id") in ids:
                problems.append((rel, f"same id as {ids[s['id']]}"))
            ids[s.get("id")] = rel
    return problems


# ---------------------------------------------------------------- add + index
def add(files: list[str], lib: str, folder: str | None = None) -> list[str]:
    """Split collections into one file per session under lib/<folder>/. A session
    whose id is already in the library replaces that file (wherever it was)."""
    existing = {}
    for p in library_files(lib):
        try:
            for s in read_sessions(p):
                existing[s.get("id")] = p
        except Exception:
            pass
    written = []
    for f in files:
        for s in read_sessions(f):
            s = dict(s)
            s.setdefault("id", str(uuid.uuid4()))
            if folder is not None:
                s["folder"] = folder
            s.setdefault("modified", now_iso())
            d = os.path.join(lib, folder_dir(s.get("folder", "")))
            name = s.get("source", {}).get("name") if isinstance(s.get("source"), dict) else None
            path = os.path.join(d, slug(name or s.get("title", "session")) + ".ace.json")
            old = existing.get(s["id"])
            if old and os.path.abspath(old) != os.path.abspath(path):
                os.remove(old)
            base, n = path[:-len(".ace.json")], 2
            while os.path.exists(path) and read_sessions(path)[0].get("id") != s["id"]:
                path = f"{base}-{n}.ace.json"        # a different session already has this name
                n += 1
            write_sessions(path, [s])
            existing[s["id"]] = path
            written.append(path)
    return written


def build_index(lib: str) -> dict:
    order = []
    fj = os.path.join(lib, "folders.json")
    if os.path.exists(fj):
        with open(fj) as f:
            order = json.load(f).get("order", [])
    entries = []
    for p in library_files(lib):
        for s in read_sessions(p):
            entries.append({"path": os.path.relpath(p, lib).replace(os.sep, "/"), **s})
    folders = set()
    for e in entries:
        parts = [x for x in e.get("folder", "").split("/") if x]
        for i in range(1, len(parts) + 1):
            folders.add("/".join(parts[:i]))

    def fkey(fo):
        top = fo.split("/")[0]
        return (order.index(top) if top in order else len(order), fo.lower())

    folder_list = sorted(folders, key=fkey)
    entries.sort(key=lambda e: (fkey(e.get("folder", "")) if e.get("folder") else (-1, ""),
                                e.get("order", 1e9), e.get("title", "").lower()))
    doc = {"format": INDEX_FORMAT, "generated": now_iso(), "folders": folder_list, "sessions": entries}
    with open(os.path.join(lib, "index.json"), "w") as f:
        json.dump(doc, f, indent=1, ensure_ascii=False)
        f.write("\n")
    return doc


# ---------------------------------------------------------------- IDL import
IDL_DISP = {1: "a1amp", 2: "a1phase", 3: "a2amp", 4: "a2phase", 5: "onset", 6: "mean", 7: "anom", 8: "anom", 0: "mean"}
IDL_DISP_NAME = ["number of peaks", "annual amplitude", "annual phase", "semiannual amplitude",
                 "semiannual phase", "event dates (isochrones)", "mean", "deviation from harmonic fit",
                 "standardized deviation"]
IDL_KIND = ["rise", "crest", "fall", "dip"]          # ace_isochrones.pro / IDL menu (not info.peaktypestr)
DATASET_ALIASES = {"olr.0.NCEP": ("olr.0.NOAA", "IDL used olr.0.NCEP, which is not in the store; "
                                                "this session uses olr.0.NOAA (NOAA interpolated OLR) instead.")}


def _centres_inside(grid, lo, hi, period=None):
    """Grid centres strictly inside the padded edges (lo, hi); for longitude,
    unwrapped copies of the grid count. Falls back to the centre nearest the middle."""
    import numpy as np
    g = np.asarray(grid, dtype=float)
    if period:
        k0 = int(np.floor((lo - g.max()) / period)) - 1
        g = np.concatenate([g + period * k for k in range(k0, k0 + 4)])
    inside = g[(g > lo + 1e-6) & (g < hi - 1e-6)]
    if inside.size:
        return float(inside.min()), float(inside.max())
    m = (lo + hi) / 2
    c = float(g[np.argmin(np.abs(g - m))])
    return c, c


def _grid(stores, name):
    import zarr
    for s in stores:
        try:
            g = zarr.open_group(s, mode="r")[name]
            return g["lat"][:], g["lon"][:]
        except Exception:
            continue
    return None


def _pretty(name: str) -> str:
    return re.sub(r"\s+", " ", name.replace("_", " ")).strip()


def convert_idl(path: str, rel: str, stores: list[str], datasets: set[str], top_folder: str) -> dict:
    with open(path) as f:
        doc = json.load(f)
    info = doc["variables"]["info"]
    stem = os.path.basename(path).replace(".session.json", "")
    m = re.match(r"^([a-z])_(.*)$", stem)
    order = ord(m.group(1)) - ord("a") if m else None
    title = _pretty(m.group(2) if m else stem)
    sub = os.path.dirname(rel)
    folder = top_folder + ("/" + _pretty(sub) if sub else "")
    notes = [f"Converted from the IDL ACE session file `{rel.replace('.session.json', '.ACE.sav')}`"
             f" (saved {doc.get('source_file_modified', '?')})."]

    ds = f"{info['var']}.{info['level']}.{info['dataset']}"
    idl_ds = ds
    if ds not in datasets and ds in DATASET_ALIASES and DATASET_ALIASES[ds][0] in datasets:
        ds, why = DATASET_ALIASES[ds]
        notes.append(why)
    elif ds not in datasets:
        notes.append(f"Needs dataset {ds}, which is not in the store yet.")

    timeshift = int(info.get("timeshift", 0) or 0)
    lonshift = int(info.get("lonshift", 0) or 0)
    lonc = (180 - lonshift) % 360
    centre, span = info["dates"]
    st = {"ds": ds, "int": [int((centre - timeshift) % 365), int(span)]}
    if timeshift:
        st["t0"] = 181

    grid = _grid(stores, ds)
    la0, la1 = info["minlat"][0], info["maxlat"][0]
    lo0, lo1 = info["minlon"][0], info["maxlon"][0]
    if grid is not None:
        lat, lon = grid
        a, b = _centres_inside(lat, la0, la1)
        c, d = _centres_inside(lon, lo0, lo1, period=360)
    else:
        hy, hx = float(info.get("dy", 2.5)) / 2, float(info.get("dx", 2.5)) / 2
        a, b, c, d = la0 + hy, la1 - hy, lo0 + hx, lo1 - hx
        a, b = (a, b) if a <= b else ((la0 + la1) / 2,) * 2
        c, d = (c, d) if c <= d else ((lo0 + lo1) / 2,) * 2
    if c < 0:
        c, d = c + 360, d + 360
    st["box"] = [round(a, 4), round(b, 4), round(c, 4), round(d, 4)]

    if info.get("zoomed"):
        z = [info["minlat"][1], info["maxlat"][1], info["minlon"][1], info["maxlon"][1]]
        if not (z[1] - z[0] >= 170 and z[3] - z[2] >= 350):
            mid = (z[2] + z[3]) / 2
            k = round((lonc - mid) / 360)
            st["mapzoom"] = [z[0], z[1], z[2] + 360 * k, z[3] + 360 * k]
    st["lonc"] = lonc

    pt = int(info.get("plot_type", 6))
    st["disp"] = IDL_DISP.get(pt, "mean")
    if pt == 0:
        notes.append("IDL showed the number-of-peaks map, which the web app does not have yet; showing the mean instead.")
    if pt == 8:
        notes.append("IDL showed the standardized deviation; the web app shows the plain deviation from the fit.")
    st["kind"] = IDL_KIND[int(info.get("peaktype", 2))]
    st["band"] = [int(info.get("shortcut", 25)), int(info.get("longcut", 140))]
    try:
        st["sig"] = float(str(info.get("siglevel", ".99")).strip())
    except ValueError:
        pass
    st["nharm"] = 2 if info.get("remove_semiannual", 1) else 1

    low = stem.lower()
    if "timelon" in low:
        st["tab"] = "lontime"
    elif "timelat" in low:
        st["tab"] = "lattime"
    elif "eof" in low:
        st["tab"] = "eof"
    if info.get("windflag"):
        notes.append("IDL overlaid wind vectors on the map (not in the web app yet).")
    if "anim" in low or info.get("anim"):
        notes.append("This view was meant to be animated through the season (not in the web app yet).")
    disp_name = IDL_DISP_NAME[pt] if 0 <= pt < len(IDL_DISP_NAME) else str(pt)
    notes.append(f"IDL settings: map = {disp_name}; events = {st['kind']}, periods "
                 f"{st['band'][0]}–{st['band'][1]} d, significance ≥ {st['sig']}.")

    created = None
    try:
        created = dt.datetime.strptime(doc.get("source_file_modified", ""), "%a %b %d %H:%M:%S %Y").isoformat()
    except ValueError:
        pass
    s = {
        "id": str(uuid.uuid5(NS, "idl:" + rel)),
        "title": title,
        "folder": folder,
        "notes": "\n\n".join(notes),
        **({"created": created} if created else {}),
        "modified": now_iso(),
        "state": {k: v for k, v in st.items()},
        "source": {"name": stem, "idl_file": rel.replace(".session.json", ".ACE.sav"), "idl_dataset": idl_ds,
                   "converted_by": "aceprep sessions import-idl"},
    }
    if order is not None:
        s["order"] = order
    return s


def import_idl(src: str, lib: str, stores: list[str], top_folder: str = "IDL sessions (2006)") -> list[tuple[str, dict]]:
    src = os.path.expanduser(src)
    datasets = known_datasets(stores)
    out = []
    for p in sorted(glob.glob(os.path.join(src, "**", "*.session.json"), recursive=True)):
        rel = os.path.relpath(p, src)
        s = convert_idl(p, rel, stores, datasets, top_folder)
        d = os.path.join(lib, folder_dir(s["folder"]))
        dest = os.path.join(d, slug(s["source"]["name"]) + ".ace.json")
        write_sessions(dest, [s])
        out.append((dest, s))
    return out
