"""Command line: aceprep build | compare-legacy | list."""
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

    l = sub.add_parser("list", help="list datasets in the store")
    l.add_argument("--store", default="ace_store")
    l.set_defaults(func=cmd_list)

    a = p.parse_args(argv)
    a.func(a)


if __name__ == "__main__":
    main()
