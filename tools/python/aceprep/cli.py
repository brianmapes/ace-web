"""Command line: aceprep build | interann | sessions | serve | publish | list."""
from __future__ import annotations

import argparse
import json
import os
import sys
import time

from .io import read_climatology
from .store import read_catalog, write_dataset
from .survey import survey


def _progress(done, total):
    print(f"\r  surveyed {done}/{total} pixels", end="", file=sys.stderr, flush=True)
    if done == total:
        print(file=sys.stderr)


def default_name(path: str) -> str:
    """precip.0.CMAP.pentad.ltm.nc -> precip.0.CMAP"""
    base = os.path.basename(path)
    for suf in (".nc", ".ltm", ".day", ".pentad"):
        if base.endswith(suf):
            base = base[: -len(suf)]
    return base


def cmd_build(a):
    name = a.name or default_name(a.input)
    t0 = time.time()
    clim = read_climatology(a.input, a.var, idl_compat=a.idl_compat)
    print(f"{name}: {clim.var} {clim.data.shape} from {clim.n_input_times} time steps, "
          f"units {a.units or clim.units}")
    res = survey(clim.data, idl_compat=a.idl_compat, minsig=a.minsig, progress=_progress)
    entry = write_dataset(a.store, name, clim, res, units=a.units)
    print(f"{name}: {entry['n_peaks']} peaks (sig >= {res.minsig}) written to "
          f"{os.path.join(a.store, name)} in {time.time() - t0:.1f}s")


def cmd_compare(a):
    from .legacy import compare, infer_minsig, load_legacy
    leg = load_legacy(os.path.expanduser(a.wave))
    minsig = a.minsig if a.minsig is not None else infer_minsig(leg)
    clim = read_climatology(a.input, a.var, idl_compat=True)
    res = survey(clim.data, idl_compat=True, minsig=minsig, progress=_progress)
    rep = compare(res, clim.lat, leg)
    rep = {"name": default_name(a.input), "minsig": minsig, **rep}
    print(json.dumps(rep, indent=1, default=str))


def cmd_list(a):
    for d in read_catalog(a.store):
        print(f"{d['name']:30s} {d['nlat']}x{d['nlon']}  {d['units']:12s} "
              f"{d['n_peaks']:8d} peaks  built {d['built']}")


def cmd_sessions(a):
    from . import sessions as S
    stores = a.store if a.store is not None else S.default_stores()
    if a.action == "add":
        for p in S.add(a.files, a.lib, a.folder):
            print("wrote", p)
    elif a.action == "import-idl":
        datasets = S.known_datasets(stores)
        res = S.import_idl(a.src, a.lib, stores, a.folder)
        for dest, s in res:
            flag = "" if s["state"]["ds"] in datasets else "   [needs " + s["state"]["ds"] + "]"
            print(f"{os.path.relpath(dest, a.lib)}{flag}")
        print(f"imported {len(res)} sessions")
    if a.action in ("add", "import-idl", "index"):
        doc = S.build_index(a.lib)
        print(f"index.json: {len(doc['sessions'])} sessions in {len(doc['folders'])} folders")
    if a.action in ("check", "add", "import-idl"):
        probs = S.check_library(a.lib, stores)
        for rel, e in probs:
            print(f"  {rel}: {e}")
        print("check:", "all good" if not probs else f"{len(probs)} problem(s)")
        if a.action == "check" and probs:
            raise SystemExit(1)


