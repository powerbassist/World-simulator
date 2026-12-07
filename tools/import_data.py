#!/usr/bin/env python3
"""Regenerate data/nations/*.json (imported block only), data/geo/europe.geojson
and data/geo/world.geojson from the raw datasets in sources/. See
docs/data-sources.md and docs/data-architecture.md for the pipeline this
implements.
"""
import argparse
import csv
import itertools
import json
import math
import re
import sys
import zipfile
from collections import Counter
from functools import cache
from math import floor, log10
from pathlib import Path

from geo_shapes import (crossing_rings, dissolve, point_in_ring as _point_in_ring,
                        read_nuts3, region_features, simplify_shared)

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "sources"
NATIONS_DIR = ROOT / "data" / "nations"
GEO_OUT = ROOT / "data" / "geo" / "europe.geojson"
WORLD_OUT = ROOT / "data" / "geo" / "world.geojson"


def confined(path, root=ROOT):
    """Every path this importer writes is proven to resolve inside the repo
    before it is opened -- ids off the wire (Eurostat NUTS codes, GeoNames
    names) reach several of them, and a write target is not the place to
    discover one carries a traversal."""
    resolved = Path(path).resolve()
    base = Path(root).resolve()
    if resolved != base and base not in resolved.parents:
        raise RuntimeError("write path '%s' escapes '%s'" % (path, root))
    return resolved


# V3.3. The roster is EU-27 plus the two non-EU neighbours. The order is the
# original ten first so a diff of a re-import reads old-to-new; the new
# nineteen are alphabetical within themselves.
NATIONS = [
    "FRA", "DEU", "ITA", "ESP", "BEL", "NLD", "LUX", "CHE", "GBR", "AUT",
    "BGR", "HRV", "CYP", "CZE", "DNK", "EST", "FIN", "GRC", "HUN", "IRL",
    "LTU", "LVA", "MLT", "POL", "PRT", "ROU", "SVK", "SVN", "SWE",
    # V4.11, the neighbourhood: simulated, not playable. Appended after the 29 so
    # ANCHOR_POOL's slice stays the 29, in the order they entered.
    "NOR",
    "ISL",
    "SRB",
    "TUR",
    "ALB",
    "MKD",
    "MNE",
    "BIH",
    "UKR",
    "MDA",
    "XKX",
    "BLR",
]

# V4.11. The pooled statistics -- the cycle anchor's mean SD, CYCLE_COMMON_SHARE,
# the inflation persistence and the Phillips regression -- are measured over the
# 29, and the neighbours are measured AGAINST that anchor rather than into it.
# V3.3 let the pool grow and had to re-denominate CYCLE_AMPLITUDE_PCT 1.70 ->
# 3.245; Ukraine's and Bosnia's war and transition years would move every Union
# nation's amplitude again. Holding the pool keeps the 29's imported blocks
# byte-identical, so the V4.11 re-baseline is the neighbours' PRESENCE and not a
# re-instrumentation of everyone else. A slice rather than a second list, so the
# pool cannot drift from the roster it was swept on.
ANCHOR_POOL = NATIONS[:29]

# V4.11. Natural Earth's code for Kosovo is its own (`KOS`); the World Bank's and
# this roster's is `XKX`. Read at every ADM0_A3 the two geometry builders take.
GEO_ALIASES = {"KOS": "XKX"}

YEAR = 2024
USD_TO_EUR = 0.92

# V1.5b. The year the demographic trend is measured FROM. Every indicator is already
# fetched over date=2015:2024 (docs/data-sources.md), so a per-nation ageing slope
# costs one extra read of a series already on disk and no extra download.
#
# Measured rather than modelled, and that is the session's central call: a cohort
# machine driven by fertility and life expectancy re-derives, badly, a number the
# World Bank already publishes. A uniform 15-64 bucket predicts Luxembourg ages
# fastest of the ten; measured, it ages slowest (+0.142 pt/yr against France's
# +0.366). See docs/demography-model.md.
TREND_FROM_YEAR = 2015

# Drops overseas territories (e.g. French Guiana, Réunion) that bloat S8's map bounds.
# V3.3 widens the east edge from 32 to 35 for Cyprus (the island spans ~32.3-34.6 E
# and the old edge dropped every one of its polygons); the north span that actually
# binds the opening fit is unchanged, so the fit should not move -- computed, not
# assumed, and CITY_MIN_ZOOM is re-derived against the computed number.
#
# V4.11 widens it again, to -25..45, for the neighbourhood: Iceland reaches -24.5 W,
# Turkey 44.8 E and Ukraine 40.2 E. The fit is re-computed rather than assumed, and
# CITY_MIN_ZOOM re-derived against it, exactly as V3.3 did.
LON_MIN, LON_MAX = -25, 45
LAT_MIN, LAT_MAX = 34, 72

# U5b, the world backdrop. Deliberately the 1:110m file rather than the 1:50m one
# the roster uses: 242 countries at 1:50m is several megabytes of JSON parsed at
# every launch, larger than the satellite raster it would be drawn over, to gain
# detail nothing in the game can click on. Coordinates are rounded harder for the
# same reason -- 2 decimals is ~1 km, which is below one screen pixel at every
# zoom map_view.gd offers.
WORLD_SOURCE = "ne_110m_admin_0_countries.geojson"
WORLD_PRECISION = 2

# Square degrees of bounding box below which a world ring is dropped. At the
# furthest zoom out (~6 px per degree on a 1080p screen) a 1 deg² island is about
# 2.5 px across; the raster underneath still shows it, and a border polyline that
# small is a smudge rather than a coastline.
MIN_WORLD_RING_DEG2 = 1.0
# Outlines a roster nation already covers: its regions (EuroGlobalMap) take the whole island of
# Cyprus, so Northern Cyprus drawn again is a second line and tint across it
# (tests/test_world_overlap.gd).
WORLD_COVERED = {"CYN"}

INDICATORS = {
    "gdp": "NY.GDP.MKTP.CD",
    "population": "SP.POP.TOTL",
    "unemployment": "SL.UEM.TOTL.ZS",
    "agriculture": "NV.AGR.TOTL.ZS",
    "industry": "NV.IND.TOTL.ZS",
    "services": "NV.SRV.TOTL.ZS",
}

# V1.5b, read at TREND_FROM_YEAR as well as at YEAR. Split from INDICATORS above
# rather than merged into it because only these three are read twice, and a reader
# who cannot see which are which has to go and find out.
#
# Participation is the 15-64 rate, which is what makes it multiply the working share
# cleanly. It is also what lets companies_constants.LABOUR_FORCE_SHARE be DELETED
# rather than re-derived: that constant's own comment called 0.45 "the measured
# participation-times-working-age figure for the roster, not a dial", and the claim
# checks out for France (74.07 x 61.34 = 0.4543) and fails for Germany (79.94 x
# 62.89 = 0.5027). One constant right for one nation becomes two measured facts for
# all ten.
COHORT_INDICATORS = {
    "young": "SP.POP.0014.TO.ZS",
    "old": "SP.POP.65UP.TO.ZS",
    "participation": "SL.TLF.ACTI.ZS",
}

# V1.5c. The inequality statistic docs/tiers/v1.md section 5 books to this session as a
# "declared stopgap read" -- on the premise, stated at section 6, that the index CANNOT
# BE DERIVED because the model has no brackets, deciles or capital/labour split. That
# premise is right and it does not matter: the index does not have to be derived,
# because the World Bank publishes it. All ten nations, 7-9 years each, on the same
# provider, the same licence and the same download loop as everything above.
#
# Held apart from COHORT_INDICATORS for one reason: coverage is EU-SILC-based and
# SPARSE. Nothing is published at YEAR for any of the ten -- the latest is 2021 (GBR,
# NLD), 2022 (CHE, DEU) or 2023 (the other six) -- so this series alone needs a
# nearest-year fallback, and load_wb_indicator_for_year()'s exact-year match plus
# build_imported_block()'s sys.exit would refuse the whole import. Which year was
# actually used is written into the block, per nation, for the reason
# `_trend_from_year` is: a provenance record that names a year the number does not come
# from is worse than no record.
SPARSE_INDICATORS = {
    "gini": "SI.POV.GINI",
}

# V1.1e. Rule of law, docs/tiers/v1.md section 5's statistic handed to section 1's
# judiciary bullet at V1.5's decomposition -- and the third row in a row whose "cannot
# be derived" premise turned out to be about the model rather than about the world.
# V1.5b found age structure published, V1.5c found the Gini published, and the World
# Bank publishes this one too: all ten nations, all ten years of the window every
# indicator above already uses, no gaps at all, so it needs neither
# load_wb_indicator_nearest_year() nor a provenance year of its own.
#
# TWO THINGS ABOUT THE CODE, BOTH FOUND BY FETCHING IT RATHER THAN BY ASSUMING IT.
# The Worldwide Governance Indicators were re-coded: the `RL.EST` every citation of
# this series still names returns *"The indicator was not found. It may have been
# deleted or archived."* The live code is `GOV_WGI_RL.SC`, and it lives on WGI's own
# database rather than on the default one -- so this is the FIRST indicator in this
# file whose download line carries `&source=3`, which is why it sits on its own line in
# docs/data-sources.md the way V1.6a's different WINDOW does.
#
# The SCORE (0-100) rather than the ESTIMATE (-2.5..+2.5), and that is a units decision
# rather than a preference: every stock this project reads on a nation is already on a
# 0-100 scale -- approval, service_quality, unrest_pct, gini_index -- so the estimate
# would be the one quantity in the game needing a conversion nobody could check.
INSTITUTIONS_INDICATOR = "GOV_WGI_RL.SC"

# V1.6a. The business cycle's per-nation amplitude, and the FIRST indicator in this
# file read over a different window from everything above it -- which is the honest
# cost of the block and is recorded rather than absorbed.
#
# V1.5b's ageing slope cost "one extra read of a series already on disk and no extra
# download". This one cannot: measuring how volatile a country's growth is needs
# several cycles, and 2015-2024 contains one. The download line in docs/data-sources.md
# fetches this code alone over date=1990:2024.
#
# THE EXCLUSION IS THE BLOCK'S ONE EDITORIAL ACT AND IT IS LOAD-BEARING. On the window
# the rest of the file already uses, France's real-growth standard deviation is 3.333
# -- and 0.579 with 2020 and 2021 removed, a factor of 5.8. Every nation collapses the
# same way. A session that had reused the existing window would have shipped a
# "business cycle" whose entire amplitude was one pandemic, and it would have looked
# measured. A pandemic is an exogenous disaster, which docs/tiers/v1.md section 8 owns;
# a business cycle is "booms and recessions that arrive whether or not the player
# deserves them", which is section 6's. 2008-09 is NOT excluded, because a financial
# crisis IS a business cycle.
#
# The result is measured and it does not cluster: 1.262 (France) to 2.704
# (Luxembourg), a 2.14x spread whose ordering holds across five different windows.
CYCLE_INDICATOR = "NY.GDP.MKTP.KD.ZG"
CYCLE_FROM_YEAR = 1990
CYCLE_EXCLUDE_YEARS = [2020, 2021]

# V1.6b. Inflation: the per-nation anchor, and the two roster-wide constants
# src/sim/inflation_constants.gd needs. Reuses V1.6a's WINDOW but is still its own
# DOWNLOAD -- load_wb_indicator_series() reads sources/wb/{code}.json, one file per
# indicator code, so V1.5b's "one extra read of a series already on disk" does not
# transfer and docs/data-sources.md gains a second date=1990:2024 line.
#
# THE EXCLUSION LIST IS EMPTY AND THAT IS AN EDITORIAL ACT, not an omission. V1.6a
# drops 2020-21 from the growth series because a pandemic is an exogenous OUTPUT
# shock in a series measuring output, which docs/tiers/v1.md section 8 owns. The
# 2022-23 energy spike is a PRICE shock in a series measuring prices -- it is the
# thing this indicator exists to record, and dropping it would leave an inflation
# model calibrated on the thirty years in which nothing happened. So `_excludes` is
# written into every nation file as [] rather than left out, for the reason
# `inequality._year` is written: a provenance record that hides its own editorial
# act is worse than none.
#
# Keeping it costs what it should. Spain's mean over 1990-2024 is 2.90 against 2.62
# with 2022-23 removed, and Germany's 2.09 against 1.83.
PRICES_INDICATOR = "FP.CPI.TOTL.ZG"
PRICES_FROM_YEAR = 1990
PRICES_EXCLUDE_YEARS = []

# V4.11a2. The ANCHOR's one exclusion, a rule rather than a list: any year above this
# is a currency collapse and is dropped from that nation's anchor (build_prices_blocks
# says why). 100 % is the conventional line well below the 50 %-a-month Cagan
# definition, and above every measured year of the Union and of eleven of the twelve
# neighbours; the excluded years are written into the nation's own `_excludes`.
PRICES_HYPERINFLATION_PCT = 100.0

# V3.3. The ANCHOR's window is not the regression's window, and the nineteen are
# the reason. A 1990 start is the business-cycle series' window because measuring
# volatility wants several cycles -- but a mean over 1990-2024 for a post-communist
# economy is a mean over its transition decade: Croatia's measures 84.1 %/yr and
# Bulgaria's 57.2, against a loader bound of [-2, 20] that exists to catch broken
# downloads, and a game set in 2026 would simulate Slovenia as a 30 %-inflation
# country forever. V1.6b's own regression already told us which half of the window
# is the stable regime -- it is why the shipped slope is the euro-era one -- so the
# anchor is measured over the euro era, 1999-2024, for EVERY nation (Rule 1: no
# per-nation window). The ten's anchors move with it, down by 0.05-0.5 points, and
# that is a measured re-instrumentation recorded in BALANCE_PLAN.md's V3.3
# addendum, not a retune. The regression below keeps the long window, because the
# pre-euro/euro split IS its evidence.
ANCHOR_FROM_YEAR = 1999

# V1.6b. The Phillips regression needs unemployment over the SAME window as prices,
# not over the 2015-2024 one everything else reads it at. The wide download is a
# strict superset -- verified row by row, 100 overlapping rows, zero differing values
# -- and every other caller reaches this series through load_wb_indicator_for_year(),
# which matches an exact year. So the download was widened rather than duplicated,
# and this constant records that the widening is deliberate.
PRICES_UNEMPLOYMENT_INDICATOR = "SL.UEM.TOTL.ZS"

# V2.8. Energy. FIVE series on the loop already running, and the reason there is
# no second source: Eurostat's own nrg_ind_id carries GBR only to 2019 and CHE not
# at all, so the dataset every regional series since V2.2 came from is short in two
# nations by two different failures. World Bank covers 10 of 10.
#
# EG.ELC.RNEW.ZS INCLUDES HYDRO -- checked, not assumed: CHE reads 67.9 with hydro
# at 59.1, AUT 79.9 with hydro at 59.9. So the mix is THREE branches and hydro is
# not a fourth addend. EG.ELC.HYRO.ZS is deliberately not fetched: it would be a
# sub-share of one we already have, and a fourth key that is not part of the
# partition is a number a later reader will sum by mistake.
ENERGY_INDICATORS = {
    "energy_import_dependency_pct": "EG.IMP.CONS.ZS",
    "elc_fossil_pct": "EG.ELC.FOSL.ZS",
    "elc_nuclear_pct": "EG.ELC.NUCL.ZS",
    "elc_renewable_pct": "EG.ELC.RNEW.ZS",
    "energy_kwh_per_capita": "EG.USE.ELEC.KH.PC",
}

# V3.5. Total greenhouse-gas emissions per capita, tonnes of CO2 equivalent on the
# AR5 GWP set -- the mix's climate shadow, read rather than computed: the World Bank
# series is measured for all 29 at 2024 (the successor/AR4 codes are retired), so
# importing it costs one file and inventing it from the mix would be a number no
# dataset produced. Emissions.rebuild() starts from this and lets the fleet's
# displacement move it -- the same baseline-plus-deviation shape the energy block has.
EMISSIONS_INDICATOR = "EN.GHG.CO2.PC.CE.AR5"


def load_wb_indicator_for_year(code, year):
    path = SOURCES / "wb" / f"{code}.json"
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    out = {
        row["countryiso3code"]: row["value"]
        for row in (data[1] or [])
        if row["date"] == str(year)
    }
    for nid, by_year in AUTHORED_SERIES.get(code, {}).items():
        if nid in NATIONS and out.get(nid) is None and year in by_year:
            out[nid] = by_year[year]
    return out


# V4.11. A nearest-year series the World Bank publishes for NO year at all for a
# nation -- not thin, absent -- is read from a second MEASURED source, never
# invented. It only FILLS an absence: a nation the World Bank measures at any year
# keeps the World Bank's figure. Sources, each fetched into sources/ (lines in
# docs/data-sources.md):
#   - Our World in Data (CC BY 4.0). Its co2_per_capita tracks the World Bank's
#     EN.GHG.CO2.PC.CE.AR5 within ~5 % on the nations both carry (FRA 4.07 vs
#     4.16, DEU 7.02 vs 7.08, BIH 6.24 vs 6.54 at 2023). Kosovo has no iso code
#     there and is matched by name.
#   - Eurostat nrg_ind_id (the energy-dependency table), which carries the
#     Energy Community members and the EEA -- the direct measure of what
#     EG.IMP.CONS.ZS measures. (V4.11a1 first read Iceland's fossil share of
#     primary energy as a stand-in, 19.5 %; the direct figure is 16.8 %.)
# Spec: ("owid", file, column, name-or-None) | ("owid_ratio", file, numerator,
# denominator, scale, name-or-None) | ("eurostat", file, geo).
SUBSTITUTE_SERIES = {
    "EN.GHG.CO2.PC.CE.AR5": {"SRB": ("owid", "owid-co2-data.csv", "co2_per_capita", None),
                             "MNE": ("owid", "owid-co2-data.csv", "co2_per_capita", None),
                             "XKX": ("owid", "owid-co2-data.csv", "co2_per_capita", "Kosovo")},
    "EG.ELC.RNEW.ZS": {"ALB": ("owid", "owid-energy-data.csv", "renewables_share_elec", None)},
    "EG.IMP.CONS.ZS": {"ISL": ("eurostat", "nrg_ind_id_neighbours.json", "IS"),
                       "XKX": ("eurostat", "nrg_ind_id_neighbours.json", "XK")},
    # Demand, not generation: Kosovo imports ~28 % of its electricity, and the
    # World Bank series this stands in for is CONSUMPTION per head.
    "EG.USE.ELEC.KH.PC": {"XKX": ("owid_ratio", "owid-energy-data.csv",
                                  "electricity_demand", "population", 1e9, "Kosovo")},
}


