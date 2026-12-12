"""V5.4d T4 (D3 prices, D4 grade and curve): the lint of data/network/modes.json.

Dev only, never shipped, stdlib only, no Godot:

    python tools/modes_check.py selftest   # the rules below catch what they claim to
    python tools/modes_check.py check      # CI: the committed file is sound
    python tools/modes_check.py n-cells    # the N (stand-in) cells, for a PR body

The file is written by hand from sources the author may audit, so the lint guards the shape,
not the numbers: every mode has every cell, every cell has a value in the unit its key fixes,
and a mark that says how far to trust it.

    V  the number is stated on the source page for exactly this thing (`where` = the URL and the
       paragraph, clause or table it was read on)
    P  a proxy: one case stands for all, a figure derived by division, an upgrade for a new
       line, another country (`where` as for V, `note` says what the proxy is)
    N  no source: a labelled stand-in (`source` starts "stand-in", `note` says what bounds it)

Rules past the shape: a tunnel costs more per km than the plain km it replaces, a station
centre at least an edge, a grade is a ratio under 15 %.
"""
import json
import math
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "data", "network", "modes.json")

MODES = ("motorway", "rail", "high_speed")
# key -> the one unit it may carry. `plain_km` is a bridge site's price in km of plain line.
UNITS = {
    "price_per_km": "EUR_M_per_km",
    "tunnel_per_km": "EUR_M_per_km",
    "bridge_navigable": "plain_km",
    "bridge_other": "plain_km",
    "station_centre": "EUR_M",
    "station_edge": "EUR_M",
    "max_grade": "ratio",
    "min_radius": "m",
    "planning_to_operation_months_per_km": "months_per_km",
    "speed_kmh": "km_per_h",
}
MARKS = ("V", "P", "N")
MAX_GRADE = 0.15


def problems(doc) -> list:
    """Every way `doc` breaks the rules; an empty list is a sound file."""
    out = []
    if not isinstance(doc, dict):
        return ["the file is not an object"]
    if doc.get("currency") != "EUR":
        out.append("currency must be \"EUR\"")
    modes = doc.get("modes")
    if not isinstance(modes, dict):
        return out + ["`modes` is missing or not an object"]
    if sorted(modes) != sorted(MODES):
        out.append("modes must be exactly %s, got %s" % (sorted(MODES), sorted(modes)))
    for mode in MODES:
        row = modes.get(mode)
        if not isinstance(row, dict):
            continue
        if sorted(row) != sorted(UNITS):
            out.append("%s: cells must be exactly %s, got %s" % (mode, sorted(UNITS), sorted(row)))
        for key in UNITS:
            if key in row:
                out += cell_problems("%s.%s" % (mode, key), key, row[key])
        vals = {k: v.get("value") for k, v in row.items() if isinstance(v, dict)}
        if all(_num(vals.get(k)) for k in ("price_per_km", "tunnel_per_km")) \
                and vals["tunnel_per_km"] <= vals["price_per_km"]:
            out.append("%s: a tunnel must cost more per km than a plain km" % mode)
        if all(_num(vals.get(k)) for k in ("station_centre", "station_edge")) \
                and vals["station_centre"] < vals["station_edge"]:
            out.append("%s: a station in a centre costs at least one at an edge" % mode)
    return out


def _num(v) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def cell_problems(name: str, key: str, c) -> list:
    if not isinstance(c, dict):
        return ["%s: a cell is an object" % name]
    out = []
    allowed = {"value", "unit", "mark", "source", "where", "note"}
    if set(c) - allowed:
        out.append("%s: unknown field(s) %s" % (name, sorted(set(c) - allowed)))
    if not _num(c.get("value")) or c["value"] <= 0:
        out.append("%s: value must be a number above 0" % name)
    elif key == "max_grade" and c["value"] > MAX_GRADE:
        out.append("%s: a grade is a ratio under %s, got %s" % (name, MAX_GRADE, c["value"]))
    if c.get("unit") != UNITS[key]:
        out.append("%s: unit must be %r, got %r" % (name, UNITS[key], c.get("unit")))
    mark = c.get("mark")
    if mark not in MARKS:
        out.append("%s: mark must be one of V P N, got %r" % (name, mark))
    src = c.get("source")
    if not isinstance(src, str) or not src.strip():
        out.append("%s: a source is required (N: \"stand-in ...\")" % name)
    elif mark == "N" and not src.startswith("stand-in"):
        out.append("%s: an N cell's source must start with \"stand-in\"" % name)
    elif mark in ("V", "P") and src.startswith("stand-in"):
        out.append("%s: a %s cell cannot be a stand-in" % (name, mark))
    where = c.get("where")
    if mark in ("V", "P"):
        if not isinstance(where, str) or not re.match(r"https?://\S+\s+\S", where):
            out.append("%s: a %s cell needs `where`: the URL and the paragraph, clause or table" % (name, mark))
    if mark in ("P", "N") and not (isinstance(c.get("note"), str) and c["note"].strip()):
        out.append("%s: a %s cell needs a `note` (what the proxy is, what bounds the stand-in)" % (name, mark))
    return out