def main(argv=None):
    p = argparse.ArgumentParser(prog="aceprep", description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="survey a climatology and write it into the store")
    b.add_argument("input", help="NetCDF climatology, (time=365|366|73, lat, lon) in any order")
    b.add_argument("--var", help="variable name (default: the 3-D variable)")
    b.add_argument("--name", help="dataset name (default: from the file name)")
    b.add_argument("--store", default="ace_store", help="Zarr store directory (default ace_store)")
    b.add_argument("--units", help="override the units attribute")
    b.add_argument("--minsig", type=float, help="significance cutoff (default 0.80; 0.85 with --idl-compat)")
    b.add_argument("--idl-compat", action="store_true", help="reproduce the legacy IDL survey exactly")
    b.set_defaults(func=cmd_build)

    c = sub.add_parser("compare-legacy", help="check an IDL-compatible survey against a legacy .wave.nc")
    c.add_argument("input", help="the climatology the legacy wave file was built from")
    c.add_argument("--wave", required=True, help="converted legacy file <name>.wave.nc")
    c.add_argument("--var")
    c.add_argument("--minsig", type=float, help="default: inferred from the legacy file")
    c.set_defaults(func=cmd_compare)

    t = sub.add_parser("export-test", help="write reference answers for web/tests.html")
    t.add_argument("--store", default="ace_store")
    t.add_argument("--out", default="web/tests/golden.json")
    t.set_defaults(func=lambda a: print(
        f"wrote {len(__import__('aceprep.golden', fromlist=['export']).export(a.store, a.out)['cases'])} cases to {a.out}"))

    se = sub.add_parser("sessions", help="manage the published session library (web/sessions/)")
    se.add_argument("--lib", default="web/sessions", help="library folder (default web/sessions)")
    se.add_argument("--store", action="append", default=None,
                    help="store(s) whose datasets sessions may use (default: ace_store and web/data/store)")
    ssub = se.add_subparsers(dest="action", required=True)
    sa = ssub.add_parser("add", help="add sessions from .ace.json files (one file per session in the library)")
    sa.add_argument("files", nargs="+")
    sa.add_argument("--folder", help="put them all in this folder (default: each session's own)")
    ssub.add_parser("index", help="rewrite index.json")
    ssub.add_parser("check", help="validate every library file")
    si = ssub.add_parser("import-idl", help="convert IDL session JSON (from ace_sessions_to_json.pro)")
    si.add_argument("src", help="folder of *.session.json files")
    si.add_argument("--folder", default="IDL sessions (2006)", help="top library folder for them")
    se.set_defaults(func=cmd_sessions)

    s = sub.add_parser("serve", help="run the web app locally (Pro mode)")
    s.add_argument("--source", action="append", default=[],
                   help="store folder to add (repeatable; default: the repo's ace_store/)")
    s.add_argument("--port", type=int, default=8765)
    s.add_argument("--no-browser", action="store_true")
    s.set_defaults(func=lambda a: __import__("aceprep.serve", fromlist=["serve"]).serve(
        a.source, a.port, not a.no_browser))

    pb = sub.add_parser("publish", help="assemble the static web site for an edition (see editions.yaml)")
    pb.add_argument("edition", help="edition name in editions.yaml, e.g. starter")
    pb.add_argument("--out", required=True, help="site folder (e.g. a clone of the GitHub Pages repository)")
    pb.add_argument("--store", default="ace_store")
    pb.set_defaults(func=lambda a: __import__("aceprep.publish", fromlist=["cmd_publish"]).cmd_publish(a))

    ia = sub.add_parser("interann", help="add each year's daily data to a dataset (for the Interannual tab)")
    ia.add_argument("name", help="dataset already in the store, e.g. precip.0.IMERG")
    ia.add_argument("files", nargs="+", help="NetCDF files of daily data with a time coordinate (e.g. one per year)")
    ia.add_argument("--var", help="variable name (default: the 3-D variable)")
    ia.add_argument("--store", default="ace_store")
    ia.add_argument("--round", type=float, help="round values to this step before compressing (e.g. 0.01)")
    ia.add_argument("--min-days", type=int, default=365, help="skip years with fewer days (default 365)")
    ia.set_defaults(func=lambda a: __import__("aceprep.interann", fromlist=["cmd_interann"]).cmd_interann(a))

    l = sub.add_parser("list", help="list datasets in the store")
    l.add_argument("--store", default="ace_store")
    l.set_defaults(func=cmd_list)

    a = p.parse_args(argv)
    a.func(a)


if __name__ == "__main__":
    main()