def load_owid_latest(filename, column, nid, year, name=None, denominator=None, scale=1.0):
    """(value, year_used) for the latest year <= `year` carrying `column` (and
    `denominator`, when the figure is a ratio of two columns)."""
    path = SOURCES / "owid" / filename
    if not path.exists():
        sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
    best = None
    with open(path, encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if (row["country"] != name) if name else (row["iso_code"] != nid):
                continue
            if not row.get(column) or (denominator and not row.get(denominator)):
                continue
            y = int(row["year"])
            if y <= year and (best is None or y > best[1]):
                value = float(row[column])
                if denominator:
                    value = value * scale / float(row[denominator])
                best = (value, y)
    if best is None:
        sys.exit(f"{nid}: {filename} carries no {column} at or before {year}")
    return best


def load_eurostat_latest(filename, geo, year):
    """(value, year_used) from a cached single-series Eurostat response (one geo
    and time dimension left), the latest year <= `year`."""
    raw = load_jsonstat(filename, ["geo", "time"])
    best = None
    for (g, y), value in raw.items():
        if g == geo and int(y) <= year and (best is None or int(y) > best[1]):
            best = (value, int(y))
    if best is None:
        sys.exit(f"{geo}: {filename} carries no value at or before {year}")
    return best


def load_substitute(spec, nid, year):
    kind = spec[0]
    if kind == "owid":
        return load_owid_latest(spec[1], spec[2], nid, year, name=spec[3])
    if kind == "owid_ratio":
        return load_owid_latest(spec[1], spec[2], nid, year, name=spec[5],
                                denominator=spec[3], scale=spec[4])
    if kind == "eurostat":
        return load_eurostat_latest(spec[1], spec[2], year)
    sys.exit(f"unknown substitute source {kind}")


# V4.11a2. An EXACT-YEAR series (complete at YEAR for every nation, where a gap is
# a broken download) absent for a neighbour at YEAR is AUTHORED from the national
# statistician or central bank, on the `fiscal` block's precedent -- a number with
# its source, never a nearest-year read, so the 41's exact-year contract holds.
#   - Ukraine: the State Statistics Service suspended its labour-force survey under
#     martial law; the World Bank series stop at 2021. Unemployment 14.2 % is the
#     National Bank of Ukraine's 2024 estimate (Inflation Report, October 2024);
#     participation holds 2021's last measured 66.8 % -- no 2024 figure exists.
#   - Kosovo: no World Bank labour series at any year. Kosovo Agency of Statistics,
#     Labour Force Survey 2024: unemployment 10.8 %, activity 43.2 % (100 minus the
#     published 56.8 % inactivity); 2015: activity 37.6 %.
AUTHORED_SERIES = {
    "SL.UEM.TOTL.ZS": {"UKR": {2024: 14.2}, "XKX": {2024: 10.8}},
    "SL.TLF.ACTI.ZS": {"UKR": {2024: 66.8}, "XKX": {2024: 43.2, 2015: 37.6}},
}


def load_wb_indicator_nearest_year(code, year):
    """V1.5c. Value and the year it came from, per nation, for a series with gaps.

    Returns {iso3: (value, year_used)}. Nearest by absolute distance, ties broken
    toward the year ASKED FOR being the later one -- i.e. prefer a value from before
    the target over one from after it, because a Gini published after `YEAR` would
    describe a country the rest of the block does not.

    Deliberately not folded into load_wb_indicator_for_year(). Every other indicator
    is complete at both years, and a silent fallback on those would turn a missing
    2024 GDP -- which is a broken download and should stop the import -- into a
    quietly stale figure nobody notices.
    """
    path = SOURCES / "wb" / f"{code}.json"
    with open(path, encoding="utf-8") as f:
        data = json.load(f)

    by_nation = {}
    for row in (data[1] or []):
        if row["value"] is None:
            continue
        by_nation.setdefault(row["countryiso3code"], {})[int(row["date"])] = row["value"]

    out = {}
    for nid, series in by_nation.items():
        best = min(series, key=lambda y: (abs(y - year), y > year))
        out[nid] = (series[best], best)
    for nid, spec in SUBSTITUTE_SERIES.get(code, {}).items():
        if nid in NATIONS and nid not in out:
            out[nid] = load_substitute(spec, nid, year)
    return out


def round_sig(value, sig):
    if value == 0:
        return 0.0
    digits = sig - int(floor(log10(abs(value)))) - 1
    return round(value, digits)


def round_to_nearest(value, step):
    return int(round(value / step) * step)


def build_cohorts_block(nid, now, base, years):
    """V1.5b. Two age shares, their measured slopes, and the participation rate.

    The 15-64 share is deliberately NOT emitted: src/sim/demography.gd derives it as
    the residual 1 - young - old, so there is exactly one answer and a conservation
    bug is structurally impossible. That is _apply_growth_to_sectors()'s discipline,
    which keeps sector output summing to GDP with no reconciliation.

    Shares carry a LINEAR slope in points per year, because a share cannot compound;
    population carries a compound rate, because it does. The pair replaces
    economy_constants.POP_GROWTH_PCT, one flat 0.15 shared by all ten.
    """
    return {
        "young_pct": round(now["young"], 2),
        "old_pct": round(now["old"], 2),
        "young_pct_per_yr": round((now["young"] - base["young"]) / years, 3),
        "old_pct_per_yr": round((now["old"] - base["old"]) / years, 3),
        "participation_pct": round(now["participation"], 2),
        "pop_growth_pct": round(
            100.0 * ((now["population"] / base["population"]) ** (1.0 / years) - 1.0), 3
        ),
    }


def build_inequality_block(nid, now, base):
    """V1.5c. The Gini index and its measured slope, with the years both came from.

    `now` and `base` are (value, year_used) pairs from
    load_wb_indicator_nearest_year(). The slope divides by the ACTUAL span between the
    two years used, not by trend_years -- GBR's latest is 2021 and Austria's is 2023,
    so a shared denominator would understate one and overstate the other by two years
    of drift each.

    Same shape as the cohort slopes and for the same reason: an index cannot compound.
    The spread is real and the SIGNS DIFFER -- Spain 36.2 -> 33.4 falling against
    Germany 31.4 -> 33.7 rising -- which is what makes this a measured fact rather
    than the clustered `coalition_position` failure a stopgap would risk.
    """
    value, year_used = now
    base_value, base_year = base
    span = float(year_used - base_year)
    if span <= 0.0:
        sys.exit(
            f"{nid}: Gini is published for only one year ({year_used}) in the "
            f"downloaded window -- a slope cannot be measured from one point"
        )
    return {
        "gini_index": round(value, 2),
        "gini_index_per_yr": round((value - base_value) / span, 3),
        "_year": year_used,
        "_from_year": base_year,
    }


def build_energy_block(nid, energy):
    """V2.8. The imported.energy block for one nation.

    `energy` maps field name -> {nid: (value, year_used)} from
    load_wb_indicator_nearest_year(), called per series -- every one of the five
    has gaps somewhere in the roster (GBR's dependency stops 2019, RNEW stops
    2021), so the exact-year loader would refuse an import that is measurably
    fine.

    THE THREE SHARES ARE NORMALISED, not taken raw, for the same reason
    docs/data-sources.md already gives about the World Bank value-added
    indicators: fossil + nuclear + renewable sums to 94-99 % on its own (the
    residual is statistical difference and years that do not line up), so
    dividing by the sum is required, not optional polish.

    THE DEPENDENCY IS NOT CLAMPED. LUX reads 109.6 -- it imports more energy than
    it consumes and re-exports the difference. A clamp to [0, 100] here is a
    number no dataset measured.
    """
    out = {}
    years = {}
    for field in ENERGY_INDICATORS:
        if nid not in energy[field]:
            sys.exit(
                f"{nid}: no {ENERGY_INDICATORS[field]} value at ANY year in the "
                f"downloaded window -- World Bank energy coverage is 10 of 10, so "
                f"an absent nation is a broken download rather than a gap"
            )
        out[field], years[field] = energy[field][nid]
    total = out["elc_fossil_pct"] + out["elc_nuclear_pct"] + out["elc_renewable_pct"]
    if total <= 0.0:
        sys.exit(f"{nid}: electricity mix sums to {total!r} -- refusing to invent one")
    shares = {
        "fossil": round(out["elc_fossil_pct"] / total, 6),
        "nuclear": round(out["elc_nuclear_pct"] / total, 6),
        "renewable": round(out["elc_renewable_pct"] / total, 6),
    }
    # Rounding to 6dp leaves the sum one or two microshares off 1.0, which the
    # partition discipline reads as a mix that does not close. The residual goes to
    # the largest branch, the imported `sectors` block's own treatment, so the
    # content sums to EXACTLY 1.0 and src/sim/energy.gd's baseline is exact by
    # construction rather than by tolerance.
    residue = round(1.0 - sum(shares.values()), 6)
    if residue != 0:
        largest = max(shares, key=shares.get)
        shares[largest] = round(shares[largest] + residue, 6)
    return {
        "mix": shares,
        "import_dependency_pct": round(out["energy_import_dependency_pct"], 3),
        "kwh_per_capita": round(out["energy_kwh_per_capita"], 1),
        "_years": years,
    }


def build_emissions_block(nid, emissions):
    """V3.5. Total GHG per capita, tonnes CO2e, and the year the figure came from.

    One series through the nearest-year loader: the roster is complete at 2024
    (29 of 29, checked at probe time), so every nation reads the same vintage and
    the block is one value plus its `_year` -- V1.5c's shape minus the slope,
    because no sim reader needs a drift term yet and a slope nothing reads is
    V2.6b1's sited-but-unused register.
    """
    if nid not in emissions:
        sys.exit(
            f"{nid}: no {EMISSIONS_INDICATOR} value at ANY year in the downloaded "
            f"window -- World Bank GHG coverage is 29 of 29, so an absent nation "
            f"is a broken download rather than a gap"
        )
    value, year_used = emissions[nid]
    return {
        "co2e_per_capita_t": round(value, 2),
        "_year": year_used,
    }


def load_wb_indicator_series(code, lo, hi, exclude):
    """V1.6a. The whole series per nation over [lo, hi], with `exclude` years dropped.

    A third loader rather than a third use of one of the two above, and the reason is
    the same one that kept load_wb_indicator_nearest_year() separate: those two answer
    "what was the value at a year", which is what every block but this one needs. This
    answers "what did the series DO", and folding it in would give the other callers a
    silent way to read a window when they meant to read a year.
    """
    path = SOURCES / "wb" / f"{code}.json"
    with open(path, encoding="utf-8") as f:
        data = json.load(f)

    out = {}
    for row in (data[1] or []):
        if row["value"] is None:
            continue
        y = int(row["date"])
        if y < lo or y > hi or y in exclude:
            continue
        out.setdefault(row["countryiso3code"], {})[y] = row["value"]
    return out


def build_cycle_blocks(series):
    """V1.6a. Per-nation growth volatility, and each nation's ratio to the roster mean.

    THE ONLY BLOCK IN THIS FILE THAT NEEDS THE WHOLE ROSTER AT ONCE, which is why it is
    a function over all ten and returns a dict, where build_cohorts_block() and
    build_inequality_block() each take one nation. The denominator is the mean of the
    ten standard deviations, so `amplitude_rel` says "how volatile is this country
    compared with a European average" and src/sim/cycle_constants.gd's
    CYCLE_AMPLITUDE_PCT is then the amplitude OF that average.

    Anchored on the roster mean rather than on France, and that is
    docs/media-model.md's correction inherited rather than rediscovered: V1.5d
    anchored a deviation on the player's own nation and needed a constant near 250 for
    it. A mean anchor makes the swept constant mean the same thing for all ten.

    Population-weighting the mean was considered and dropped. It would put the anchor
    within a rounding error of Germany-plus-France and make Luxembourg's ratio a
    statement about Germany, where the unweighted mean makes it a statement about
    "a European economy" -- which is what the constant it scales claims to be.
    """
    sd = {}
    for nid in NATIONS:
        values = list(series.get(nid, {}).values())
        # Five is the fewest a standard deviation says anything about, and the roster
        # has 33 each. A window this short is a broken download, not a quiet country.
        if len(values) < 5:
            sys.exit(
                f"{nid}: only {len(values)} usable years of {CYCLE_INDICATOR} in "
                f"[{CYCLE_FROM_YEAR}, {YEAR}] excluding {CYCLE_EXCLUDE_YEARS} -- "
                f"a growth volatility cannot be measured from that"
            )
        mean = sum(values) / len(values)
        sd[nid] = (sum((v - mean) ** 2 for v in values) / len(values)) ** 0.5

    roster_mean = sum(sd[nid] for nid in ANCHOR_POOL) / len(ANCHOR_POOL)
    if roster_mean <= 0.0:
        sys.exit("every nation's growth volatility is zero -- the series is empty")

    # V1.6a. src/sim/cycle_constants.gd's CYCLE_COMMON_SHARE, printed rather than
    # written into a nation file, because it is ONE number for the whole roster and a
    # per-nation copy of it would be one quantity written ten times.
    #
    # It is why that constant is measured rather than swept. Two different statistics
    # of the same series are printed and they agree: the variance share of the common
    # factor, and the mean pairwise correlation. Two methods agreeing is what makes
    # this a measurement instead of a plausible number -- V1.5c's two-harness rule,
    # applied to data rather than to a probe.
    years = sorted(set.intersection(*[set(series[nid]) for nid in ANCHOR_POOL]))
    dev = {
        nid: [series[nid][y] - sum(series[nid][z] for z in years) / len(years) for y in years]
        for nid in ANCHOR_POOL
    }
    common = [sum(dev[nid][i] for nid in ANCHOR_POOL) / len(ANCHOR_POOL) for i in range(len(years))]

    def pvar(xs):
        m = sum(xs) / len(xs)
        return sum((x - m) ** 2 for x in xs) / len(xs)

    var_share = pvar(common) / (sum(pvar(dev[nid]) for nid in ANCHOR_POOL) / len(ANCHOR_POOL))
    cors = []
    for i, a in enumerate(ANCHOR_POOL):
        for b in ANCHOR_POOL[i + 1:]:
            cov = sum(dev[a][k] * dev[b][k] for k in range(len(years))) / len(years)
            cors.append(cov / (pvar(dev[a]) * pvar(dev[b])) ** 0.5)
    print(
        f"cycle: common variance share {var_share:.4f} over {len(years)} years "
        f"(mean pairwise correlation {sum(cors) / len(cors):.4f}) "
        f"-- src/sim/cycle_constants.gd CYCLE_COMMON_SHARE"
    )

    return {
        nid: {
            "amplitude_rel": round(sd[nid] / roster_mean, 3),
            "growth_sd_pct": round(sd[nid], 3),
            "_from_year": CYCLE_FROM_YEAR,
            "_to_year": YEAR,
            "_excludes": list(CYCLE_EXCLUDE_YEARS),
        }
        for nid in NATIONS
    }


def _ols(xs, ys):
    """Slope and Pearson r of a simple regression. Returns (slope, r, n)."""
    n = len(xs)
    mx = sum(xs) / n
    my = sum(ys) / n
    sxy = sum((a - mx) * (b - my) for a, b in zip(xs, ys))
    sxx = sum((a - mx) ** 2 for a in xs)
    syy = sum((b - my) ** 2 for b in ys)
    if sxx <= 0.0 or syy <= 0.0:
        sys.exit("prices: a regression input has zero variance -- the series is flat")
    return sxy / sxx, sxy / (sxx * syy) ** 0.5, n


def build_prices_blocks(series, unemployment):
    """V1.6b. The per-nation inflation anchor, and the two constants measured off it.

    The second block in this file that needs the whole roster at once, and for a
    different reason from build_cycle_blocks(): that one needs the roster to form a
    RATIO, this one needs it to pool a REGRESSION. The anchor itself is per nation and
    could have been built one at a time; the two printed constants could not.

    WHAT IS MEASURED HERE IS NOT WHAT docs/tiers/v1.md section 6 ASKED FOR, and the
    refutation is the session's finding rather than an inconvenience. The ROADMAP row
    specifies "a price pressure from the gap, the impulse and (a)'s shock". Regressed
    against an output gap built the way src/sim/economy.gd builds one -- the running
    sum of (growth - own-mean growth), per nation, demeaned -- the output gap carries
    NO SIGNAL and its sign FLIPS between sub-samples: +0.204 pre-euro, +0.098 in the
    euro era, -0.140 pooled. The UNEMPLOYMENT gap carries a stable, correctly-signed
    Phillips relation in both disjoint halves. So the model reads unemployment, which
    is docs/economy-model.md's own treatment of Okun -- the honest textbook
    relationship rather than a bespoke one -- and it dissolves the row's other defect
    for free, because the gap and the impulses that fill it were one quantity written
    three times.

    Both sub-sample slopes are printed, not just the pooled one. Two disjoint windows
    agreeing on sign is V1.6a's cross-check discipline, and the pooled figure is
    attenuated by pooling two regimes with different means -- so it is the WEAKEST of
    the three and would be the wrong one to ship.
    """
    anchors = {}
    hyper = {}
    for nid in NATIONS:
        # V4.11a2. HYPERINFLATION YEARS ARE NOT THE REGIME, for every nation (Rule 1):
        # a year above PRICES_HYPERINFLATION_PCT is a monetary collapse, the
        # pandemic's role in the cycle series -- an exogenous disaster, not the
        # inflation a government lives with. Belarus is the case that measured it:
        # 293.7 % in 1999 and 168.6 % in 2000 put its euro-era mean at 34.8 %/yr,
        # above src/sim/inflation_constants.gd's runtime clamp of 30, so the clamp
        # would have been setting the model (the V1.5c failure). Without them it is
        # 18.5. No Union nation and no other neighbour reaches 100 % in the window
        # (Serbia's 95.0 in 2001 is the nearest), so every other anchor is unchanged.
        hyper[nid] = sorted(y for y, v in series.get(nid, {}).items()
                            if y >= ANCHOR_FROM_YEAR and v > PRICES_HYPERINFLATION_PCT)
        values = [v for y, v in series.get(nid, {}).items()
                  if y >= ANCHOR_FROM_YEAR and y not in hyper[nid]]
        if len(values) < 5:
            sys.exit(
                f"{nid}: only {len(values)} usable years of {PRICES_INDICATOR} in "
                f"[{ANCHOR_FROM_YEAR}, {YEAR}] -- an anchor cannot be measured "
                f"from that"
            )
        anchors[nid] = sum(values) / len(values)

    # Persistence, as an AR(1) on each nation's own deviation from its own anchor.
    # Demeaned per nation so the pooled fit measures how sticky inflation IS, not how
    # different the ten countries are from each other.
    lag_x, lag_y = [], []
    for nid in ANCHOR_POOL:
        years = sorted(series[nid])
        for i, y in enumerate(years):
            dev = series[nid][y] - anchors[nid]
            if i > 0 and years[i - 1] == y - 1:
                lag_x.append(series[nid][years[i - 1]] - anchors[nid])
                lag_y.append(dev)

    rho, rho_r, rho_n = _ols(lag_x, lag_y)

    # The Phillips slope, on three windows. `u_mean` is the nation's own average
    # unemployment over the same window -- a stand-in for the structural rate, which
    # is exactly what src/sim/economy.gd's `structural_unemployment_pct` is.
    def slope(lo, hi):
        xs, ys = [], []
        for nid in ANCHOR_POOL:
            years = [
                y for y in sorted(series[nid])
                if lo <= y <= hi and y in unemployment.get(nid, {})
            ]
            if len(years) < 5:
                continue
            us = [unemployment[nid][y] for y in years]
            ps = [series[nid][y] for y in years]
            um = sum(us) / len(us)
            pm = sum(ps) / len(ps)
            for i in range(len(years)):
                xs.append(us[i] - um)
                ys.append(ps[i] - pm)
        return _ols(xs, ys)

    pre = slope(PRICES_FROM_YEAR, 1998)
    euro = slope(1999, YEAR)
    pooled = slope(PRICES_FROM_YEAR, YEAR)

    print(
        f"prices: persistence rho {rho:.4f} (r {rho_r:.3f}, n {rho_n}) "
        f"-- src/sim/inflation_constants.gd INFLATION_PERSISTENCE"
    )
    # Sign flip is deliberate. The regression is pi on (u - u_mean) and so comes back
    # negative; the model writes target = anchor + BETA * (structural - u), so BETA is
    # the same slope with the argument the other way round and is POSITIVE.
    print(
        f"prices: Phillips slope on the unemployment gap -- "
        f"pre-euro {-pre[0]:.4f} (r {pre[1]:.3f}, n {pre[2]}), "
        f"euro era {-euro[0]:.4f} (r {euro[1]:.3f}, n {euro[2]}), "
        f"pooled {-pooled[0]:.4f} (r {pooled[1]:.3f}, n {pooled[2]}) "
        f"-- src/sim/inflation_constants.gd INFLATION_UNEMP_BETA"
    )

    return {
        nid: {
            "inflation_pct": round(anchors[nid], 3),
            "_from_year": ANCHOR_FROM_YEAR,
            "_to_year": YEAR,
            "_excludes": sorted(set(PRICES_EXCLUDE_YEARS) | set(hyper[nid])),
        }
        for nid in NATIONS
    }


def build_imported_block(year):
    every = dict(INDICATORS)
    every.update(COHORT_INDICATORS)
    wb = {name: load_wb_indicator_for_year(code, year) for name, code in every.items()}
    # The trend year needs the cohort indicators and population; reading the whole
    # set is one dict comprehension over files already open and keeps the two passes
    # symmetrical, which is worth more than the four values it discards.
    wb_base = {
        name: load_wb_indicator_for_year(code, TREND_FROM_YEAR)
        for name, code in every.items()
    }
    trend_years = float(year - TREND_FROM_YEAR)
    if trend_years <= 0.0:
        sys.exit(f"--year {year} is not after TREND_FROM_YEAR {TREND_FROM_YEAR}")

    # V1.5c, read through the nearest-year loader rather than the exact-year one --
    # see SPARSE_INDICATORS.
    sparse = {
        name: load_wb_indicator_nearest_year(code, year)
        for name, code in SPARSE_INDICATORS.items()
    }
    sparse_base = {
        name: load_wb_indicator_nearest_year(code, TREND_FROM_YEAR)
        for name, code in SPARSE_INDICATORS.items()
    }

    # V1.1e. Complete at `year` for all ten, so the exact-year loader every complete
    # series uses -- a missing value here is a broken download and should stop the
    # import, which is load_wb_indicator_nearest_year()'s own docstring reason for not
    # being the default.
    institutions = load_wb_indicator_for_year(INSTITUTIONS_INDICATOR, year)

    # V2.8. Five energy series, every one through the nearest-year loader -- see
    # build_energy_block() for why none of the five is complete at `year`.
    energy = {
        name: load_wb_indicator_nearest_year(code, year)
        for name, code in ENERGY_INDICATORS.items()
    }

    # V3.5. One GHG series, nearest-year for the loader's symmetry -- the roster is
    # complete at 2024, so in practice nothing falls back.
    emissions = load_wb_indicator_nearest_year(EMISSIONS_INDICATOR, year)

    # V1.6a. Computed once for all ten before the loop, because `amplitude_rel` is a
    # ratio against the roster mean and so cannot be built one nation at a time --
    # the only block here with that shape. See build_cycle_blocks().
    cycle_blocks = build_cycle_blocks(
        load_wb_indicator_series(
            CYCLE_INDICATOR, CYCLE_FROM_YEAR, year, CYCLE_EXCLUDE_YEARS
        )
    )

    # V1.6b. Same shape and the same reason as the line above, one session on. See
    # build_prices_blocks() for why the regression it prints reads unemployment
    # rather than the output gap docs/tiers/v1.md section 6 names.
    prices_blocks = build_prices_blocks(
        load_wb_indicator_series(
            PRICES_INDICATOR, PRICES_FROM_YEAR, year, PRICES_EXCLUDE_YEARS
        ),
        load_wb_indicator_series(
            PRICES_UNEMPLOYMENT_INDICATOR, PRICES_FROM_YEAR, year, []
        ),
    )

    imported = {}
    for nid in NATIONS:
        values = {name: wb[name].get(nid) for name in every}
        missing = [name for name, v in values.items() if v is None]
        if missing:
            sys.exit(f"{nid}: missing {year} data for indicators {missing}")

        base = {name: wb_base[name].get(nid) for name in COHORT_INDICATORS}
        base["population"] = wb_base["population"].get(nid)
        missing_base = [name for name, v in base.items() if v is None]
        if missing_base:
            sys.exit(
                f"{nid}: missing {TREND_FROM_YEAR} data for indicators {missing_base} "
                f"-- the demographic slope cannot be measured without both years"
            )

        if institutions.get(nid) is None:
            sys.exit(
                f"{nid}: missing {year} data for {INSTITUTIONS_INDICATOR} -- rule of "
                f"law is complete for all ten on this window, so an absent value is a "
                f"broken download rather than a gap to fall back from"
            )

        missing_sparse = [name for name in SPARSE_INDICATORS if nid not in sparse[name]]
        if missing_sparse:
            sys.exit(
                f"{nid}: no {missing_sparse} value at ANY year in the downloaded "
                f"window -- the nearest-year fallback had nothing to fall back to"
            )

        gdp_eur_bn = round_sig(values["gdp"] * USD_TO_EUR / 1e9, 3)
        population = round_to_nearest(values["population"], 100_000)
        unemployment_pct = round(values["unemployment"], 1)

        sector_sum = values["agriculture"] + values["industry"] + values["services"]
        sectors = {
            "agriculture": round(values["agriculture"] / sector_sum, 3),
            "industry": round(values["industry"] / sector_sum, 3),
            "services": round(values["services"] / sector_sum, 3),
        }
        residue = round(1.0 - sum(sectors.values()), 3)
        if residue != 0:
            largest = max(sectors, key=sectors.get)
            sectors[largest] = round(sectors[largest] + residue, 3)

        imported[nid] = {
            "_source": "worldbank",
            "_year": year,
            # V1.5b. Without this the provenance record lies: `_year` alone claims the
            # block describes one year, and the cohort slopes describe two.
            "_trend_from_year": TREND_FROM_YEAR,
            "_usd_eur": USD_TO_EUR,
            "population": population,
            "gdp_eur_bn": gdp_eur_bn,
            "unemployment_pct": unemployment_pct,
            "sectors": sectors,
            "cohorts": build_cohorts_block(nid, values, base, trend_years),
            "inequality": build_inequality_block(
                nid, sparse["gini"][nid], sparse_base["gini"][nid]
            ),
            "cycle": cycle_blocks[nid],
            "prices": prices_blocks[nid],
            "energy": build_energy_block(nid, energy),
            "emissions": build_emissions_block(nid, emissions),
            # V1.1e. One decimal, `unemployment_pct`'s and `gini_index`'s treatment.
            # No provenance keys and no slope: the series is read at the block's own
            # `_year` on the block's own window, so `_year` above already describes it.
            # The measured slope EXISTS -- nine of the ten fall over 2015-2024 and only
            # Italy rises -- and it is deliberately not imported, because a court that
            # weakens every year on its own is the permanent monotone charge
            # docs/defence-model.md names, and V1.5c's Gini drift is a stopgap standing
            # in for levers that do not exist where this one has a lever from day one.
            # See docs/judiciary-model.md.
            "institutions": {
                "rule_of_law_score": round(institutions[nid], 1),
            },
        }
    return imported


def write_nation_file(nid, imported_block):
    """Refreshes ONLY the `imported` block, preserving every other key and its order.

    It used to enumerate the keys it kept -- id, name, geo_id, capital, playable,
    government, fiscal, imported -- and rebuild the file from that list. Which meant
    that every top-level field a later session added was SILENTLY DELETED the next
    time anyone ran the import, and two already had been: U6b's `leader` block and
    the `flag` block. Found at V1.5b by diffing the ten files after an import and
    asking why the change was larger than the block it added.

    Rebuilding from the file's own key order preserves whatever is there, so this
    cannot happen again -- there is no list to forget to update. The docstring at the
    top of this function's error message already claimed this was the behaviour; now
    it is.
    """
    path = NATIONS_DIR / f"{nid}.json"
    if not path.exists():
        sys.exit(f"{nid}: {path} does not exist. The import script never creates "
                  f"nation files, only refreshes the 'imported' block of an existing one.")

    with open(path, encoding="utf-8") as f:
        nation = json.load(f)

    if "imported" not in nation:
        sys.exit(f"{nid}: {path} has no 'imported' block to refresh")

    ordered = {key: nation[key] for key in nation}
    ordered["imported"] = imported_block

    text = json.dumps(ordered, ensure_ascii=False, indent=2)
    confined(path).write_text(compact_scalar_arrays(text) + "\n", encoding="utf-8", newline="\n")


# A flat array of scalars, exploded by indent=2 over one line per element.
FLAT_ARRAY = re.compile(r"\[\s*\n\s*([^\[\]{}]*?)\s*\n\s*\]", re.DOTALL)


def compact_scalar_arrays(text):
    """Puts `["BEL", "CHE"]` back on one line, the way the nation files are written.

    json.dumps(indent=2) explodes every array, so without this an import rewrites
    `neighbours` and `flag.bands` in all ten files and the demographic block arrives
    buried in twenty lines of formatting churn. That matters beyond tidiness: the
    check that an import added ONLY what it claims to add is only readable if the
    script's output already matches what is committed.

    Scalars only -- an array holding an object or another array keeps its indented
    form, which is what leaves data/geo/ untouched (it uses write_geojson, not this).
    """
    return FLAT_ARRAY.sub(lambda m: "[" + " ".join(m.group(1).split()) + "]", text)


def bbox_outside(ring):
    lons = [pt[0] for pt in ring]
    lats = [pt[1] for pt in ring]
    return (max(lons) < LON_MIN or min(lons) > LON_MAX
            or max(lats) < LAT_MIN or min(lats) > LAT_MAX)


def clean_ring(ring, precision=4):
    rounded = [[round(pt[0], precision), round(pt[1], precision)] for pt in ring]
    cleaned = [rounded[0]]
    for pt in rounded[1:]:
        if pt != cleaned[-1]:
            cleaned.append(pt)
    return cleaned


def bbox_area(ring):
    lons = [pt[0] for pt in ring]
    lats = [pt[1] for pt in ring]
    return (max(lons) - min(lons)) * (max(lats) - min(lats))


def label_point(props):
    """Natural Earth's own label anchor, which is placed by hand and is a better
    anchor than a polygon centroid -- France's centroid is fine, Norway's is in
    Sweden. Falls back to nothing rather than guessing; map_view.gd skips a nation
    with no label point instead of drawing one in the wrong country."""
    lon = props.get("LABEL_X")
    lat = props.get("LABEL_Y")
    if lon is None or lat is None:
        return {}
    return {"label_lon": round(float(lon), 4), "label_lat": round(float(lat), 4)}


def build_geo(region_geo):
    """One feature per roster nation: its outline is the DISSOLVE of its own regions in
    `region_geo` (the drawn, shared-simplified geometry written to regions.geojson), so the
    national line and the region edges are the same vertices -- the map draws the home mark
    and every border from this file and the regions from that one, and when the two came from
    different sources (NE 1:50m against EuroGlobalMap) the line ran beside the edge it
    outlines. Natural Earth supplies each nation's label anchor, which stays as it was, and the
    outlying islands no region reaches (Jan Mayen: its NUTS code is outside the game's regions):
    a 1:50m ring of the nation, DRAWN_MIN_AREA or larger, whose box touches no region of anyone.
    """
    path = SOURCES / "ne_50m_admin_0_countries.geojson"
    with open(path, encoding="utf-8") as f:
        ne = json.load(f)

    labels, rings = {}, {}
    for feature in ne["features"]:
        # Never ISO_A3 -- it is "-99" for France in this dataset.
        adm0 = feature["properties"].get("ADM0_A3")
        adm0 = GEO_ALIASES.get(adm0, adm0)
        if adm0 in NATIONS:
            labels[adm0] = label_point(feature["properties"])
            geom = feature["geometry"]
            parts = geom["coordinates"] if geom["type"] == "MultiPolygon" else [geom["coordinates"]]
            rings[adm0] = [part[0] for part in parts if not bbox_outside(part[0])]

    polygons = {}
    for feature in region_geo["features"]:
        polygons.setdefault(feature["properties"]["nation"], []).extend(feature["geometry"]["coordinates"])

    missing = [n for n in NATIONS if n not in polygons or not labels.get(n)]
    if missing:
        sys.exit(f"missing regions or label anchor for: {missing}")

    boxes = [ring_box(poly[0]) for parts in polygons.values() for poly in parts]
    features = []
    for nid in sorted(NATIONS):
        props = {"id": nid}
        props.update(labels.get(nid, {}))
        outlying = [[clean_ring(ring)] for ring in rings.get(nid, ())
                    if bbox_area(ring) >= DRAWN_MIN_AREA and not any(boxes_touch(ring_box(ring), b) for b in boxes)]
        features.append({
            "type": "Feature",
            "properties": props,
            "geometry": {"type": "MultiPolygon", "coordinates": dissolve(polygons[nid]) + outlying},
        })
    return {"type": "FeatureCollection", "features": features}


def ring_box(ring):
    return (min(p[0] for p in ring), min(p[1] for p in ring), max(p[0] for p in ring), max(p[1] for p in ring))


def boxes_touch(a, b):
    return a[0] <= b[2] and b[0] <= a[2] and a[1] <= b[3] and b[1] <= a[3]


def build_world():
    """The backdrop beyond the roster: every country the game does not simulate,
    as outlines only.

    Excludes the ten in NATIONS on purpose. They come from europe.geojson, which
    is a finer source, and map_view.gd tints them -- drawn from both files they
    would be outlined twice and tinted over their own coastline.
    """
    path = SOURCES / WORLD_SOURCE
    with open(path, encoding="utf-8") as f:
        ne = json.load(f)

    features = []
    seen = set()
    for feature in ne["features"]:
        props = feature["properties"]
        adm0 = props.get("ADM0_A3")
        if GEO_ALIASES.get(adm0, adm0) in NATIONS or adm0 in WORLD_COVERED:
            continue

        # ADM0_A3 is "-99" for a handful of disputed entries in this file, and
        # the loader keys features by id, so a collision would silently drop one.
        fid = adm0 if adm0 and adm0 != "-99" else str(props.get("NAME", "")).upper()
        if not fid or fid in seen:
            continue
        seen.add(fid)

        geom = feature["geometry"]
        polys = geom["coordinates"] if geom["type"] == "MultiPolygon" else [geom["coordinates"]]
        kept = [[clean_ring(poly[0], WORLD_PRECISION)]
                for poly in polys if bbox_area(poly[0]) >= MIN_WORLD_RING_DEG2]
        if not kept:
            continue

        out_props = {"id": fid}
        out_props.update(label_point(props))
        features.append({
            "type": "Feature",
            "properties": out_props,
            "geometry": {"type": "MultiPolygon", "coordinates": kept},
        })

    features.sort(key=lambda f: f["properties"]["id"])
    return {"type": "FeatureCollection", "features": features}



# ---------------------------------------------------------------------------
# V2.2a. The geographic register: regions from Eurostat + GISCO, cities from
# GeoNames. See docs/geography-model.md.
# ---------------------------------------------------------------------------

REGIONS_DIR = ROOT / "data" / "regions"
REGION_GEO_OUT = ROOT / "data" / "geo" / "regions.geojson"

# THE LEVEL IS PER NATION, AND THAT IS A MEASUREMENT RATHER THAN A TASTE.
# docs/tiers/v2.md section 2 says "Content from Eurostat NUTS 2", and for the nation
# this game is about NUTS 2 is the PRE-2016 regions: Eurostat's own labels return
# `FRC1 Bourgogne`, `FRE1 Nord-Pas de Calais`, `FRE2 Picardie`, units abolished in
# 2016. A French player reading "Picardie" in a game set in 2026 reads a bug, and
# docs/fictionalization.md names *Occitanie* as its example of a real region -- which
# is NUTS 1 (`FRJ`). Germany is the same shape: NUTS 1 is the 16 Laender, NUTS 2 the
# Regierungsbezirke. And the inverse holds elsewhere, which is why one level cannot
# serve the roster: Italy's NUTS 1 is 5 statistical macro-areas and Switzerland's is
# ONE, so neither could use it.
#
# The level never reaches src/. data/regions/ holds regions and the loader does not
# learn that a level exists; this table plus each file's `_source` line is the whole
# of it, on `imported._year`'s provenance idiom.
#
# CHE could be NUTS 3 -- the 26 cantons are the politically real unit where the 7
# grandes regions are statistical. Not taken: 26 units for 8.7 M people is finer than
# every other nation on the roster, and a register whose grain varies by an order of
# magnitude is one V2.5 has to special-case. Recorded rather than left silent.
REGION_LEVEL = {
    "FRA": 1,  # 13 regions
    "DEU": 1,  # 16 Laender
    "GBR": 1,  # 9 English regions + Wales, Scotland, Northern Ireland
    "BEL": 1,  # Flanders, Wallonia, Brussels -- Belgium's actual political division
    "ITA": 2,  # 20 regioni, Trentino split into its two autonomous provinces
    "ESP": 2,  # 17 comunidades + Ceuta + Melilla
    "NLD": 2,  # 12 provinces
    "AUT": 2,  # 9 Bundeslaender
    "CHE": 2,  # 7 grandes regions
    "LUX": 2,  # one region at every level
    # V3.3. The nineteen arrive at NUTS 2 without exception: NUTS 1 for these
    # nations is either a single region (HRV at level 1, the Baltics) or a
    # grouping coarser than the unit the country is actually organised by, so
    # level 2 is the planning unit everywhere in the new roster. Five are
    # single-region nations on LUX's precedent: CYP, EST, LTU, LVA, MLT.
    "BGR": 2,  # 6 planning regions
    "HRV": 2,  # 2: Kontinentalna, Jadranska
    "CYP": 2,  # one region at every level
    "CZE": 2,  # 8 kraje + Praha (Praha is an enclave in Stredni Cechy -- the hole machinery's third case)
    "DNK": 2,  # 5 regions; Zealand and Funen are islands -- the graph tells us the links
    "EST": 2,  # one region at every level
    "FIN": 2,  # 4 mainland kept; Aland (FI20) drops into the residual -- no nameable city
    "GRC": 2,  # 13, several of them island groups (Crete, the Aegean and Ionian chains)
    "HUN": 2,  # 8 + Budapest
    "IRL": 2,  # 3, all on one island that borders Northern Ireland (UKN) by land
    "LTU": 2,  # 2: Sostines + Kauno (NUTS 2021 splits Lithuania)
    "LVA": 2,  # one region at every level
    "MLT": 2,  # one region at every level
    "POL": 2,  # 16 voivodeships with Mazowieckie split into region and capital
    "PRT": 2,  # 5 continental; the Azores (PT20) and Madeira (PT30) fall outside the bbox
    "ROU": 2,  # 8 development regions
    "SVK": 2,  # 4 oblasti
    "SVN": 2,  # 2: Vzhodna, Zahodna
    "SWE": 2,  # 8 riksomraden
    # V4.11. NUTS 2 is the planning unit wherever it exists, as at V3.3; Turkey is
    # the exception the other way -- 26 statistical NUTS 2 units for one
    # non-playable nation is finer than anything reads, and NUTS 1's twelve
    # macro-regions are what Eurostat publishes its GDP and unemployment for.
    "NOR": 2,  # 7 landsdeler
    "ISL": 2,  # 1, the whole country
    "SRB": 2,  # 4, Kosovo outside the RS codes
    "TUR": 1,  # 12 macro-regions
    "ALB": 2,  # 3
    "MKD": 2,  # 1, the whole country
    "MNE": 2,  # 1, the whole country
    # V4.11a2. No NUTS exists for these five: "2" is the level their SYNTHETIC
    # codes take (inject_admin1), four characters like a NUTS 2 code.
    "BIH": 2,  # 3 entities, dissolved from Natural Earth's 18 units
    "UKR": 2,  # 25 oblasts and Kyiv City (Natural Earth's assignment, recorded)
    "MDA": 2,  # 1, the whole country
    "XKX": 2,  # 1, the whole country
    "BLR": 2,  # 6 voblasts and Minsk City
}

REGION_NUTS_VINTAGE = 2021
REGION_YEAR = 2022

# ISO3 -> the two-letter code Eurostat and GISCO use. `UK` rather than `GB`, which is
# the one place the two disagree with GeoNames -- see CITY_COUNTRY below.
# V3.3: Greece is the second place. Eurostat's NUTS codes are `EL*`; GeoNames
# is ISO, `GR`.
NUTS_COUNTRY = {
    "FRA": "FR", "DEU": "DE", "ITA": "IT", "ESP": "ES", "BEL": "BE",
    "NLD": "NL", "LUX": "LU", "CHE": "CH", "GBR": "UK", "AUT": "AT",
    "BGR": "BG", "HRV": "HR", "CYP": "CY", "CZE": "CZ", "DNK": "DK",
    "EST": "EE", "FIN": "FI", "GRC": "EL", "HUN": "HU", "IRL": "IE",
    "LTU": "LT", "LVA": "LV", "MLT": "MT", "POL": "PL", "PRT": "PT",
    "ROU": "RO", "SVK": "SK", "SVN": "SI", "SWE": "SE",
    "NOR": "NO", "ISL": "IS", "SRB": "RS", "TUR": "TR", "ALB": "AL",
    "MKD": "MK", "MNE": "ME",
    # V4.11a2: not NUTS codes -- the ISO 3166 prefixes the synthetic regions
    # carry and the GeoNames country codes the city join reads.
    "BIH": "BA", "UKR": "UA", "MDA": "MD", "XKX": "XK", "BLR": "BY",
}

# GeoNames uses the ISO 3166 code, so Britain is `GB` and Greece is `GR` where
# NUTS says `UK` and `EL`.
CITY_COUNTRY = dict(NUTS_COUNTRY, GBR="GB", GRC="GR")

# Years fetched for demo_r_pjangrp3, newest first. Britain is the reason there is more
# than one: Eurostat dropped UK regions after withdrawal, so the 2022 response carries
# 41 UK NUTS 2 codes and 12 NUTS 1 codes with NO values, while 2019 carries all of them
# and they sum to the UK national figure exactly. That is V1.5c's nearest-year fallback
# on a second series, and it is scoped the same way -- per nation, with the year it
# used written into the file, because a provenance record that names a year the number
# does not come from is worse than none.
#
# WHAT IS *NOT* RESCUED THIS WAY IS THE HALF docs/tiers/v2.md GOT WRONG.
# `nama_10r_2gdp` -- regional GDP -- carries ZERO geo codes beginning `UK` at EVERY
# year, 2018 included, because the codes were removed from the dimension rather than
# left empty. So the fallback genuinely has nothing to fall back to there. Regional
# population is measured for all ten; only regional GDP is short, and regional GDP is
# what docs/tiers/v2.md section 5 makes load-bearing. It is not imported here.
REGION_YEARS = [2022, 2019]

# V2.5. The three economic series, all at REGION_ECON_YEAR and all carrying ZERO `UK`
# geo codes -- the same withdrawal that emptied demo_r_pjangrp3's UK rows after 2019
# emptied these at every year, so V1.5c's nearest-year fallback has nothing to fall
# back to. Britain's fallback is authored below and is the session's honest gap.
#
# nace_r2 -> this game's three sectors. F (construction) joins B-E as industry rather
# than standing alone, because economy_constants.SECTOR_TREND has three keys and a
# fourth would be a model change wearing an import's clothes.
REGION_ECON_YEAR = 2022
NACE_TO_SECTOR = {
    "A": "agriculture",
    "B-E": "industry",
    "F": "industry",
    "G-J": "services",
    "K-N": "services",
    "O-U": "services",
}

# THE POPULATION CUT, and the one measured constant this session ships.
#
# Named cities are a partition of their region the way a firm is of its sector, so the
# question the sweep answers is how much of a nation the named half covers. Two clauses
# were fixed before it ran:
#   (ii) the roster's MEAN named share of national population is at least 0.30, so the
#        register describes the country rather than a rounding error in it;
#   (iii) at most 600 named cities across the ten, written from the drawing side --
#        V2.2b draws by rank and the whole roster at the opening fit is about 1000 px
#        wide, so a bigger register ships content the map can never separate.
# Swept 15 000 to 200 000 and refined to 1 000, the two cross at [69 000, 73 000]:
# 69 000 is the first row at or under 600 cities (596) and 73 000 the last at or over
# 0.30 mean coverage (0.3006). BOTH EDGES ARE SMOOTH CROSSINGS rather than plateaux, so
# neither selects and the interior governs (V1.5d's rule): the midpoint, 71 000. It is
# the same answer at a grid of 2 000 and at one of 1 000, which is V1.5b's refinement
# diagnostic -- a value that moves when the grid does is the grid's answer, not the
# model's -- and it is interior to the swept range rather than sitting on its edge.
# The register is identical for any cut in 70 915..71 010, the gap between the two
# adjacent city populations that bracket it.
#
# MEASURED THREE TIMES, AND THE FIRST ANSWER WAS WRONG BY 29 %. The first sweep landed
# on a feasible [82 000, 101 000] and a midpoint of 91 500, and it was measuring
# GeoNames rather than Europe: 607 city DISTRICTS counted as cities, a London naming
# twenty of its own boroughs, and thirty-six Paris and Marseille arrondissements. All
# three corrections came from READING THE GENERATED FILE, not from a check -- which is
# why what each of them fixed is now an assertion in tests/test_geography.gd rather
# than a paragraph here.
#
# A THIRD CLAUSE WAS WRITTEN AND DELETED, and the reason is structural rather than a
# retune. "The WORST nation names at least 0.20 of its population" fails at every
# candidate on the grid and its two failing nations do not move with the threshold at
# all: Luxembourg has ONE city and it is 11.9 % of the country, and Swiss communes are
# administratively small (Zuerich is 341 k of 8.7 M), so both are held at the floor by
# the top-up rule below rather than by this constant. A band an observable cannot reach
# is a bound and not a selector -- V1.5a's finding, and V1.5c's -- so it is recorded
# here instead of being met by shipping 4 691 cities.
CITY_MIN_POP = 58000

# V3.3 re-sweep, on BALANCE_PLAN.md's pre-declared band. Two clauses, both fixed
# before the run: (ii) the 29-nation roster's mean named share >= 0.30, and (iii)
# at most 1800 named cities (the drawing side: the ten shipped 600 at ~60 per
# nation, and the cap scales by nation count -- the roster's px/degree at the
# opening fit barely moves because the fit is lat-bound, measured, not assumed).
# Swept 20 000..120 000 at 4 000 and refined to 1 000 at both crossings: the
# count clause first passes at 38 000 (1798 cities) and the coverage clause last
# holds at 78 000 (0.3021). Both edges are smooth crossings, so neither selects
# and the interior governs -- the midpoint, 58 000, at a register of about 1100.
# The ten-era value (71 000, band [69 000, 73 000]) is superseded: its clauses
# described a ten-nation roster.

# ...PLUS EACH REGION'S LARGEST, whatever it is. docs/tiers/v2.md section 2 says a
# region is "a main city plus the sum of the smaller cities under it", and a region
# with no city is not that object. It costs nothing today -- every one of the 112
# regions has a GeoNames place above 15 000 -- but it is what stops a future level
# change or a higher cut producing a region the register cannot name.
CITY_TOPUP_LARGEST = True

# How far outside its region a city may sit and still be assigned to it. The GISCO
# 10M coastline cuts coastal communes -- Birkenhead, Portsmouth, A Coruna, Santander,
# Cadiz, Antibes, Marsala all fall in the sea at this resolution -- so a strict
# point-in-polygon drops 85 real cities. Anything beyond this is an error rather than a
# silent drop, and at the shipped value nothing is: 4 606 land inside, 85 snap, 41 are
# genuinely overseas, 0 fail.
CITY_SNAP_DEG = 0.25

# GeoNames feature codes that are NOT a city, and leaving them in is the bug this
# session found by reading its own output rather than by a check.
#
# `PPLX` is "section of populated place" -- 607 rows across the ten, 76 of them above
# the cut -- and every one DOUBLE-COUNTS the city it is part of: Hamburg-Nord,
# Hamburg-Mitte, Altona and Wandsbek are Hamburg; Carabanchel, Latina and Fuencarral
# are Madrid; Eixample and Nou Barris are Barcelona; Favoriten and Donaustadt are
# Vienna; `Paris 13e Arrondissement` is Paris. Left in, a region's named city shares
# do not partition it -- Madrid's districts plus Madrid is roughly twice Madrid -- and
# the residual goes NEGATIVE, which is why tests/test_geography.gd asserts a
# non-negative residual rather than only a sum.
#
# `PPLQ` is an abandoned place, which is not a population at all.
CITY_EXCLUDED_FEATURE_CODES = {"PPLX", "PPLQ"}


def load_eurostat_region_population():
    """{year: {geo code: population}} over REGION_YEARS, newest first.

    JSON-stat keeps the values in a flat dict keyed by the geo dimension's own INDEX,
    so the index has to be inverted before anything can be read by code.
    """
    out = {}
    for year in REGION_YEARS:
        path = SOURCES / "eurostat" / f"demo_r_pjangrp3_{year}.json"
        if not path.exists():
            sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        index = data["dimension"]["geo"]["category"]["index"]
        inverse = {v: k for k, v in index.items()}
        out[year] = {inverse[int(k)]: v for k, v in data["value"].items()}
    return out


def load_jsonstat(filename, keep_dims):
    """{(value of each dim in keep_dims): number} for one cached Eurostat response.

    JSON-stat keeps the values in a flat dict keyed by the product of the dimension
    sizes, so the index has to be decoded rather than read. Written once here because
    V2.5 reads three responses with three different dimension lists, where V2.2a read
    one and could invert the geo index by hand.
    """
    path = SOURCES / "eurostat" / filename
    if not path.exists():
        sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    dims = data["id"]
    sizes = [len(data["dimension"][x]["category"]["index"]) for x in dims]
    inverse = []
    for x in dims:
        idx = data["dimension"][x]["category"]["index"]
        inverse.append({v: k for k, v in idx.items()})
    strides = [1] * len(sizes)
    for i in range(len(sizes) - 2, -1, -1):
        strides[i] = strides[i + 1] * sizes[i + 1]
    wanted = [dims.index(d) for d in keep_dims]
    out = {}
    for key, value in data["value"].items():
        rem = int(key)
        coord = []
        for s in strides:
            coord.append(rem // s)
            rem %= s
        out[tuple(inverse[i][coord[i]] for i in wanted)] = value
    return out


def load_region_gdp():
    """{NUTS code: GDP in million EUR}."""
    raw = load_jsonstat(f"nama_10r_2gdp_{REGION_ECON_YEAR}.json", ["geo"])
    return {code: value for (code,), value in raw.items()}


def load_region_unemployment():
    """{NUTS code: unemployment rate, per cent}."""
    raw = load_jsonstat(f"lfst_r_lfu3rt_{REGION_ECON_YEAR}.json", ["geo"])
    return {code: value for (code,), value in raw.items()}


def load_region_sector_mix():
    """{NUTS code: {sector: GVA in million EUR}} over this game's three sectors."""
    raw = load_jsonstat(f"nama_10r_3gva_{REGION_ECON_YEAR}.json", ["nace_r2", "geo"])
    out = {}
    for (nace, code), value in raw.items():
        sector = NACE_TO_SECTOR.get(nace)
        if sector is None:
            continue
        out.setdefault(code, {"agriculture": 0.0, "industry": 0.0, "services": 0.0})
        out[code][sector] += value
    return out


# V2.5, Britain. All three Eurostat regional series carry zero `UK` codes, and
# docs/geography-model.md section 4's "twelve numbers" is half right: ONS's
# regional-gdp-by-year publishes ITL1 UKC-UKL -- ten of twelve -- while Scotland
# (UKM) and Northern Ireland (UKN) come from the devolved administrations.
#
# V5.3 replaced the population proxy for GDP and unemployment with ONS's own figures,
# committed in tools/gbr_ons_itl1.json (OGL v3.0): all twelve ITL1 regions, GDP in
# pounds million for 2024 (Table 5, with Extra-Regio as the residual, as every other
# nation's) and the 16+ seasonally adjusted LFS rate for Jun-Aug 2026. GDP stands in
# for GVA because ONS publishes no GVA per head at ITL1. The sector mix is still the
# national mix, and natural change is still the zero proxy (Scotland publishes none).
# Only the ratios are read, so the unit (pounds against Eurostat's euros) never meets
# a euro figure. docs/region-economy-model.md carries the bound this closed.
GBR_ONS = ROOT / "tools" / "gbr_ons_itl1.json"


def overlay_gbr_ons(gdp, unemployment):
    """Put ONS's twelve British regions and the UK total into the two Eurostat-shaped
    tables, under the keys the rest of build_regions already reads (`UK`, `UKC`...)."""
    with open(GBR_ONS, encoding="utf-8") as f:
        ons = json.load(f)
    gdp["UK"] = float(ons["gdp"]["uk_total_mio_gbp"])
    for code, value in ons["gdp"]["regions_mio_gbp"].items():
        gdp[code] = float(value)
    unemployment["UK"] = float(ons["unemployment"]["uk_rate_pct"])
    for code, value in ons["unemployment"]["regions_rate_pct"].items():
        unemployment[code] = float(value)
    # A wrong column of the right workbook reads as a plausible spread once
    # `unemployment_rel` is normalised (QA #296: the employment rate, ~60, sat
    # where the unemployment rate, ~4.7, belongs, and came out as 0.91 to 1.09),
    # so the raw figures are bounded here, before any ratio hides the mistake: a
    # region's rate within a factor of four of the UK's, and a GDP share that is
    # a share.
    for code, value in ons["unemployment"]["regions_rate_pct"].items():
        if not 0.25 <= float(value) / unemployment["UK"] <= 4.0:
            sys.exit(f"GBR {code}: unemployment {value} % against the UK's "
                     f"{unemployment['UK']} % -- the wrong column of HI00?")
    for code, value in ons["gdp"]["regions_mio_gbp"].items():
        if not 0.005 <= float(value) / gdp["UK"] <= 0.5:
            sys.exit(f"GBR {code}: GDP {value} against the UK's {gdp['UK']} "
                     f"is not a regional share")


# V4.11. Where a nation's regional series is ABSENT at the dataset boundary, the
# documented proxy is allowed -- and only there; everywhere else a missing figure
# is a broken download and stops the import. This table generalises what was a
# Britain-only guard (`nid != "GBR"` at two sites) once the neighbourhood brought
# more boundaries. Per SERIES, not per nation: Norway's regional GDP is absent
# while its regional unemployment is measured, and the measured half is kept.
# `why` is the provenance phrase each file's `_source` carries -- Britain's is the
# exact wording its file already carries, so its re-import is byte-identical.
# Every entry is a measured gap with its number in docs/data-sources.md.
PROXY_SERIES = {
    "GBR": {
        "series": {"natural_change"},
        "why": "no UK regional GDP, unemployment or GVA exists in Eurostat; ONS's are used instead",
        "natural_why": ("demo_r_gind3 carries NATGROWRT for eleven of the twelve UK codes "
                        "(2012-2018) but Scotland (UKM) publishes none at any year"),
    },
    "NOR": {
        "series": {"gdp"},
        "why": "nama_10r_2gdp carries no NO code with a value at 2022",
    },
    "ISL": {
        "series": {"gdp"},
        "why": "nama_10r_2gdp carries no IS code with a value at 2022 -- Iceland is one region, so the proxy share is 1.0 and costs nothing",
    },
    "ALB": {
        "series": {"unemployment"},
        "why": "lfst_r_lfu3rt carries no AL code with a value at 2022",
    },
    "MNE": {
        "series": {"unemployment"},
        "why": "lfst_r_lfu3rt carries no ME code with a value at 2022",
    },
    "BIH": {
        "series": {"gdp", "unemployment", "natural_change"},
        "why": "no NUTS region exists for it -- Natural Earth admin-1 geometry, official or GeoNames regional population shares of the World Bank total",
        "natural_why": "no regional rate exists, so every region carries the national World Bank crude birth minus death rate",
        "natural_national": True,
    },
    "UKR": {
        "series": {"gdp", "unemployment", "natural_change"},
        "why": "no NUTS region exists for it -- Natural Earth admin-1 geometry, official or GeoNames regional population shares of the World Bank total",
        "natural_why": "no regional rate exists, so every region carries the national World Bank crude birth minus death rate",
        "natural_national": True,
    },
    "MDA": {
        "series": {"gdp", "unemployment", "natural_change"},
        "why": "no NUTS region exists for it -- Natural Earth admin-1 geometry, official or GeoNames regional population shares of the World Bank total",
        "natural_why": "no regional rate exists, so every region carries the national World Bank crude birth minus death rate",
        "natural_national": True,
    },
    "XKX": {
        "series": {"gdp", "unemployment", "natural_change"},
        "why": "no NUTS region exists for it -- Natural Earth admin-1 geometry, official or GeoNames regional population shares of the World Bank total",
        "natural_why": "no regional rate exists, so every region carries the national World Bank crude birth minus death rate",
        "natural_national": True,
    },
    "BLR": {
        "series": {"gdp", "unemployment", "natural_change"},
        "why": "no NUTS region exists for it -- Natural Earth admin-1 geometry, official or GeoNames regional population shares of the World Bank total",
        "natural_why": "no regional rate exists, so every region carries the national World Bank crude birth minus death rate",
        "natural_national": True,
    },
}


def proxied(nid, series):
    """True when `series` is a documented dataset-boundary proxy for this nation."""
    return series in PROXY_SERIES.get(nid, {}).get("series", ())


# The register is the 2021 geometry, and for two Dutch provinces the economic series
# only answer under their 2024 codes: Utrecht and Zuid-Holland were renumbered NL31 ->
# NL35 and NL33 -> NL36, and nama_10r_2gdp and nama_10r_3gva carry ONLY the new codes
# while lfst_r_lfu3rt carries the old ones with no values. That this is the SAME
# province and not a boundary change is proven by the population series, which answers
# under both: NL31 and NL35 both carry 1 369 873 and NL33 and NL36 both carry
# 3 753 944 -- equal to the person, the same evidence V2.2a used to collapse the
# population file's two vintages. Reading a region's figure from its other vintage's
# code is a join, not an invention; no figure here is authored.
# V2.5, the Netherlands: the register is 2021 geometry, and Utrecht and
# Zuid-Holland were renumbered NL31 -> NL35 and NL33 -> NL36 for the economic
# series while the population series proves the identity (equal to the person).
# Reading a region's figure from its other vintage's code is a join, not an
# invention; no figure here is authored.
#
# V3.3, Portugal: the NUTS 2024 revision is NOT a renumbering there. It SPLIT
# AMLisboa into Grande Lisboa (PT1A) and Peninsula de Setubal (PT1B) and carved
# Oeste e Vale do Tejo (PT1D) out of Centro and Lisboa, so the 2021 geometry's
# PT17 answers under the SUM of PT1A and PT1B, and PT16/PT18 renumber 1:1 to
# PT19/PT1C. GDP and GVA are additive stocks in the datasets' own units, so the
# sum is the figure the old region would have carried; unemployment takes no
# part in either map, because the 2022 unemployment file answers under the 2021
# codes natively (its own labels mark them "NUTS 2021") and a rate cannot be
# summed anyway.
VINTAGE_SIBLING = {"NL31": "NL35", "NL33": "NL36",
                   "PT16": "PT19", "PT18": "PT1C"}
VINTAGE_PARTITION = {"PT17": ["PT1A", "PT1B"]}


# V2.7. THE EIGHT SEA LINKS, and the count is a measurement rather than a taste.
# Shared-vertex adjacency over the committed geometry leaves NINE components: the
# continental mass of 94, Great Britain's 11, and seven singletons. Connectivity
# therefore demands exactly eight links, which is what docs/tiers/v2.md section 7's
# word "port" means once it is counted. Each is a real ferry or fixed link in
# service, named here so a reader can check it against the world rather than against
# this file: nothing is invented and nothing is a shortcut the map does not have.
#
# THE ROUTED-GEOMETRY ALTERNATIVE WAS REFUSED, and the refusal is licence-shaped as
# well as measurement-shaped. docs/data-sources.md rejects OpenStreetMap on ODbL's
# share-alike, which attaches to derived databases -- and data/ would be one -- and
# no permissively-licensed European road or rail linework is in this project's
# chosen sources. So routed geometry is not a more expensive option, it is one this
# repo may not take, and the measurement says it would buy nothing anyway: Berlin
# reaches Hamburg over adjacency in three hops and Milan in five, transiting a third
# country, which is the exact case the tier note said adjacency could not express.
# Each link's kind: "sea" is a ferry, "fixed" a bridge or tunnel that carries trains and cars at
# land pace (V5.4c 1.1: the data says which, so no code names a crossing).
SEA_LINKS = [
    ("FR1", "UKI", "fixed", "Channel Tunnel / Dover-Calais"),
    ("UKN", "UKM", "sea", "Cairnryan-Larne"),
    ("FRL", "FRM", "sea", "Marseille-Ajaccio"),
    ("ITF3", "ITG1", "sea", "Villa San Giovanni-Messina"),
    ("ITI4", "ITG2", "sea", "Civitavecchia-Olbia"),
    ("ES51", "ES53", "sea", "Barcelona-Palma"),
    ("ES61", "ES63", "sea", "Algeciras-Ceuta"),
    ("ES61", "ES64", "sea", "Almeria-Melilla"),
    # V3.3. The roster to EU-27 nearly doubles the component count the shared-vertex
    # adjacency leaves (18 measured before authoring, against 9 for the ten), and each
    # link here is the same discipline as the eight above: a real crossing in service,
    # named so a reader can check it against the world. Ireland needs none -- it reaches
    # the mainland through the land border with Northern Ireland (UKN) -- and Denmark's
    # islands connect to EACH OTHER already, so one link carries both. The Greek island
    # groups are three Aegean singles plus the Ionian chain, all served from Piraeus or
    # Igoumenitsa; the 2021 vintage renumbered Greece (EL62 is the Ionian Islands, not
    # Western Greece), which is why these codes look shifted against older tables.
    # Aland's Turku-Mariehamn ferry was removed the same day the register learned
    # FI20 carries no nameable city (cities15000's cut is above Mariehamn): a link
    # naming a code the register does not carry is refused.
    ("DK01", "SE22", "fixed", "Oresund Bridge (Kobenhavn-Malmo)"),
    ("DK02", "DK03", "fixed", "Storebaeltsforbindelsen (Korsor-Nyborg)"),
    ("EL30", "EL43", "sea", "Piraeus-Heraklion ferry"),
    ("EL30", "EL42", "sea", "Piraeus-Rhodos ferry"),
    ("EL30", "EL41", "sea", "Piraeus-Mytilini ferry"),
    ("EL54", "EL62", "sea", "Igoumenitsa-Kerkyra ferry"),
    ("ITG1", "MT00", "sea", "Pozzallo-Valletta ferry"),
    ("EL30", "CY00", "sea", "Piraeus-Limassol ferry"),
    # V4.11. Iceland is the neighbourhood's one island nation, and its weekly car
    # ferry from Seydisfjordur to Hirtshals (via Torshavn) is the crossing in service.
    ("DK05", "IS00", "sea", "Hirtshals-Seydisfjordur ferry"),
]


# V2.6c. Natural change -- the crude rate of births minus deaths per head, per region,
# which is what makes a head count load-bearing without re-splitting one measured
# national growth into two (V1.5b's refused shape). demo_r_gind3 publishes NATGROWRT
# directly; importing pjangrp3's 22 age brackets and authoring an age-mix-to-rate
# mapping would have been a weighted sum nothing could measure, which is why the row
# that named the brackets named the wrong instrument.
#
# THE WINDOW IS THE WIDEST CONTIGUOUS RUN IN WHICH EVERY CODE OF THE NATION CARRIES A
# VALUE, region_drift.py's roster-stability rule applied to a rate rather than to a
# level, and the rates are AVERAGED over it: a crude rate is noisy year to year and the
# 2020-2021 COVID deaths would otherwise date-stamp the field. 2012 is the first year
# this exact request returns values everywhere it ever will; 2025 is incomplete
# (published so far for only some codes), so every nation's window ends at 2024.
#
# Two findings the window sweep recorded and the code below encodes. Britain: eleven of
# its twelve NUTS 1 codes carry rates 2012-2018 (London +0.79 %/yr down to the North
# East's -0.07), but Scotland -- UKM -- publishes none at ANY year, and a differential
# mixing measured and invented rates invents flows toward and away from Scotland no
# measurement supports, so Britain carries 0.0 across ALL its regions. That is the
# same call V2.5 made for British regional GDP, extended: Britain differs by employers
# (V2.6a) and not by biology. The Netherlands: NL31/NL33 vanish from THIS series at
# 2023, one year before pjangrp3's re-coding to NL35/NL36, so the Dutch window stops
# at 2022 -- each series gets its own vintage ruling rather than inheriting another's.
NATGROWRT_YEARS = list(range(2012, 2026))


def load_natural_change(code_lists):
    """{nid: {"window": (y0, y1) or None, "rates": {code: pct per year, signed}}}.

    The rate is the window-average of demo_r_gind3's NATGROWRT, converted from the
    dataset's per-mille to per cent -- the register's `pop_growth_pct` convention.
    """
    by_year = {}
    for year in NATGROWRT_YEARS:
        path = SOURCES / "eurostat" / f"demo_r_gind3_NATGROWRT_{year}.json"
        if not path.exists():
            sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        values = data.get("value") or {}
        if not values:
            continue
        inverse = {v: k for k, v in data["dimension"]["geo"]["category"]["index"].items()}
        by_year[year] = {inverse[int(k)]: v for k, v in values.items()}

    years = sorted(by_year)
    out = {}
    for nid, codes in code_lists.items():
        good = [y for y in years if all(c in by_year[y] for c in codes)]
        window, run = None, []
        for y in good:
            run = run + [y] if run and y == run[-1] + 1 else [y]
            if window is None or len(run) > window[1] - window[0] + 1:
                window = (run[0], run[-1])
        if window is None:
            # A dataset boundary, encoded rather than special-cased by nation: the
            # rule is that NO window means NO field, and only a nation PROXY_SERIES
            # names can take it -- a hole in any other nation is a broken download, so
            # it exits loudly instead of quietly shipping zeros.
            if proxied(nid, "natural_change"):
                # V4.11a2: a nation with a measured NATIONAL rate (the five with
                # no NUTS) carries it in every region; Britain, whose national
                # rate exists but whose regional one is a mix of measured and
                # absent, keeps the zeros V2.6c chose.
                rate = (natural_national_rate(nid)
                        if PROXY_SERIES[nid].get("natural_national") else 0.0)
                out[nid] = {"window": None,
                            "rates": {c: rate for c in codes}}
                continue
            missing = [c for c in codes
                       if not any(c in by_year[y] for y in years)]
            sys.exit(f"{nid}: no year carries every register code"
                     f"{f' (never published: {missing})' if missing else ''}")
        y0, y1 = window
        span = list(range(y0, y1 + 1))
        out[nid] = {
            "window": window,
            "rates": {c: round(sum(by_year[y][c] for y in span) / len(span) / 10.0, 3)
                      for c in codes},
        }
    return out


def econ_figure(table, code, fallback=None):
    """table[code], or its other vintage's value, or fallback.

    Two vintage shapes, each proven rather than assumed (see VINTAGE_SIBLING /
    VINTAGE_PARTITION): a 1:1 renumbering reads the sibling code's figure, and
    a split reads the SUM of the parts -- which is exact only because both
    series reaching this path are additive stocks; a rate must answer under its
    own vintage or not at all.
    """
    if code in table:
        return table[code]
    parts = VINTAGE_PARTITION.get(code)
    if parts is not None and all(p in table for p in parts):
        values = [table[p] for p in parts]
        if isinstance(values[0], dict):
            out = dict(values[0])
            for v in values[1:]:
                for k, x in v.items():
                    out[k] = out.get(k, 0.0) + x
            return out
        return sum(values)
    sibling = VINTAGE_SIBLING.get(code)
    if sibling is not None and sibling in table:
        return table[sibling]
    return fallback


def _nation_of(code, registers):
    """The nation id whose region register holds this NUTS code."""
    for nid, payload in registers.items():
        if any(r["id"] == code for r in payload["regions"]):
            return nid
    sys.exit(f"region graph: '{code}' is carried by no data/regions/ file")


def normalised_mix(gva):
    """{sector: share} summing to EXACTLY 1.0.

    Two floored, the third the remainder -- the register's own rule that a residual
    which is `1.0 - sum` cannot drift from what it is the remainder of. Not
    floor_share() on all three: rounding three shares down leaves the sum under 1.0,
    and a sector mix is a partition of one region rather than a partition with an
    unnamed rest.
    """
    total = sum(gva.values())
    if total <= 0.0:
        return None
    agriculture = floor_share(gva["agriculture"] / total)
    industry = floor_share(gva["industry"] / total)
    return {
        "agriculture": agriculture,
        "industry": industry,
        "services": round(1.0 - agriculture - industry, 6),
    }


def proxy_mix(nid):
    """The nation's own authored sector shares, read back out of data/nations/.

    They live under `imported.sectors` -- the World Bank GVA shares -- not at the
    top level, which is where the V2.5 plan's sketch looked and came up empty.
    """
    with open(NATIONS_DIR / f"{nid}.json", encoding="utf-8") as f:
        return dict(json.load(f)["imported"]["sectors"])


# V5.4b follow-up, licence ruling L8 (docs/network-data-gate.md): the region geometry is no
# longer GISCO's. EuroGlobalMap 2026's NUTS3 layer (EuroGeographics' open licence, the one
# the network files already carry) is dissolved to the level each nation uses, under the
# NUTS 2021 codes the register is in (geo_shapes.nuts_2021). Montenegro, Serbia and Turkey
# are not in EuroGlobalMap: they come from Natural Earth admin-1, grouped to their NUTS
# regions below. Names are Eurostat's labels, never GISCO's.
EGM_SOURCE = "egm/EuroGlobalMap_2026.gpkg"
# Eurostat's label is the NUTS list's; the game's name is the English short form, in the
# few places the two differ (checked against every register code at the L8 swap, so no
# shown name moved).
REGION_NAME_FIX = {
    "FR1": "Ile-de-France",
    "UKC": "North East (England)", "UKD": "North West (England)",
    "UKE": "Yorkshire and the Humber", "UKF": "East Midlands (England)",
    "UKG": "West Midlands (England)", "UKJ": "South East (England)",
    "UKK": "South West (England)", "UKN": "Northern Ireland",
    "RS11": "City of Belgrade", "RS12": "Autonomous Province of Vojvodina",
    "RS21": "Region Šumadije i Zapadne Srbije",
    "RS22": "Region Južne i Istočne Srbije",
}


def geometry_source(nid):
    """What the drawing of a nation's regions is from, for the register's _source: the
    licence audit reads it, so each nation says its own."""
    ne = {cc for _, cc, _ in NE_NUTS.values()}
    if nid in ADMIN1_NATIONS or nid in SINGLE_REGION:
        return "Natural Earth admin-1 10m (public domain)"
    if NUTS_COUNTRY[nid] in ne:
        return ("Natural Earth admin-1 10m (public domain) grouped to NUTS %d regions"
                % REGION_NUTS_VINTAGE)
    return "EuroGlobalMap 2026 NUTS3 as NUTS %d" % REGION_NUTS_VINTAGE


def load_region_names():
    """{NUTS code: name} from the Eurostat population tables' own geo labels, 2022 over
    2019. Eurostat tags a label "(NUTS 2021)" where the same name exists in two vintages."""
    names = {}
    for year in reversed(REGION_YEARS):
        path = SOURCES / "eurostat" / f"demo_r_pjangrp3_{year}.json"
        with open(path, encoding="utf-8") as f:
            labels = json.load(f)["dimension"]["geo"]["category"]["label"]
        for code, label in labels.items():
            names[code] = label.removesuffix(" (NUTS 2021)")
    names.update(REGION_NAME_FIX)
    return names


# Natural Earth admin-1 units of the three nations EuroGlobalMap lacks, by their
# iso_3166_2 number, grouped to the NUTS region each belongs to (checked: every unit is
# used once, and each group's area is within 8 % of GISCO's 2021 region -- Istanbul's
# coast is the 8 %). Turkey's are the 81 provinces by plate number into the twelve NUTS 1
# regions; Serbia's 25 districts into the four NUTS 2 regions Kosovo is outside of;
# Montenegro is one region at every level.
NE_NUTS = {
    "TR1": (1, "TR", [34]),
    "TR2": (1, "TR", [59, 22, 39, 10, 17]),
    "TR3": (1, "TR", [35, 9, 20, 48, 45, 3, 43, 64]),
    "TR4": (1, "TR", [16, 26, 11, 41, 54, 81, 14, 77]),
    "TR5": (1, "TR", [6, 42, 70]),
    "TR6": (1, "TR", [7, 32, 15, 1, 33, 31, 46, 80]),
    "TR7": (1, "TR", [71, 68, 51, 50, 40, 38, 58, 66]),
    "TR8": (1, "TR", [67, 78, 74, 37, 18, 57, 55, 60, 19, 5]),
    "TR9": (1, "TR", [61, 52, 28, 53, 8, 29]),
    "TRA": (1, "TR", [25, 24, 69, 4, 36, 76, 75]),
    "TRB": (1, "TR", [44, 23, 12, 62, 65, 49, 13, 30]),
    "TRC": (1, "TR", [27, 2, 79, 63, 21, 47, 72, 73, 56]),
    "RS11": (2, "RS", [0]),
    "RS12": (2, "RS", [1, 2, 3, 4, 5, 6, 7]),
    "RS21": (2, "RS", [8, 9, 12, 13, 16, 17, 18, 19]),
    "RS22": (2, "RS", [10, 11, 14, 15, 20, 21, 22, 23, 24]),
    "ME00": (2, "ME", list(range(1, 22))),
}
NE_NUTS_UNITS = {"TR": 81, "RS": 25, "ME": 21}


def inject_ne_nuts(nuts, names):
    """Adds the NE_NUTS regions to `nuts` as GISCO-shaped features, and records them in
    _ADMIN1_FEATURES so the cross-source adjacency pass sees them: their borders with
    EuroGlobalMap's regions are two sources' drawings of one line."""
    with open(SOURCES / ADMIN1_SOURCE, encoding="utf-8") as f:
        units = {u["properties"]["iso_3166_2"]: u for u in json.load(f)["features"]}
    used = Counter()
    for code, (level, cc, numbers) in NE_NUTS.items():
        polygons = []
        for number in numbers:
            iso = "%s-%02d" % (cc, number)
            if iso not in units:
                sys.exit(f"{code}: Natural Earth admin-1 carries no {iso}")
            used[iso] += 1
            polygons.extend(_polygons_of(units[iso]))
        feature = {"type": "Feature",
                   "properties": {"NUTS_ID": code, "NAME_LATN": names[code]},
                   "geometry": {"type": "MultiPolygon", "coordinates": dissolve(polygons)}}
        nuts[level][code] = feature
        _ADMIN1_FEATURES[code] = feature
    for cc, count in NE_NUTS_UNITS.items():
        mine = sorted(i for i in used if i.startswith(cc + "-"))
        if len(mine) != count or any(used[i] != 1 for i in mine):
            sys.exit(f"{cc}: NE_NUTS groups {len(mine)} of {count} admin-1 units, each once")


def load_nuts():
    """{level: {NUTS 2021 code: feature}} for the levels REGION_LEVEL uses, a fresh dict
    each call: inject_admin1 adds to it, and the next reader must not see that."""
    return {level: dict(regions) for level, regions in _load_nuts().items()}


@cache
def _load_nuts():
    # Cached: the dissolve takes about a minute and build_region_graph reads the same geometry.
    path = SOURCES / EGM_SOURCE
    if not path.exists():
        sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
    level_of = {NUTS_COUNTRY[nid]: level for nid, level in REGION_LEVEL.items()
                if nid not in ADMIN1_NATIONS and nid not in SINGLE_REGION}
    nuts = region_features(read_nuts3(path, set(level_of)), level_of, load_region_names())
    nuts.setdefault(1, {})
    nuts.setdefault(2, {})
    inject_ne_nuts(nuts, load_region_names())
    return nuts


def _polygons_of(feature):
    geom = feature["geometry"]
    if geom["type"] == "MultiPolygon":
        return geom["coordinates"]
    return [geom["coordinates"]]


def _point_in_polygon(lon, lat, polygon):
    """Outer ring minus its holes. Enclaves matter here in a way they do not for the
    national outlines: Berlin is a hole in Brandenburg and Vienna one in
    Niederoesterreich, so ignoring holes would file every Brandenburg city under
    Berlin and both partitions would still sum to 1.0."""
    if not _point_in_ring(lon, lat, polygon[0]):
        return False
    return not any(_point_in_ring(lon, lat, hole) for hole in polygon[1:])


def _distance_to_polygons(lon, lat, polygons):
    return min(
        ((px - lon) ** 2 + (py - lat) ** 2) ** 0.5
        for polygon in polygons
        for ring in polygon
        for px, py in ring
    )


def build_region_index(populations, nuts):
    """Per nation: the regions that survive, the ones dropped, and the year used.

    THE GEOMETRY IS THE AUTHORITY ON THE ROSTER, and that single rule resolves three
    separate problems rather than one. A region with no polygon cannot be drawn, and
    this tier exists to locate things, so:

    * `<CC>ZZ` -- Extra-Regio NUTS 2, the output that belongs to no region: offshore,
      embassies, ships -- carries a figure and has no geometry, so it falls into the
      residual with no filter of its own.
    * The Eurostat response holds TWO NUTS VINTAGES AT ONCE. `NL35` and `NL36` are the
      2024 codes for Utrecht and Zuid-Holland and `NL31`/`NL33` the 2021 ones; the
      values are equal to the person, so summing all fourteen Dutch codes overstates
      the Netherlands by 5.1 M. Filtering to the codes the 2021 geometry knows leaves
      exactly twelve and the sum is the national figure to the digit.
    * `FRY` and `ES70` are the overseas regions, and the bounding-box filter that has
      dropped them from the map since S8 drops them here for free.
    """
    out = {}
    for nid in NATIONS:
        cc = NUTS_COUNTRY[nid]
        level = REGION_LEVEL[nid]

        year = None
        for candidate in REGION_YEARS:
            if any(code.startswith(cc) and len(code) == level + 2
                   for code in populations[candidate]):
                year = candidate
                break
        if year is None:
            sys.exit(f"{nid}: no regional population in any of {REGION_YEARS}")
        values = populations[year]

        national = values.get(cc)
        if not national:
            sys.exit(f"{nid}: no national population at {year}")

        kept, dropped = [], []
        for code in sorted(c for c in nuts[level] if c.startswith(cc)):
            if code not in values:
                continue
            feature = nuts[level][code]
            polygons = _polygons_of(feature)
            onshore = [p for p in polygons if not bbox_outside(p[0])]
            props = feature["properties"]
            record = {
                "id": code,
                "name": props.get("NAME_LATN") or props.get("NUTS_NAME"),
                "population": values[code],
                "polygons": onshore,
                "all_polygons": polygons,
            }
            (kept if onshore else dropped).append(record)

        if not kept:
            sys.exit(f"{nid}: every region was dropped by the bounding-box filter")

        out[nid] = {"year": year, "level": level, "national": national,
                    "kept": kept, "dropped": dropped}
    return out


REGION_GRAPH_OUT = ROOT / "data" / "geo" / "region_graph.json"

# The year tran_r_net covers every register code. 2019 onward drops the UK (the
# withdrawal gap this import has now hit in a fourth place, after regional GDP,
# regional unemployment and the natural-change rates) and 2022 additionally drops
# two Dutch codes. 2018 carries all ten nations at MWAY.
TRANSPORT_YEAR = 2018

# Motorway, in km per thousand square kilometres -- a DENSITY rather than a length,
# so a large sparse region and a small dense one are comparable and the endowment is
# not a second reading of area. RAIL IS NOT IMPORTED AND THE REASON IS COVERAGE, not
# a judgement about railways: at 2018 the RL branch carries 0 of 9 Austrian codes, 0
# of 3 Belgian, 0 of 7 Swiss and 1 of 12 British, and a graph mixing measured and
# absent rail invents connections no measurement supports -- V2.6c's rule for
# Britain's natural-change rates, applied to a network. docs/network-model.md
# carries the coverage table.
TRANSPORT_BRANCH = "MWAY"
TRANSPORT_UNIT = "KM_TKM2"


def load_transport_endowment(codes):
    """{NUTS code: motorway km per thousand km2}, for the register's own codes."""
    path = SOURCES / "eurostat" / f"tran_r_net_{TRANSPORT_YEAR}.json"
    if not path.exists():
        sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
    raw = load_jsonstat(path.name, ["tra_infr", "unit", "geo"])
    out = {}
    for (branch, unit, code), value in raw.items():
        if branch != TRANSPORT_BRANCH or unit != TRANSPORT_UNIT:
            continue
        if code in codes:
            out[code] = value
    return out


def _principal_lonlat(region, feature):
    """The region's largest city's coordinate, or its geometry's own centre.

    cities[] is written descending by population, so cities[0] is the principal
    place by construction rather than by a sort here -- one ordering, one
    writer. V3.3 adds the fallback for the region no GeoNames place lives on:
    Aland's only town is below cities15000's own cut, so its register entry is
    honestly empty and the principal coordinate falls back to the outer ring's
    centroid -- a derived point of committed geometry, not an invented city.
    """
    if region["cities"]:
        return region["cities"][0]["lonlat"]
    geometry = feature["geometry"]
    polygons = ([geometry["coordinates"]]
                if geometry["type"] == "Polygon" else geometry["coordinates"])
    ring = polygons[0][0]
    return [round(sum(p[0] for p in ring) / len(ring), 4),
            round(sum(p[1] for p in ring) / len(ring), 4)]


def _haversine_km(a, b):
    lon1, lat1, lon2, lat2 = map(math.radians, [a[0], a[1], b[0], b[1]])
    h = (math.sin((lat2 - lat1) / 2) ** 2
         + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2)
    return 2 * 6371.0 * math.asin(math.sqrt(h))


def build_region_graph(registers, nuts):
    """Write data/geo/region_graph.json.

    ADJACENCY IS DERIVED, THE SEA LINKS ARE AUTHORED, AND THE ENDOWMENT IS MEASURED
    -- three provenances in one file, so `kind` and `_source` say which is which.
    Shared-vertex over EVERY ring of every polygon, holes included: an enclave's
    adjacency lives in its host's hole ring, and a reader taking only the outer ring
    silently isolates Vienna, Brussels and Berlin.
    """
    by_region = {}
    for nid, payload in registers.items():
        for region in payload["regions"]:
            by_region[region["id"]] = region
    codes = set(by_region)

    vertices = {}
    for code in sorted(codes):
        feature = (nuts[REGION_LEVEL[_nation_of(code, registers)]].get(code)
                   or _ADMIN1_FEATURES[code])
        geometry = feature["geometry"]
        polygons = ([geometry["coordinates"]]
                    if geometry["type"] == "Polygon" else geometry["coordinates"])
        for polygon in polygons:
            for ring in polygon:
                for lon, lat in ring:
                    vertices.setdefault((round(lon, 4), round(lat, 4)), set()).add(code)

    pairs = set()
    for owners in vertices.values():
        if len(owners) < 2:
            continue
        for a, b in itertools.combinations(sorted(owners), 2):
            pairs.add((a, b))

    pairs |= ADJACENCY_LAND

    # The features are already resolved per code for the vertex pass; kept so
    # the principal-point fallback reads the same geometry the adjacency did.
    features_by_code = {
        code: (nuts[REGION_LEVEL[_nation_of(code, registers)]].get(code)
               or _ADMIN1_FEATURES[code]) for code in sorted(codes)
    }

    # V4.11a2. Natural Earth and GISCO draw the same border with different
    # vertices, so shared-vertex adjacency cannot see a Ukrainian oblast touch a
    # Polish voivodeship. For any pair with a Natural Earth region on one side, a
    # border is ADJACENCY_HITS boundary vertices of one within ADJACENCY_TOL_DEG of
    # the other's -- several, not one, so a quadripoint or a narrow strait does not
    # become a land edge. The resulting cross-source edges are printed for review.
    synthetic = sorted(c for c in codes if c in _ADMIN1_FEATURES)
    if synthetic:
        cell = ADJACENCY_TOL_DEG
        grid = {}
        for code in sorted(codes):
            for polygon in _polygons_of(features_by_code[code]):
                for ring in polygon:
                    for lon, lat in ring:
                        grid.setdefault((int(lon // cell), int(lat // cell)), set()).add(code)
        cross = set()
        for code in synthetic:
            hits = {}
            for polygon in _polygons_of(features_by_code[code]):
                for ring in polygon:
                    for lon, lat in ring:
                        gx, gy = int(lon // cell), int(lat // cell)
                        near = set()
                        for dx in (-1, 0, 1):
                            for dy in (-1, 0, 1):
                                near |= grid.get((gx + dx, gy + dy), set())
                        for other in near:
                            if other != code:
                                hits[other] = hits.get(other, 0) + 1
            for other, n in hits.items():
                if n >= ADJACENCY_HITS:
                    pair = tuple(sorted((code, other)))
                    if pair not in pairs:
                        cross.add(pair)
        cross -= ADJACENCY_NOT_LAND
        pairs |= cross
        print("region graph: %d cross-source land edges: %s" % (len(cross), sorted(cross)))

    edges = []
    for a, b in sorted(pairs):
        km = _haversine_km(_principal_lonlat(by_region[a], features_by_code[a]),
                           _principal_lonlat(by_region[b], features_by_code[b]))
        edges.append([a, b, round(km, 1), "land"])

    for a, b, link_kind, _label in SEA_LINKS:
        if a not in codes or b not in codes:
            sys.exit(f"sea link {a}-{b} names a code the register does not carry")
        lo, hi = sorted((a, b))
        km = _haversine_km(_principal_lonlat(by_region[lo], features_by_code[lo]),
                           _principal_lonlat(by_region[hi], features_by_code[hi]))
        edges.append([lo, hi, round(km, 1), link_kind])
    edges.sort(key=lambda e: (e[0], e[1]))

    raw = load_transport_endowment(codes)
    # V4.11: the mean is the ANCHOR_POOL's, for build_cycle_blocks()'s reason --
    # a roster-wide mean moved every existing region's endowment the moment
    # Norway's sparse motorways entered it.
    pool_codes = {r["id"] for nid in ANCHOR_POOL for r in registers[nid]["regions"]}
    pool_raw = [v for code, v in raw.items() if code in pool_codes]
    if pool_raw:
        mean = sum(pool_raw) / len(pool_raw)
        # The roster mean, not a per-nation one: the graph is international (58 of
        # its 243 land edges cross a border), so an endowment normalised per nation
        # would make a Belgian motorway mean the same thing as a Spanish one and the
        # cross-border edges incomparable.
        endowment = {code: round(raw.get(code, mean) / mean, 4) for code in sorted(codes)}
    else:
        sys.exit("tran_r_net returned no rows for the register's codes")

    payload = {
        "_source": (f"EuroGlobalMap 2026 NUTS3 and Natural Earth admin-1 as NUTS {REGION_NUTS_VINTAGE}, shared-vertex adjacency "
                    f"(every ring, holes included); great-circle km between principal "
                    f"cities; Eurostat tran_r_net {TRANSPORT_BRANCH} {TRANSPORT_UNIT} "
                    f"{TRANSPORT_YEAR}; {sum(1 for l in SEA_LINKS if l[2] == 'sea')} ferries and {sum(1 for l in SEA_LINKS if l[2] == 'fixed')} fixed links authored"),
        "_note": ("Generated by tools/import_data.py -- a re-import overwrites this file "
                  "whole. An edge is [a, b, km, kind] with a < b, so the graph is "
                  "undirected and stated once. `kind` is 'land' where two polygons share "
                  "a vertex and 'sea' where a ferry was authored, 'fixed' where a bridge or tunnel was (it "
                  "carries trains and cars at land pace); the link count is not a preference but the number of components adjacency "
                  "leaves, measured at eight. `endowment` is motorway density over the "
                  "ROSTER mean, dimensionless, so src/ never learns what a kilometre is. "
                  "See docs/network-model.md."),
        "edges": edges,
        "endowment": endowment,
    }
    write_geojson(REGION_GRAPH_OUT, payload, indent=2)
    print(f"region graph: {len(edges)} edges "
          f"({sum(1 for e in edges if e[3] == 'sea')} sea, {sum(1 for e in edges if e[3] == 'fixed')} fixed), {len(endowment)} endowments")


def assign_cities(index):
    """GeoNames places, filed under the region whose polygon contains them.

    THE JOIN CANNOT GO THROUGH GEONAMES' OWN `admin1`, and that is why the geometry is
    downloaded rather than only a code table: for France `admin1` is the 13 modern
    regions, which is NUTS 1 and therefore COARSER than the NUTS 2 the row asked for.
    A code join would be silently wrong for at least one nation and unverifiable for
    the rest. A point in a polygon is exact, uniform across the ten, needs no lookup
    table, and checks the geometry against the register while it works.

    Three outcomes and each says something true: inside, snapped (a coastal commune the
    10M coastline cuts), or overseas -- a place inside a region the bounding box
    dropped, which belongs in the residual. Anything else stops the import.
    """
    path = SOURCES / "geonames" / "cities15000.zip"
    if not path.exists():
        sys.exit(f"missing {path.relative_to(ROOT)} -- see docs/data-sources.md")
    with zipfile.ZipFile(path) as archive:
        raw = archive.read("cities15000.txt").decode("utf-8")

    by_country = {}
    for line in raw.splitlines():
        fields = line.split("\t")
        if len(fields) < 15:
            continue
        if fields[7] in CITY_EXCLUDED_FEATURE_CODES:
            continue
        by_country.setdefault(fields[8], []).append({
            "name": fields[1],
            "ascii": fields[2],
            "lat": float(fields[4]),
            "lon": float(fields[5]),
            "population": int(fields[14]),
            # The commune: GeoNames' admin codes down to admin4, or None where the
            # source leaves admin4 empty (drop_commune_parts reads it).
            "commune": tuple(fields[10:14]) if fields[13] else None,
        })

    counts = {"inside": 0, "snapped": 0, "overseas": 0, "subdivisions": 0, "commune_parts": 0}
    for nid in NATIONS:
        entry = index[nid]
        boxes = []
        for region in entry["kept"]:
            lons = [p[0] for poly in region["polygons"] for p in poly[0]]
            lats = [p[1] for poly in region["polygons"] for p in poly[0]]
            region["cities"] = []
            region["_boxed"] = [(poly, min(p[0] for p in poly[0]), min(p[1] for p in poly[0]),
                                 max(p[0] for p in poly[0]), max(p[1] for p in poly[0]))
                                for poly in region["polygons"]]
            boxes.append((region, min(lons), min(lats), max(lons), max(lats)))

        for city in by_country.get(CITY_COUNTRY[nid], []):
            lon, lat = city["lon"], city["lat"]
            home = None
            for region, x0, y0, x1, y1 in boxes:
                if not (x0 <= lon <= x1 and y0 <= lat <= y1):
                    continue
                # A polygon's own box first: at EuroGlobalMap's density a ring runs to
                # tens of thousands of vertices and most polygons of a region are islands.
                if any(a <= lon <= c and b <= lat <= d and _point_in_polygon(lon, lat, p)
                       for p, a, b, c, d in region["_boxed"]):
                    home = region
                    break
            if home is not None:
                counts["inside"] += 1
                home["cities"].append(city)
                continue

            if any(any(_point_in_polygon(lon, lat, p) for p in region["all_polygons"])
                   for region in entry["dropped"]):
                counts["overseas"] += 1
                continue

            nearest = min(entry["kept"],
                          key=lambda r: _distance_to_polygons(lon, lat, r["polygons"]))
            near_kept = _distance_to_polygons(lon, lat, nearest["polygons"])
            near_dropped = min(
                (_distance_to_polygons(lon, lat, r["all_polygons"])
                 for r in entry["dropped"]),
                default=float("inf"))
            # An island off a region the bbox dropped is overseas even when it falls
            # outside that region's own coarse polygon -- La Palma and Lanzarote are
            # ten degrees from mainland Spain and would otherwise snap to Andalucia.
            if near_dropped < near_kept:
                counts["overseas"] += 1
            elif near_kept <= CITY_SNAP_DEG:
                counts["snapped"] += 1
                nearest["cities"].append(city)
            elif nid in ADMIN1_NATIONS or nid in SINGLE_REGION:
                # V4.11a2. GeoNames files a place by its country code while the
                # register's geometry is Natural Earth's, and the two disagree in
                # one place: Natural Earth draws Crimea and Sevastopol inside
                # Russia, GeoNames files their towns under UA. A place outside
                # every polygon of a synthetic-region nation is outside the
                # register, the residual's kind -- counted, never invented into
                # the nearest oblast.
                counts["outside"] = counts.get("outside", 0) + 1
            else:
                sys.exit("%s: '%s' at %.4f,%.4f is %.2f deg from any region"
                         % (nid, city["name"], lon, lat, near_kept))

        counts["subdivisions"] += drop_numbered_subdivisions(entry["kept"])
        counts["commune_parts"] += drop_commune_parts(entry["kept"])

        # V3.3. A region the register cannot name is not the register's object --
        # "a main city plus the sum of the smaller cities under it" -- and the
        # top-up rule assumed every region had SOME GeoNames place, which Aland
        # (FI20) proves false on the EU-29 roster: cities15000's own cut sits
        # above Mariehamn, so the island carries no place at all. Into the
        # residual it goes, where extra-regio and the overseas regions already
        # live, and the count is printed rather than absorbed.
        unnamed = [r for r in entry["kept"] if not r["cities"]]
        if unnamed:
            entry["kept"] = [r for r in entry["kept"] if r["cities"]]
            entry["dropped"].extend(unnamed)
            counts["unnamed"] = counts.get("unnamed", 0) + len(unnamed)
    return counts


NUMBERED_SUBDIVISION = re.compile(r"^(.+?) \d")


def drop_numbered_subdivisions(regions):
    """`Paris 15 Vaugirard` is not a city and CITY_EXCLUDED_FEATURE_CODES cannot see
    it, because GeoNames codes some Paris arrondissements `PPLX` and others plain
    `PPL` -- `Paris 13e Arrondissement` is one, `Paris 15 Vaugirard` at 229 713 is the
    other. Twenty Paris arrondissements and sixteen Marseille ones come through the
    feature filter, and select_cities()' fit rule does not stop them either, because
    Ile-de-France is large enough to hold Paris and its own districts.

    The discriminator is a NUMBER, and that is what makes this a rule rather than a
    list. A plain name-prefix test also eats `Mansfield Woodhouse`, `Newport Pagnell`,
    `Amersham on the Hill`, `Ischia Porto` and `Kronberg Tal`, which are five real
    places; requiring a digit immediately after the parent's name catches all
    thirty-six subdivisions and none of the five. Scoped to a parent in the SAME
    region and larger than the child, so a genuine `Frankfurt 1` somewhere else could
    not remove a city it has nothing to do with.
    """
    dropped = 0
    for region in regions:
        names = {c["ascii"]: c["population"] for c in region["cities"]}
        keep = []
        for city in region["cities"]:
            match = NUMBERED_SUBDIVISION.match(city["ascii"])
            parent = match.group(1) if match else None
            if parent and names.get(parent, 0) > city["population"]:
                dropped += 1
                continue
            keep.append(city)
        region["cities"] = keep
    return dropped


def drop_commune_parts(regions):
    """`Gare` and `Maison Blanche` are quarters of Paris's 13th arrondissement, coded
    plain `PPL` with no number in their names, so neither the feature filter nor
    drop_numbered_subdivisions() sees them -- and a body firm shipped in the city of
    "Gare" (Interface, screen 5, 2026-11-14). What gives them away is the COMMUNE:
    GeoNames files each under admin4 75056, Paris's own. A place that shares its
    commune with a larger place of the same region is a part of it, not a city.

    Measured on the 41-nation roster it drops six places and each is a district of a
    larger one: Gare and Maison Blanche (Paris), Juan-les-Pins (Antibes), Deurne
    (Antwerp), Wattenscheid (Bochum since 1975) and Lido di Ostia (Rome). A place
    with no admin4 is never grouped -- an empty code says nothing about a commune.
    """
    dropped = 0
    for region in regions:
        largest = {}
        for city in region["cities"]:
            key = city.get("commune")
            if key is not None and city["population"] > largest.get(key, -1):
                largest[key] = city["population"]
        keep = []
        for city in region["cities"]:
            key = city.get("commune")
            if key is not None and city["population"] < largest[key]:
                dropped += 1
                continue
            keep.append(city)
        region["cities"] = keep
    return dropped


def floor_share(value, places=6):
    """Round a share DOWN, so the residual absorbs the rounding rather than losing to
    it. Rounding to nearest put Germany's sixteen Laender at 1.000003 of Germany and
    the Netherlands' twelve provinces at 1.000001 -- a residual of minus three parts in
    a million, which is arithmetically nothing and is still a partition that does not
    hold. Flooring guarantees the sum is at or under the true sum and therefore at or
    under 1.0, at a cost bounded by 112 x 1e-6 across the whole roster."""
    scale = 10 ** places
    return int(value * scale) / scale


def _city_slug(city):
    ascii_name = city["ascii"] or city["name"]
    slug = re.sub(r"[^a-z0-9]+", "_", ascii_name.lower()).strip("_")
    return slug or "city"


def select_cities(region):
    """The named half of a region, in descending order, taken only while it FITS.

    A city's share is of its region, so the named cities cannot add up to more than
    the region -- and the raw data says they do, for two unrelated reasons the same
    rule settles:

    * GEONAMES MIXES ADMINISTRATIVE LEVELS, and the feature-code filter above does not
      catch it because these are not `PPLX`. `UKI London` carries London at 8.96 M and
      then Islington, Westminster, Bexley, Croydon and fifteen more BOROUGHS OF IT,
      summing to 1.325 of the region; Brussels carries Anderlecht, Schaerbeek,
      Molenbeek, Ixelles and Uccle, which are communes of the same region, summing to
      1.285. Taken in descending order the agglomeration is named first and its own
      parts no longer fit, which is the right answer and needs no list of exceptions.
    * THE TWO SOURCES DISAGREE ABOUT CITY-STATES. Eurostat puts Hamburg at 1.854 M and
      GeoNames at 1.974 M, a 6 % difference of definition and vintage; Ceuta and
      Melilla are the same case at 1.5 % and 0.1 %. Here the largest city IS the
      region, so it is admitted at a share of exactly 1.0 and the residual is zero,
      which is true of a city-state and false of nobody.

    Stopping at the first city that does not fit rather than skipping it: the list is
    descending, so skipping would admit Uccle while refusing Schaerbeek, and a rule
    whose output depends on which of two arbitrary neighbours is larger is not a rule.
    """
    ordered = sorted(region["cities"], key=lambda c: (-c["population"], c["ascii"]))
    above = [c for c in ordered if c["population"] >= CITY_MIN_POP]
    if not above and CITY_TOPUP_LARGEST and ordered:
        above = ordered[:1]

    named, room = [], region["population"]
    for city in above:
        if city["population"] <= room:
            named.append((city, city["population"] / region["population"]))
            room -= city["population"]
        elif not named:
            named.append((city, 1.0))
            room = 0
            break
        else:
            break
    return named



# ---------------------------------------------------------------------------
# V4.11a2. The five neighbours NUTS does not cover -- BIH UKR MDA XKX BLR.
# Natural Earth admin-1 (public domain, 1:10m) is the geometry, GeoNames the
# population; both are made to look like NUTS to the pipeline above (a synthetic
# GISCO-shaped feature and a synthetic population per code), so every later stage
# -- the city join, the register, the region geometry, the graph -- runs unchanged.
# The economics are PROXY_SERIES's (no regional series exists for any of the five).
# ---------------------------------------------------------------------------

ADMIN1_SOURCE = "ne_10m_admin_1_states_provinces.geojson"

# The cross-source adjacency's two numbers (build_region_graph). Vertices are
# hashed into cells of ADJACENCY_TOL_DEG and compared over the 3x3 neighbourhood,
# so a "hit" is a vertex within one to two cells -- roughly 0.05-0.1 deg, 4-10 km,
# the gap between GISCO's 1:10M and Natural Earth's 1:10m drawings of one border.
# The hit count was SWEPT on this exact test and checked against the
# real map: at 3 and at 6 it admits five pairs that do not touch (Mazowieckie-
# Brest, Kyiv City-Chernihiv, the Federation-Montenegro, Borsod-Zakarpattia,
# North-West Romania-Chernivtsi), at 10 it admits none and keeps every real
# border of the five (33 edges).
ADJACENCY_TOL_DEG = 0.05
ADJACENCY_HITS = 10
# The three pairs the rule admits that no land joins, found at the L8 swap to EuroGlobalMap
# (EuroGlobalMap's finer coast brings more vertices under the tolerance): the Dodecanese's
# South Aegean against the Turkish coast two to ten km across the strait (Kastellorizo is
# two km from Kas, Kos four from Bodrum -- 23 and 24 hits, as many as a real border), and
# the north-west of Romania against Chernivtsi, which meet at the Ukrainian tripoint only
# (the pair the sweep above already kept out at ten, back at eleven). A strait is a sea
# link's job (SEA_LINKS), and the graph keeps its component count.
ADJACENCY_NOT_LAND = {("EL42", "TR3"), ("EL42", "TR6"), ("RO11", "UA77"), ("HU23", "RS12")}
# HU23 (Baranya) against Vojvodina: EuroGlobalMap's Hungary and Natural Earth's Serbia come
# within 4.7 km at the nearest and 4 vertices lie under the tolerance -- Baranya touches
# Croatia only (checked at full resolution, review of #529).
# The one border the shared-vertex rule misses: Bacs-Kiskun (HU33) and Croatia's Pannonian
# region (HR02) meet at the Hercegszanto tripoint, which EuroGlobalMap draws 0.005 deg
# (about 400 m) apart on each side, so no vertex is shared. GISCO had it as one edge and it
# is a real, short border (checked at full resolution, same review).
ADJACENCY_LAND = {("HR02", "HU33")}

# Region per admin-1 unit for these, dissolved to ONE region for the single-region
# two (the LUX precedent). Moldova is dissolved from its 40 admin-1 units rather
# than read from the 1:50m outline so its border has the SAME vertices as
# Ukraine's -- one source, one resolution, a shared-vertex adjacency.
ADMIN1_NATIONS = ("UKR", "BLR", "BIH")
SINGLE_REGION = {"MDA": ("MD00", "Moldova"), "XKX": ("XK00", "Kosovo")}

# Natural Earth's English names are a decade old in three places and collide in
# two: the city and the oblast of Kyiv, and of Minsk, carry one name each.
ADMIN1_NAMES = {
    "UA-30": "Kyiv City", "UA-32": "Kyiv Oblast", "UA-51": "Odesa",
    "BY-HM": "Minsk City", "BY-MI": "Minsk Region",
}

# Bosnia's 18 Natural Earth units are the Federation's ten cantons beside the
# Republika Srpska's regions -- finer than any nation on the roster (3.2 M people
# in 18 units; Serbia carries 6.6 M in 4), the CHE-cantons refusal's reason. They
# are dissolved to the country's three constitutional units, the entities. The
# `type_en` field is the reliable key: every canton says Canton (Natural Earth's
# `region` field mislabels Posavina and Brcko as Srpska).
BIH_ENTITIES = (
    ("BA01", "Federation of Bosnia and Herzegovina"),
    ("BA02", "Republika Srpska"),
    ("BA03", "Brčko District"),
)


def _bih_entity(props):
    if props.get("type_en") == "Canton":
        return "BA01"
    if props.get("name", "").startswith("Brčko"):
        return "BA03"
    return "BA02"


# Official regional populations where the statistician publishes them, used IN
# PLACE of the GeoNames city share -- measured at V4.11a2 to be badly biased toward
# urban units (Bosnia's Federation read 81 % against the census's 63 %, Kyiv City
# 15 % against 7 %). Only the SHARES are read: each nation is rescaled to its World
# Bank total, so the vintage gap between these and YEAR moves no national figure.
#   UKR: State Statistics Service estimates for 2022 (pre-invasion residence, Crimea
#        and Sevastopol excluded), as tabulated in Wikipedia's 'Oblasts of Ukraine';
#        Kyiv City 2 952 301 (1 January 2022). Wartime displacement is unmodelled.
#   BLR: Belstat, 1 January 2024.
#   BIH: the 2013 census, entity totals (the last census; no later count exists).
ADMIN1_POPULATION = {
    "UA05": 1566000, "UA07": 1046000, "UA09": 2145000, "UA12": 3214000,
    "UA14": 4157000, "UA18": 1213000, "UA21": 1247000, "UA23": 1699000,
    "UA26": 1382000, "UA30": 2952301, "UA32": 1775000, "UA35": 958000,
    "UA46": 2515000, "UA48": 1126000, "UA51": 2395000, "UA53": 1392000,
    "UA56": 1146000, "UA59": 1094000, "UA61": 1035000, "UA63": 2683000,
    "UA65": 1026000, "UA68": 1274000, "UA71": 1198000, "UA74": 994000,
    "UA77": 897000,
    "BYBR": 1308569, "BYHM": 1992862, "BYHO": 1338617, "BYHR": 992556,
    "BYMA": 981174, "BYMI": 1460289, "BYVI": 1081911,
    "BA01": 2219220, "BA02": 1228423, "BA03": 83516,
}

_ADMIN1_FEATURES = {}

# V4.11a2, measured by tools/frame_probe.gd: Natural Earth's 1:10m admin-1 carries
# ten times GISCO 1:10M's vertex density (Ukraine alone 19 652 region vertices
# against Germany's 1 617), and panning the map at the opening fit went from 51 to
# 133 ms a frame. The DRAWN geometry (data/geo/regions.geojson) is simplified to
# about GISCO's density; the city join and the adjacency read the full-resolution
# polygons, so the register itself does not move. Since the L8 swap EuroGlobalMap's
# 1:1M NUTS3 is the source (1.7 M vertices over the register's regions), and the same
# 0.02 deg keeps the drawn file at a few times GISCO's count rather than forty
# (measured at the swap: 27 344 vertices drawn from GISCO, about 55 000 now); the
# polygons under DRAWN_MIN_AREA are skerries a drawn map at that tolerance cannot show
# (Norway's NO07 alone has 1 907 of them).
DRAWN_SIMPLIFY_DEG = 0.02
DRAWN_MIN_AREA = 0.002  # square degrees, about 25 km2


def _wb_value(code, nid):
    value = load_wb_indicator_for_year(code, YEAR).get(nid)
    if value is None:
        sys.exit(f"{nid}: missing {YEAR} {code}")
    return value


def inject_admin1(populations, nuts):
    """Writes synthetic NUTS-shaped features and populations for the five into
    the two dictionaries build_region_index() reads. Population per unit is the
    GeoNames city sum's share of the national figure -- a proxy that undercounts
    rural regions, recorded in docs/data-sources.md as the bound it is."""
    wanted = [n for n in NATIONS if n in ADMIN1_NATIONS or n in SINGLE_REGION]
    if not wanted:
        return
    with open(SOURCES / ADMIN1_SOURCE, encoding="utf-8") as f:
        admin1 = json.load(f)
    path = SOURCES / "geonames" / "cities15000.zip"
    with zipfile.ZipFile(path) as archive:
        raw = archive.read("cities15000.txt").decode("utf-8")
    places = {}
    for line in raw.splitlines():
        fields = line.split("\t")
        if len(fields) < 15 or fields[7] in CITY_EXCLUDED_FEATURE_CODES:
            continue
        places.setdefault(fields[8], []).append((float(fields[5]), float(fields[4]), int(fields[14])))

    year = REGION_YEARS[0]
    for nid in wanted:
        cc = NUTS_COUNTRY[nid]
        adm0 = {v: k for k, v in GEO_ALIASES.items()}.get(nid, nid)
        units = [f for f in admin1["features"] if f["properties"].get("adm0_a3") == adm0]
        if not units:
            sys.exit(f"{nid}: Natural Earth admin-1 carries no unit for {adm0}")
        groups = {}
        if nid in SINGLE_REGION:
            code, name = SINGLE_REGION[nid]
            groups[code] = (name, [p for u in units for p in _polygons_of(u)])
        elif nid == "BIH":
            names = dict(BIH_ENTITIES)
            for u in units:
                code = _bih_entity(u["properties"])
                groups.setdefault(code, (names[code], []))[1].extend(_polygons_of(u))
        else:
            for u in units:
                iso = u["properties"]["iso_3166_2"]
                code = cc + iso.split("-")[1]
                name = ADMIN1_NAMES.get(iso, u["properties"].get("name_en") or u["properties"]["name"])
                groups[code] = (name, _polygons_of(u))

        national = _wb_value("SP.POP.TOTL", nid)
        city_pop = {}
        for code, (name, polys) in groups.items():
            if nid in SINGLE_REGION or nid == "BIH":
                polys = dissolve(polys)
                groups[code] = (name, polys)
            total = 0
            for lon, lat, pop in places.get(CITY_COUNTRY[nid], []):
                if any(_point_in_polygon(lon, lat, p) for p in polys):
                    total += pop
            city_pop[code] = total
        if nid in ADMIN1_NATIONS:
            # The official table must cover every unit: falling back to the city
            # share for one code would silently reinstate the measured bias.
            missing = [code for code in groups if code not in ADMIN1_POPULATION]
            if missing:
                sys.exit(f"{nid}: ADMIN1_POPULATION carries no figure for {missing}")
            city_pop = {code: ADMIN1_POPULATION[code] for code in groups}
        named = sum(city_pop.values())
        if named <= 0:
            sys.exit(f"{nid}: no GeoNames place falls inside any admin-1 unit")
        for code, (name, polys) in groups.items():
            feature = {"type": "Feature",
                       "properties": {"NUTS_ID": code, "NAME_LATN": name},
                       "geometry": {"type": "MultiPolygon", "coordinates": polys}}
            nuts[REGION_LEVEL[nid]][code] = feature
            _ADMIN1_FEATURES[code] = feature
            # A unit with no place over cities15000's cut reads 0 and drops into
            # the residual through assign_cities' Aland rule.
            populations[year][code] = round(national * city_pop[code] / named)
        populations[year][cc] = round(national)
        print(f"admin-1: {nid} {len(groups)} regions, outer rings "
              f"{sum(len(g[1]) for g in groups.values())}")


def natural_national_rate(nid):
    """Per cent per year, signed: the World Bank's crude birth minus death rate
    (per mille), averaged over the standard window -- for the five, which have no
    regional natural-change series, one measured national rate for every region
    rather than Britain's zeros."""
    rates = []
    for year in range(TREND_FROM_YEAR, YEAR + 1):
        b = load_wb_indicator_for_year("SP.DYN.CBRT.IN", year).get(nid)
        d = load_wb_indicator_for_year("SP.DYN.CDRT.IN", year).get(nid)
        if b is not None and d is not None:
            rates.append((b - d) / 10.0)
    if not rates:
        sys.exit(f"{nid}: no crude birth/death rate in [{TREND_FROM_YEAR}, {YEAR}]")
    return round(sum(rates) / len(rates), 3)


COHESION_CATEGORIES = ROOT / "tools" / "cohesion_categories.json"


def load_cohesion_categories():
    """{nation id: {region id: category}} from tools/cohesion_categories.json, the committed,
    sourced table of the Union's categories (V5.3 c'). A re-import writes the field from it,
    so it is never hand-edited into data/regions/. A nation absent from the table (Britain,
    the non-members) gets no field; a nation in it must name every region it keeps."""
    if not COHESION_CATEGORIES.is_file():
        sys.exit("missing %s" % COHESION_CATEGORIES)
    table = json.loads(COHESION_CATEGORIES.read_text(encoding="utf-8")).get("regions", {})
    return {nid: {rid: row["category"] for rid, row in rows.items()} for nid, rows in table.items()}


COHESION_SOURCE = ("; cohesion_category from tools/cohesion_categories.json (Commission "
                   "Implementing Decision (EU) 2021/1130, Annexes I to III, and 2014/99/EU for the "
                   "70 % case; Eurostat demo_r_d2jan 2021 for the population weights of a region "
                   "made of several NUTS 2 regions)")
COHESION_NOTE = (" `cohesion_category` is the Union's category of the region for 2021-2027 "
                 "(less_developed, transition, transition_former_less_developed or "
                 "more_developed), the one of the part holding most of its people when the "
                 "region is several NUTS 2 regions; it is read from the committed table, so a "
                 "re-import reproduces it. It sets the co-financing rate (data/units/cofinancing.json).")


def cohesion_field(cohesion, nid, code):
    """{} for a nation outside the table; the region's category otherwise, and a kept region
    with no row stops the import (a half-filled nation would pay 0 % silently)."""
    if nid not in cohesion:
        return {}
    if code not in cohesion[nid]:
        sys.exit("%s: kept region %s has no row in %s" % (nid, code, COHESION_CATEGORIES))
    return {"cohesion_category": cohesion[nid][code]}


def build_regions():
    """{nation id: the file to write}, plus the index and the join's own counts."""
    cohesion = load_cohesion_categories()
    populations = load_eurostat_region_population()
    nuts = load_nuts()
    inject_admin1(populations, nuts)
    index = build_region_index(populations, nuts)
    counts = assign_cities(index)
    gdp = load_region_gdp()
    unemployment = load_region_unemployment()
    overlay_gbr_ons(gdp, unemployment)
    mixes = load_region_sector_mix()
    natural = load_natural_change(
        {nid: [r["id"] for r in index[nid]["kept"]] for nid in NATIONS})

    files = {}
    for nid in NATIONS:
        entry = index[nid]
        national = entry["national"]
        cc = NUTS_COUNTRY[nid]
        national_gdp = gdp.get(cc)
        national_rate = unemployment.get(cc)
        national_gva_mix = normalised_mix(mixes[cc]) if cc in mixes else None
        # The proxy triggers on the NATION's figure rather than on the code, so a
        # series that thins out later takes the same documented path rather than a new
        # one. Only PROXY_SERIES may take it, series by series: everywhere else a
        # missing national figure is a broken download, not a dataset boundary.
        proxy_gdp = national_gdp is None
        proxy_rate = national_rate is None
        for series, missing in (("gdp", proxy_gdp), ("unemployment", proxy_rate)):
            if missing and not proxied(nid, series):
                sys.exit(f"{nid}: regional {series} missing and no fallback is authored")
        proxy = proxy_gdp and proxy_rate
        regions = []
        for region in entry["kept"]:
            cities = []
            used = set()
            for city, share in select_cities(region):
                slug = _city_slug(city)
                if slug in used:
                    n = 2
                    while f"{slug}_{n}" in used:
                        n += 1
                    slug = f"{slug}_{n}"
                used.add(slug)
                cities.append({
                    "id": f"{region['id']}_{slug}",
                    "name": city["name"],
                    "share": floor_share(share),
                    "lonlat": [round(city["lon"], 4), round(city["lat"], 4)],
                })
            share = floor_share(region["population"] / national)
            code = region["id"]

            if proxy:
                region_gdp_share = share
                region_rel = 1.0
                region_mix = dict(proxy_mix(nid))
            else:
                if proxy_gdp:
                    region_gdp_share = share
                else:
                    region_gdp = econ_figure(gdp, code)
                    if region_gdp is None:
                        sys.exit(f"{nid}: region {code} has a polygon and no GDP figure")
                    region_gdp_share = floor_share(region_gdp / national_gdp)
                if proxy_rate:
                    region_rel = 1.0
                else:
                    region_rel = round(
                        econ_figure(unemployment, code, national_rate) / national_rate, 6)
                # The mix degrades one step at a time, measured figure first: the
                # region's own GVA, then the nation's own GVA, then -- Switzerland's
                # case, where nama_10r_3gva carries a TOTAL branch and no branches at
                # all -- the nation's own World Bank sector shares. Those are measured
                # and already committed in data/nations/, so no number is invented;
                # what is lost is only LOCATION, and Switzerland having no MIX
                # divergence is a bound the model doc records, not a defect to patch.
                region_gva = econ_figure(mixes, code)
                if region_gva:
                    region_mix = normalised_mix(region_gva)
                elif national_gva_mix:
                    region_mix = dict(national_gva_mix)
                else:
                    region_mix = dict(proxy_mix(nid))

            regions.append({
                "id": code,
                "name": region["name"],
                "share": share,
                "gdp_share": region_gdp_share,
                "unemployment_rel": region_rel,
                "sector_mix": region_mix,
                "natural_change_pct": natural[nid]["rates"][code],
                **cohesion_field(cohesion, nid, code),
                "cities": cities,
            })

        # THE DECOMPOSITION HAS TO BE EXACT, NOT APPROXIMATE. src/sim/regions.gd reads
        # a regional rate as `national rate x unemployment_rel`, so if the
        # population-weighted mean of the ratios is not 1.0 the regions say something
        # about the country that the country's own figure does not. Weighted over the
        # NAMED regions renormalised to sum 1, because the unnamed residual has no
        # rate of its own and inventing one would be a number nobody measured.
        weight_total = sum(r["share"] for r in regions)
        if weight_total > 0.0:
            mean = sum(r["share"] * r["unemployment_rel"] for r in regions) / weight_total
            if mean > 0.0:
                for r in regions:
                    r["unemployment_rel"] = round(r["unemployment_rel"] / mean, 6)

        nat_window = natural[nid]["window"]
        files[nid] = {
            "_source": ("Eurostat demo_r_pjangrp3 NUTS %d (%d); "
                        "%s; GeoNames cities15000; "
                        "%s%s%s"
                        % (entry["level"], entry["year"], geometry_source(nid),
                           ("population proxy -- %s, so gdp_share is the "
                            "population share, unemployment_rel is 1.0 and the mix is the "
                            "national mix" % PROXY_SERIES[nid]["why"]
                            if proxy else
                            ("ONS regional GDP, ITL1, 2024 (Table 5, pounds million, "
                             "GDP standing in for GVA, which ONS publishes no per head), "
                             "and ONS LFS unemployment, 16+ seasonally adjusted, "
                             "Jun-Aug 2026 (Open Government Licence v3.0)"
                             if nid == "GBR" else
                             "Eurostat nama_10r_2gdp, lfst_r_lfu3rt and nama_10r_3gva (%d)"
                             % REGION_ECON_YEAR)
                            + ("; regional GDP is the population-share proxy -- %s"
                               % PROXY_SERIES[nid]["why"] if proxy_gdp else "")
                            + ("; unemployment_rel is 1.0 -- %s"
                               % PROXY_SERIES[nid]["why"] if proxy_rate else "")),
                           ("; branch GVA is absent for the country, so every region "
                            "carries the nation's own World Bank sector shares"
                            if national_gva_mix is None and not proxy else ""),
                           ("; natural change from demo_r_gind3 NATGROWRT, window-averaged "
                            "%d-%d" % nat_window
                            if nat_window else
                            ("; natural change is the national World Bank crude rate, "
                             "%.3f %%/yr, in every region -- %s"
                             % (natural[nid]["rates"][entry["kept"][0]["id"]],
                                PROXY_SERIES[nid]["natural_why"])
                             if PROXY_SERIES[nid].get("natural_national") else
                             "; natural change is 0.0 for every region -- %s, "
                             "and a differential mixing measured and invented rates "
                             "invents flows" % PROXY_SERIES[nid]["natural_why"])))),
            "_year": entry["year"],
            "_note": ("Generated by tools/import_data.py -- every field here is "
                      "dataset-derived and a re-import overwrites the file whole. "
                      "`share` is of the NATION for a region and of its own REGION "
                      "for a city; both sums are below 1.0 and the remainder is the "
                      "unnamed residual -- extra-regio and overseas at the national "
                      "level, rural and small towns at the regional one. `gdp_share` "
                      "is of the NATION's GDP and its residual is extra-regio; "
                      "`unemployment_rel` is the region's rate over the nation's, "
                      "normalised so the population-weighted mean is exactly 1.0; "
                      "`sector_mix` sums to exactly 1.0; `natural_change_pct` is the "
                      "region's crude rate of births minus deaths, per cent per year, "
                      "signed, window-averaged over the years named in _source -- the "
                      "mean over live shares is taken in the sim, not here. See "
                      "docs/geography-model.md, docs/region-economy-model.md and "
                      "docs/natural-change-model.md."),
            "regions": regions,
        }
        if nid in cohesion:
            files[nid]["_source"] += COHESION_SOURCE
            files[nid]["_note"] += COHESION_NOTE
    return files, index, counts


def build_region_geo(index):
    """One feature per region that survived, at the roster's own 4-decimal precision.

    Not merged into europe.geojson: that file is one feature per NATION and map_view.gd
    hit-tests it, so a second kind of feature in it would make `_nation_at_lonlat()`
    answer for two things -- which is exactly the property U6c refused to give up for
    project markers.
    """
    drawn = simplify_shared({region["id"]: region["polygons"]
                             for nid in NATIONS for region in index[nid]["kept"]},
                            DRAWN_SIMPLIFY_DEG, DRAWN_MIN_AREA)
    crossing = crossing_rings(drawn)
    if crossing:  # the map cannot triangulate a ring that crosses itself
        sys.exit(f"drawn geometry: {len(crossing)} rings cross: {crossing[:5]}")
    features = []
    for nid in NATIONS:
        for region in index[nid]["kept"]:
            kept = [[clean_ring(ring) for ring in polygon] for polygon in drawn[region["id"]]]
            features.append({
                "type": "Feature",
                "properties": {"id": region["id"], "nation": nid, "name": region["name"]},
                "geometry": {"type": "MultiPolygon", "coordinates": kept},
            })
    features.sort(key=lambda f: f["properties"]["id"])
    return {"type": "FeatureCollection", "features": features}


def write_region_file(nid, payload):
    REGIONS_DIR.mkdir(parents=True, exist_ok=True)
    path = REGIONS_DIR / f"{nid}.json"
    text = json.dumps(payload, ensure_ascii=False, indent=2)
    confined(path).write_text(compact_scalar_arrays(text) + "\n", encoding="utf-8", newline="\n")


def check_register_sources():
    """Every data/regions/ file's _source names its nation's real geometry source. No data
    is read but the register files: the licence audit reads these strings (review of #529)."""
    bad = []
    for nid in NATIONS:
        path = ROOT / "data" / "regions" / f"{nid}.json"
        source = json.loads(path.read_text(encoding="utf-8")).get("_source", "") if path.exists() else ""
        if geometry_source(nid) not in source:
            bad.append(f"{nid}: _source lacks '{geometry_source(nid)}'")
    if bad:
        sys.exit("register geometry sources are stale -- re-run tools/import_data.py:" + "\n  " + "\n  ".join(bad))
    print(f"register geometry sources: {len(NATIONS)} nations match")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--year", type=int, default=YEAR)
    parser.add_argument("--check-sources", action="store_true",
                        help="check the registers' _source against the geometry sources, then stop")
    parser.add_argument("--geo-only", action="store_true",
                        help="rewrite europe.geojson from the committed regions.geojson and stop "
                             "(no register, no gpkg)")
    args = parser.parse_args()
    if args.check_sources:
        check_register_sources()
        return
    if args.geo_only:
        with open(REGION_GEO_OUT, encoding="utf-8") as f:
            write_geojson(GEO_OUT, build_geo(json.load(f)), indent=2)
        print(f"Wrote {GEO_OUT.relative_to(ROOT)}")
        return

    imported = build_imported_block(args.year)
    for nid in NATIONS:
        write_nation_file(nid, imported[nid])

    GEO_OUT.parent.mkdir(parents=True, exist_ok=True)
    world = build_world()
    # Compact rather than indent=2: the world file is one long list of coordinate
    # pairs nobody reads by hand, and pretty-printing it roughly triples a file
    # that is already the largest thing in data/.
    write_geojson(WORLD_OUT, world, indent=None)

    # V2.2a. The region geometry is written from the SAME index the register is
    # built from, rather than re-read, so the two cannot describe different rosters.
    region_files, region_index, join = build_regions()
    for nid in NATIONS:
        write_region_file(nid, region_files[nid])
    region_geo = build_region_geo(region_index)
    write_geojson(REGION_GEO_OUT, region_geo, indent=None)
    write_geojson(GEO_OUT, build_geo(region_geo), indent=2)

    # V2.7. The transport graph, built from the same register and the same GISCO
    # geometry the roster was -- one source, so the graph's ids cannot drift from
    # the register's.
    build_region_graph(region_files, load_nuts())

    print(f"Imported {len(NATIONS)} nations for {args.year}.")
    print(f"Wrote {GEO_OUT.relative_to(ROOT)}")
    print(f"Wrote {WORLD_OUT.relative_to(ROOT)} ({len(world['features'])} features)")
    regions = sum(len(f["regions"]) for f in region_files.values())
    cities = sum(len(r["cities"]) for f in region_files.values() for r in f["regions"])
    print(f"Wrote data/regions/ ({regions} regions, {cities} cities)")
    print(f"Wrote {REGION_GEO_OUT.relative_to(ROOT)} ({len(region_geo['features'])} features)")
    print("  city join: %d inside, %d snapped, %d overseas, %d numbered subdivisions dropped, "
          "%d commune parts dropped, "
          "%d regions unnamed (residual)"
          % (join["inside"], join["snapped"], join["overseas"], join["subdivisions"],
             join["commune_parts"], join.get("unnamed", 0)))


def write_geojson(path, collection, indent):
    separators = None if indent else (",", ":")
    text = json.dumps(collection, ensure_ascii=False, indent=indent, separators=separators)
    confined(path).write_text(text + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
