---
title: Network Data Gate
tags:
  - data
  - licensing
  - network
---

# The network data gate (V5.4a)

V5.4's step 0 ([[v5]] "V5.4"): before any road, railway, port or river is drawn or
priced, which source carries each layer, under which licence, and can its linework
carry the 640 edges of `data/geo/region_graph.json`? Nothing in `data/`, `src/` or
`assets/` changed in this block. The datasets live outside the repo
(`F:/Dev/autoclaw-out/v54a/`). The instrument is `tools/network_gate_probe.py`
(stdlib only), plus the "N" rows added to `tools/frame_probe.gd`.

[[data-sources]] refused Natural Earth roads at V3.4 on the **attribute** join, because
no property names a region pair. It left one thing unpriced: **geometric** attribution,
meaning a graph built from the linework and routed between the two regions' principal
cities. This page prices that, for every candidate source.

## Recommendation per layer

| Layer | Source | Why | Its own file in `data/` |
|---|---|---|---|
| Roads | **EuroGlobalMap `RoadL` + `FerryL`**; Natural Earth roads for the six nations EGM's road layer lacks | EGM routes 554 of 640 with a median detour of 1.19. Adding Natural Earth for BLR, TUR, ALB, MNE, XKX and BIH brings it to **608 of 640** | EGM roads (EGM licence); NE roads for the six (public domain) |
| Rail | **Natural Earth railroads** | Routes 504 of 640, more than EGM's 435, and is public domain. EGM adds 19 edges NE misses (523 together) | NE rail (public domain); EGM rail only if 5.4c needs those 19 edges or EGM's attributes |
| Rail speed / electrification | OpenStreetMap, *pending* (see "OpenStreetMap rail" below) | Neither NE nor EGM records a line speed (L1) | ODbL file, alone (L2, L6) |
| Ports | **Natural Earth ports** | 234 in the roster, public domain. EGM has no port layer (only 579 ferry stations) | NE (public domain) |
| Airports | **Natural Earth airports** | 137 in the roster, all 41 nations. EGM has 1 001 airfields but none in 7 nations (incl. TUR, BLR), and its airfields include small fields | NE (public domain) |
| Rivers (drawn) | **Natural Earth 1:10m rivers + lake centrelines** | Public domain, 166 features, 38 of 41 nations; the 3 without (CYP, DNK, MLT) have no river at this scale | NE (public domain) |
| Navigable waterways | **EuroGlobalMap `WatrcrsL` where `NVS = 3`** | The only source that says which water carries boats: 12 322 features in 30 nations, DEU 7 082 km, FRA 6 057, NLD 5 042 | EGM (EGM licence) |
| Lakes | **Natural Earth 1:10m lakes** | 170 in the roster, public domain. EGM's 98 323 lake polygons weigh 55.75 MB raw | NE (public domain) |
| Europe river/lake supplements | **Refused** | Natural Earth calls them public domain, but its own page says the CCM source linework "is available for non-commercial use" (L8) | none |

## The V5.4 licence rules (decided, 2026-11-28)