def n_cells(doc) -> list:
    return ["%s.%s = %s %s" % (m, k, c["value"], c["unit"])
            for m in MODES for k, c in doc["modes"][m].items() if c["mark"] == "N"]


# ---------------------------------------------------------------- selftest

def _cell(key, mark="V", value=1.0):
    c = {"value": value, "unit": UNITS[key], "mark": mark, "source": "S",
         "where": "https://example.org/x para 1"}
    if mark == "N":
        c.update(source="stand-in", note="bounded by x")
        c.pop("where")
    if mark == "P":
        c["note"] = "one case"
    return c


def _sound() -> dict:
    row = {k: _cell(k) for k in UNITS}
    row["tunnel_per_km"]["value"] = 6.0
    row["station_centre"]["value"] = 5.0
    row["max_grade"]["value"] = 0.035
    return {"currency": "EUR", "modes": {m: json.loads(json.dumps(row)) for m in MODES}}


def selftest() -> int:
    fails = []

    def expect(doc, needle, label):
        got = problems(doc)
        if not any(needle in p for p in got):
            fails.append("%s: wanted a problem naming %r, got %r" % (label, needle, got))

    if problems(_sound()):
        fails.append("the sound sample must pass, got %r" % problems(_sound()))
    d = _sound(); d["modes"].pop("rail"); expect(d, "modes must be exactly", "a missing mode")
    d = _sound(); d["modes"]["rail"].pop("max_grade"); expect(d, "cells must be exactly", "a missing cell")
    d = _sound(); d["modes"]["rail"]["price_per_km"]["value"] = 0; expect(d, "value must be", "a zero price")
    d = _sound(); d["modes"]["rail"]["price_per_km"]["value"] = float("nan"); expect(d, "value must be", "NaN")
    d = _sound(); d["modes"]["rail"]["max_grade"]["value"] = 3.5; expect(d, "a grade is a ratio", "a percent as ratio")
    d = _sound(); d["modes"]["rail"]["min_radius"]["unit"] = "km"; expect(d, "unit must be", "a wrong unit")
    d = _sound(); d["modes"]["rail"]["min_radius"]["mark"] = "X"; expect(d, "mark must be", "a bad mark")
    d = _sound(); d["modes"]["rail"]["min_radius"]["source"] = ""; expect(d, "a source is required", "no source")
    d = _sound(); d["modes"]["rail"]["min_radius"].pop("where"); expect(d, "needs `where`", "V without where")
    d = _sound(); d["modes"]["rail"]["min_radius"]["where"] = "see report"; expect(d, "needs `where`", "where without URL")
    d = _sound(); d["modes"]["rail"]["min_radius"]["where"] = "see http"; expect(d, "needs `where`", "where that only says http")
    d = _sound(); d["modes"]["rail"]["min_radius"] = _cell("min_radius", "P"); d["modes"]["rail"]["min_radius"].pop("note")
    expect(d, "needs a `note`", "P without note")
    d = _sound(); d["modes"]["rail"]["min_radius"] = _cell("min_radius", "N"); d["modes"]["rail"]["min_radius"]["source"] = "a paper"
    expect(d, "must start with", "N that cites a source")
    d = _sound(); d["modes"]["rail"]["min_radius"]["source"] = "stand-in x"; expect(d, "cannot be a stand-in", "V that is a stand-in")
    d = _sound(); d["modes"]["rail"]["tunnel_per_km"]["value"] = 1.0; expect(d, "tunnel must cost more", "a cheap tunnel")
    d = _sound(); d["modes"]["rail"]["station_centre"]["value"] = 0.5; expect(d, "station in a centre", "centre under edge")
    d = _sound(); d["modes"]["rail"]["price_per_km"]["extra"] = 1; expect(d, "unknown field", "an extra field")
    d = _sound(); d["currency"] = "USD"; expect(d, "currency", "currency")
    d = _sound(); d["modes"]["rail"]["station_edge"] = _cell("station_edge", "N")
    if n_cells(d) != ["rail.station_edge = 1.0 EUR_M"]:
        fails.append("n_cells must list exactly the N cells, got %r" % n_cells(d))
    for f in fails:
        print("FAIL:", f, file=sys.stderr)
    print("modes_check selftest: %s" % ("all passed" if not fails else "%d failed" % len(fails)))
    return 1 if fails else 0


def check() -> int:
    with open(PATH, encoding="utf-8") as fh:
        doc = json.load(fh)
    got = problems(doc)
    for p in got:
        print("FAIL:", p, file=sys.stderr)
    if not got:
        marks = [c["mark"] for m in MODES for c in doc["modes"][m].values()]
        print("modes.json: %d cells, V %d, P %d, N %d" % (
            len(marks), marks.count("V"), marks.count("P"), marks.count("N")))
    return 1 if got else 0


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "selftest":
        sys.exit(selftest())
    if cmd == "check":
        sys.exit(check())
    if cmd == "n-cells":
        with open(PATH, encoding="utf-8") as fh:
            doc = json.load(fh)
        if problems(doc):
            sys.exit(check())
        print("\n".join(n_cells(doc)))
        sys.exit(0)
    print(__doc__)
    sys.exit(2)