The author handed every licence call to the parent session ("prend la meilleure décision
possible, je ne veux pas etre embeté plus tard"). The parent decided the rules below.
**No licence call is left open.**

- **L1.** Per layer, take the most permissive source that does the job. Public domain
  (Natural Earth) comes first, then attribution-only (EuroGlobalMap). Share-alike (OSM
  ODbL) is used only where it brings something no other source has: rail speed,
  electrification, usage.
- **L2.** One source per derived file in `data/`, never two licences in one file. Each
  file gets its own `REUSE.toml` annotation and its licence text in `LICENSES/`
  (`ODbL-1.0.txt` and `LicenseRef-EuroGeographics-OpenData.txt` get added there), the
  way the OGL and etalab files already sit. Combining layers in memory at runtime is fine.
  The author's own words on EGM: "ok pour la licence à part dans data/". An EGM-derived
  file keeps `LicenseRef-EuroGeographics-OpenData`, never the project's `CC-BY-NC-4.0`,
  because the EGM licence forbids sub-licences that "impose any additional and different
  conditions", and NonCommercial is one.
- **L3.** Attribution goes in three places: `ATTRIBUTION.md` (through its regen tool), the
  in-game credits screen, and one line on the map legend whenever a layer from that
  source is drawn. That is the safest reading of the OSMF attribution guidelines and of
  EGM's "within every use of the Dataset".
- **L4.** The credits add: *simplified for the game, not an official product of
  EuroGeographics, the national mapping agencies or OpenStreetMap*. That closes EGM's
  "erroneous, misleading, scientifically incorrect" clause and its no-endorsement clause.
- **L5.** Versions are pinned: EGM 2026, Natural Earth v5.1.2, the OSM extract date. The
  archives and a text copy of each licence page as read (with its URL and date) are
  kept in `F:/Dev/autoclaw-out/v54a/licences/` (`READ_LOG.txt` lists them), so the terms
  of the version used stay provable if a licensor changes them.
- **L6.** ODbL: the derived rail file sits in the public repo, so the database is
  offered, and the `tools/` script that made it is committed, so the method is
  reproducible.
- **L7.** Belarus, missing from EGM, is covered by Natural Earth, in its own file.
- **L8.** Any source that forbids commercial use, or that would bind the game's code or
  other data, is refused.

## Licence and coverage per source

Coverage is counted by the probe against the 41 nations and 277 regions of
`data/geo/regions.geojson`. A region is located by **even-odd parity over every ring of
the feature**, which needs no ordering. The enclave class (Wien, Bruxelles, Berlin,
București inside their hosts' hole rings) has bitten two earlier probes by both
orderings ([[network-model]] §1, [[data-sources]]).

| Source | Licence (page read 2026-11-28) | Attribution duty | Share-alike reach | REUSE for a derived file | Coverage, 41 nations |
|---|---|---|---|---|---|
| Natural Earth roads 1:10m v5.1.2 | Public domain. https://www.naturalearthdata.com/about/terms-of-use/: "in the public domain" | None ("Crediting the authors is unnecessary"); "Made with Natural Earth" offered | None | `LicenseRef-PublicDomain` (already in `LICENSES/`) | 41/41, 276/277 regions, 7 691 features |
| Natural Earth railroads 1:10m | same | same | None | same | 38/41: CYP, ISL, MLT have no railway; 265/277 regions |
| Natural Earth ports, airports | same | same | None | same | ports 26/41 (the 15 without are the landlocked ones); airports 41/41 |
| Natural Earth rivers + lake centrelines, lakes | same | same | None | same | rivers 38/41 (no CYP, DNK, MLT); lakes 24/41 |
| NE rivers/lakes *Europe supplements* | NE: "public domain", but the CCM source "is available for non-commercial use" (the rivers page) | EC credit optional | n/a | **refused** (L8) | rivers 38/41 |
| EuroGlobalMap 2026 (GeoPackage, 585 393 998 B zip) | EuroGeographics Open Data Licence, https://www.mapsforeurope.org/licence: "any act for any legal purpose, including commercial exploitation" | "within every use": the long statement, or "© EuroGeographics 2026."; per-agency credits in the Attribution Document (GB is Ordnance Survey OpenData under OGL) | None. But sub-licences may add no condition, so the file stays out of CC-BY-NC (L2) | `LicenseRef-EuroGeographics-OpenData` (new) | Portal lists 40 of our 41; **no Belarus**. Measured per layer: roads lack BLR, TUR, ALB, MNE, XKX, BIH; rail lacks ALB, CYP, ISL, MLT, MNE and has ~0 in TUR, BIH, BLR; watercourses 41/41 but TUR 86 km |
| OpenStreetMap rail | ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/ §4.4: a Derivative Database that is Publicly Used must be offered under ODbL; https://www.openstreetmap.org/copyright: credit OpenStreetMap and say the data is under ODbL | "© OpenStreetMap contributors" in the credits and on the legend (L3) | The derived **file** is ODbL (L6). The game is a Produced Work (ODbL §4.5(b)) and needs a notice (§4.3). The rest of `data/` is not reached if the file stays alone (L2) | `ODbL-1.0` (new) | *Pending*: 2–3 countries, below |

The EuroGlobalMap zip carries **no licence file**, only `DOCUMENTS/` (user guide, data
specification, changes) and `METADATA/`. The licence page above is the one its user
guide points to. Its full text as read is in `licences/egm_open_data_licence.txt`.

## Geometric routing over the 640 edges

**The rule was fixed before the first run** (`tools/network_gate_probe.py` docstring). An
edge is *routed* when all four hold:

1. both regions' `cities[0]` reach the linework within 10 km;
2. a path exists between them;
3. the path's length, snaps included, is at most 2.0 × the edge's km in
   `region_graph.json` (the great-circle between the same two cities);
4. at least 0.8 of that length lies in the edge's own two regions. A third region counts
   only where the straight line between the two cities crosses it too (208 of the 623
   land edges do), and open water counts on a sea edge.

How the graph is built:

- **Not noded.** The probe joins each dangling line end to the nearest vertex of
  another line within a stated tolerance, and prints the component count at 0.5, 2 and
  5 km.
- **Snapping.** A city may start from any vertex within 3 km (its own streets) and from
  the nearest vertex of each further piece of linework within the snap radius. The first
  version let a 20 km radius start from whichever vertex lay toward the other city;
  this rule replaced it before any number here was kept.
- **Out of service.** EGM features flagged `EXS` 5 (under construction) or 6 (abandoned)
  are dropped.

**Headline, at 2 km joins** (land of 623, sea of 17):

| Source | Routed of 640 | Land | Sea | Median / p90 detour | Components | Failures, first reason |
|---|---|---|---|---|---|---|
| NE roads | **433** | 430 | 3 | 1.29 / 1.66 | 239 | detour 79, corridor 75, no path 48, no snap 5 |
| NE railroads | **504** | 502 | 2 | 1.28 / 1.56 | 41 | corridor 60, no snap 34, detour 25, no path 17 |
| EGM roads + ferries | **554** | 542 | 12 | 1.19 / 1.31 | 92 | no snap 67, corridor 14, no path 3, detour 2 |
| EGM rail + ferries | **435** | 430 | 5 | 1.28 / 1.60 | 335 | no snap 90, corridor 55, detour 32, no path 28 |
| EGM roads ∪ NE roads, per edge | **608** | 595 | 13 | | | |
| NE rail ∪ EGM rail, per edge | **523** | 517 | 6 | | | |
| any of the four | **622** | 608 | 14 | | | |

The 18 edges no source routes are concentrated in TUR (7 ends), GRC (7), ALB, MKD, AUT
and BGR (3 each). They include three Greek sea edges (CY00–EL30, EL30–EL41, EL30–EL42).

**Sensitivity.** No number reads alone. Each threshold is moved with the other three
held, and only the snap radius re-runs the search:

| Source | joins 0.5 / 2 / 5 km | snap 5 / 10 / 20 km | detour 1.5 / 2 / 3 | corridor 0.5 / 0.8 / 0.95 |
|---|---|---|---|---|
| NE roads | 229 / 433 / 491 | 384 / 433 / 435 | 341 / 433 / 469 | 485 / 433 / 390 |
| NE railroads | 502 / 504 / 506 | 501 / 504 / 507 | 420 / 504 / 518 | 550 / 504 / 465 |
| EGM roads | 552 / 554 / – | 553 / 554 / 556 | 547 / 554 / 555 | 564 / 554 / 529 |
| EGM rail | 432 / 435 / – | 431 / 435 / 441 | 365 / 435 / 450 | 480 / 435 / 398 |

Natural Earth roads are **not noded**: 1 632 components at 0.5 km and 239 at 2 km, so the
score moves from 229 to 491 with the join tolerance alone. The other three barely move.
EGM roads are topologically built (`IntercC` nodes) and form one component of 2.30
million vertices.

Two samples:

- **FR1–FRB** (Paris to Orléans): 225 km by EGM road and 233 km by NE road, against 203
  great-circle.
- **DE3–DE4** (Berlin to Potsdam, 27 km): 30 km by EGM, 80 km by NE roads. That is the
  sparse-NE failure mode.

### What it would add to `data/`

These are the routed paths only (the union, deduplicated), at the roster's 4 decimals.
"Simplified" is Douglas-Peucker at 0.005°, half a screen pixel at max zoom (96 px per
degree), so nothing visible is lost. The committed map holds **50 003 points**
(europe + regions + world, counted by the probe; 37 861 at V3.4).

| Source (2 km joins) | Raw vertices / MB | Simplified vertices (share of the map) | Geometry MB | As GeoJSON MB | Per-edge paths, with repeats, MB |
|---|---|---|---|---|---|
| NE roads | 30 774 / 0.55 | 11 957 (23.9 %) | 0.21 | 0.26 | 0.29 |
| NE railroads | 130 463 / 2.32 | 16 838 (33.7 %) | 0.30 | 0.36 | 0.41 |
| EGM roads | 130 658 / 2.32 | 22 048 (44.1 %) | 0.39 | 0.46 | 0.46 |
| EGM rail | 82 060 / 1.46 | 14 519 (29.0 %) | 0.26 | 0.31 | 0.34 |

The recommended set (EGM roads + NE roads for the six + NE rail) is **under 1.1 MB** as
GeoJSON, in three files. The full layers are far heavier and are not the routed network:

| Full layer, inside the roster | Vertices | Raw coordinate text |
|---|---|---|
| NE roads | 130 360 | 2.32 MB |
| NE rail | 408 373 | 7.07 MB |
| EGM rail | 394 837 | 6.99 MB |
| EGM watercourses | 4 107 995 | 73.19 MB |
| EGM navigable watercourses | 180 388 | 3.17 MB |

## The water

| | Natural Earth 1:10m (public domain) | NE Europe supplement (CCM) | EuroGlobalMap 2026 |
|---|---|---|---|
| Rivers | 166 features, 24 339 vertices, 0.43 MB; 38/41 nations, 210/277 regions | 646 features, 0.54 MB, 38/41. **Refused (L8)** | 246 244 features, 4.1 M vertices, 73 MB; 41/41 (TUR 86 km, ALB 17, MNE 3) |
| Navigability | none (`featurecla` River / Lake Centerline only) | none | `NVS`: 3 = 12 322 features, 5 = 160 261, unpopulated = 73 661 |
| Lakes | 170 polygons, 0.31 MB; 24/41 nations | 450 polygons, 0.19 MB. **Refused (L8)** | 98 323 polygons, 3.1 M vertices, 55.75 MB; 39/41 |

**Rivers drawn: Natural Earth. Navigable waterways: EGM `NVS = 3`.** The NVS reading is
inferred from the names, because the data specification's code list could not be
extracted from its PDF:

- **Coded 3:** Wisla, Dunav/Donau/Duna/Dunarea, Rhein, Elbe, Odra, Nemunas, Weser,
  Nistru, Prut, Tisza. That reads as navigable.
- **Coded 5:** the Loire, Ebro, Tajo, Duero, Inn and Marne. That reads as non-navigable.

The per-nation totals match the real inland networks:

| Nation | EGM navigable km | Real network (approx.) |
|---|---|---|
| DEU | 7 082 | ~7 300 km of federal waterways |
| FRA | 6 057 | ~6 700 km on VNF's network |
| NLD | 5 042 | ~6 200 |

Two flaws to carry into 5.4c:

- **The Rhône is coded 5**, although it carries barges to Lyon.
- **Ukraine's watercourses are almost all unpopulated** (6 359 features), so the Dnipro
  carries no navigable code.

5.4c should keep an authored override list for those two. EGM also flags
`HYP` 2 (intermittent) on 6 118 features.

## Ports and airports

- **Ports.** NE has 234 points in 26 nations; the 15 without are landlocked. Neither
  source has **inland** ports, so Duisburg or Vienna's river port, where the existing
  `river_flood` and freight would sit, has to be authored or derived from the navigable
  layer.
- **Airports.** NE has 137 points in all 41 nations (`type` major 95, mid 36, military
  6). EGM has 1 001 in 34 nations, none in ALB, BGR, BIH, BLR, MKD, MNE or TUR.

## G2 — the drawn cost

*Pending a quiet slot.* The frame probe has to run alone, windowed, with no other Godot
running (AGENTS "One Godot at a time").

The test file is `F:/Dev/autoclaw-out/v54a/final/g2_network.geojson`: the three routed
unions above (EGM roads + NE rail + NE roads), simplified, **2 291 polylines and 50 843
points**. That is an upper bound on what 5.4b would draw for roads and rail. It is drawn
as ONE line mesh built once, V4.10c's pattern (`map_line_mesh.gd` + `map_line.gdshader`),
injected from the probe side. The rows are "N max", "N fit", "N PAN max" and "N PAN fit",
each network-off against network-on, each pair twice so the run's spread prints beside
the delta.

```bash
PROBE_ONLY=N APPDATA="$(mktemp -d)" godot --path . --script res://tools/frame_probe.gd -- --network=F:/Dev/autoclaw-out/v54a/final/g2_network.geojson
```

## OpenStreetMap rail

*Pending the author's download choice* (2–3 Geofabrik country extracts; the tool would
be pyosmium, BSD-2-Clause). Until then OSM rail coverage is **not measured**, and the
Europe file is never fetched. What is settled:

- **The ODbL reach.** The derived rail file is ODbL, alone in its file (L2, L6), never
  merged with EGM-derived data. The game is a Produced Work and carries "© OpenStreetMap
  contributors" in its credits and on the legend (L3).
- **The question OSM answers.** Speed, electrification and usage, which neither Natural
  Earth nor EuroGlobalMap records per line.

## What this does not measure

- **Travel times.** A path's km is not a time; 5.4c owns that, with the TGV Paris–Lyon
  check.
- **Relief.** Nothing here reads elevation.
- **Real-world quality per edge.** "Routed" means the line exists, joins the two cities
  within a 2× detour, and stays in their corridor. It does not mean the line is the
  motorway a player would expect.
- **A route outside the roster box.** Linework is kept where at least one vertex falls in
  the roster's bounding box.

## Reproduce

Sources: Natural Earth v5.1.2 GeoJSON from
`https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/`
(railroads, ports, airports, rivers_lake_centerlines, rivers_europe, lakes,
lakes_europe; roads as in [[data-sources]]). The EuroGlobalMap 2026 GeoPackage comes
from https://www.mapsforeurope.org/access-data, which requires accepting the licence and
giving an e-mail, so the author fetches it.

```bash
python tools/network_gate_probe.py selftest
python tools/network_gate_probe.py route sources/ne_10m_roads.geojson --join-km 2.0 --json OUT.json --out-geojson OUT.geojson
python tools/network_gate_probe.py route EuroGlobalMap_2026.gpkg --table RoadL,FerryL --join-km 2.0 --json OUT.json
python tools/network_gate_probe.py route EuroGlobalMap_2026.gpkg --table RailrdL,FerryL --join-km 2.0 --json OUT.json
python tools/network_gate_probe.py inventory EuroGlobalMap_2026.gpkg --table WatrcrsL --where "NVS=3" --json OUT.json
```

A route run takes 10 s on Natural Earth and about 3 minutes on EGM roads (2.3 million
vertices). The raw runs are in `F:/Dev/autoclaw-out/v54a/final/`.
