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

**Parent ruling 2026-11-29: accepted as written.** Roads take two files of one source each,
EGM, and Natural Earth for the five nations EGM's road layer lacks. The Europe-wide OSM extract is not
fetched now: France, Germany and Poland answer the gate, and the Europe extract goes with
V5.4b's import if that import needs it.

| Layer | Source | Why | Its own file in `data/` |
|---|---|---|---|
| Roads | **EuroGlobalMap `RoadL` + `FerryL`**; Natural Earth roads for the five nations EGM's road layer lacks | EGM routes 554 of 640 with a median detour of 1.19. Adding Natural Earth for BLR, TUR, ALB, MNE and BIH brings it to **598 of 640**, counted per edge with each file routed alone, as L2 keeps them (604 if the two were one graph). Kosovo's roads come inside EGM (9 741 km), so NE does not take Kosovo (parent ruling 2026-11-29): it would draw them twice, and the count is 598 either way | EGM roads (EGM licence); NE roads for the five (public domain) |
| Rail | **Natural Earth railroads** | Routes 504 of 640, more than EGM's 433, and is public domain. EGM adds 19 edges NE misses (523 together) | NE rail (public domain); EGM rail only if 5.4c needs those 19 edges |
| Rail speed / electrification | **OpenStreetMap**, as per-edge attributes, not geometry | Measured on FRA, DEU and POL: maxspeed on 84–97 % of running km, and the high-speed lines show. Neither NE nor EGM has a speed. NE's `electric` is unfilled in Europe. EGM's `RRA` is real in DEU and POL but a default in France (L1) | ODbL file, alone (L2, L6) |
| Ports | **Natural Earth ports** | 307 in the roster with a point snapped to the coast within 1 km (341 at 5 km), public domain. EGM has no port layer (only 769 ferry stations) | NE (public domain) |
| Airports | **Natural Earth airports** | 141 in the roster, all 41 nations. EGM has 1 012 airfields but none in 7 nations (incl. TUR, BLR), and its airfields include small fields | NE (public domain) |
| Rivers (drawn) | **Natural Earth 1:10m rivers + lake centrelines** | Public domain, 166 features, 38 of 41 nations; the 3 without (CYP, DNK, MLT) have no river at this scale | NE (public domain) |
| Navigable waterways | **EuroGlobalMap `WatrcrsL` where `NVS = 3`** | The only source that says which water carries boats: 12 322 features in 30 nations, DEU 7 088 km, FRA 6 056, NLD 5 044 | EGM (EGM licence) |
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
- **L5.** Versions are pinned: EGM 2026, Natural Earth v5.1.2, the OSM extract date
  (the shipped rail speed file: Geofabrik's `europe-latest`, replication timestamp
  2026-12-04T21:21:30Z; the three country extracts measured here: 2026-11-27T21:21:21Z). The
  archives are kept in `F:/Dev/autoclaw-out/v54a/` (`egm/`, `ne/`, `osm/`; the NE roads
  file is the main checkout's `sources/`) and the Europe extract in
  `F:/Dev/autoclaw-out/v54b-osm-europe/`, and a text copy of each licence page as read
  (with its URL and date) in its `licences/` (`READ_LOG.txt` lists them), so the terms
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
| Natural Earth ports, airports | same | same | None | same | ports 27/41 (of the 14 without, BIH, MNE and SVN have a coast but no NE port even at 5 km); airports 41/41 |
| Natural Earth rivers + lake centrelines, lakes | same | same | None | same | rivers 38/41 (no CYP, DNK, MLT); lakes 24/41 |
| NE rivers/lakes *Europe supplements* | NE: "public domain", but the CCM source "is available for non-commercial use" (the rivers page) | EC credit optional | n/a | **refused** (L8) | rivers 38/41 |
| EuroGlobalMap 2026 (GeoPackage, 585 393 998 B zip) | EuroGeographics Open Data Licence, https://www.mapsforeurope.org/licence: "any act for any legal purpose, including commercial exploitation" | "within every use": the long statement, or "© EuroGeographics 2026." only where the long one cannot be used; per-agency credits in the Attribution Document (GB is Ordnance Survey OpenData under OGL) | None. But sub-licences may add no condition, so the file stays out of CC-BY-NC (L2) | `LicenseRef-EuroGeographics-OpenData` (new) | Portal lists 40 of our 41; **no Belarus**. Measured per layer: roads lack BLR, TUR, ALB, MNE, BIH (Kosovo's 9 741 km come inside the coverage); rail lacks ALB, CYP, ISL, MLT, MNE and has ~0 in TUR, BIH, BLR; watercourses 41/41 but TUR 85 km |
| OpenStreetMap rail | ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/ §4.4: a Derivative Database that is Publicly Used must be offered under ODbL; https://www.openstreetmap.org/copyright: credit OpenStreetMap and say the data is under ODbL | "© OpenStreetMap contributors" in the credits and on the legend (L3) | The derived **file** is ODbL (L6). The game is a Produced Work (ODbL §4.5(b)) and needs a notice (§4.3). The rest of `data/` is not reached if the file stays alone (L2) | `ODbL-1.0` (new) | Measured on FRA, DEU, POL (below); the Europe extract was not fetched |

The EuroGlobalMap zip carries **no licence file**, only `DOCUMENTS/` (user guide, data
specification, changes) and `METADATA/`. The licence page above is the one its user
guide points to. Its full text as read is in `licences/egm_open_data_licence.txt`.

> **After the L8 geometry swap (2026-12-06):** the region graph has 638 edges (AT34-DE1 and CH05-DE2 are gone: they met across Lake Constance only), so the files carry 552 + 44 = 596 road edges, 502 rail edges and 454 speed rows. The counts below are the record of the 640-edge graph; 5.4c's import rebuilds the files.

## Geometric routing over the 640 edges

**The rule was fixed before the first run** (`tools/network_gate_probe.py` docstring). An
edge is *routed* when all four hold:

1. both regions' `cities[0]` reach the linework within 10 km;
2. a path exists between them;
3. the path's length, snaps included, is at most 2.0 × the edge's km in
   `region_graph.json` (the great-circle between the same two cities);
4. at least 0.8 of that length lies in the edge's own two regions. A third region counts
   only where the straight line between the two cities crosses it too (203 of the 623
   land edges do), and open water counts on a sea edge.

How the graph is built:

- **Not noded.** The probe joins each dangling line end to the nearest vertex of
  another line within a stated tolerance, and prints the component count at 0.5, 2 and
  5 km.
- **Snapping.** A city may start from any vertex within 3 km (its own streets) and from
  the nearest vertex of each further piece of linework within the snap radius. The first
  version let a 20 km radius start from whichever vertex lay toward the other city;
  this rule replaced it before any number here was kept. Code review then found that a
  component already reached within 3 km could still add its nearest vertex beyond 3 km
  as a second start; the fix (pinned by the probe's selftest) cost Natural Earth roads
  21 edges (433 to 412) and EGM rail 2, and moved nothing else past a few sweep cells.
  Every routing number on this page is from the corrected runs.
- **Pass 2 corrections (2026-11-29), and how far each moved its numbers.** Every number
  on this page is from these runs (`final3/`).
  - A closed chain is now split at its farthest vertex before simplifying, so it can
    no longer collapse to one point. **Moved: 0**: no routed union holds a closed chain.
  - Inventory km are now summed within each part of a MultiLineString, never across
    the jump between parts, and a segment goes to the region of its midpoint.
    - **Moved under 0.1 %** for every km on this page: navigable DEU 7 082 to 7 088,
      TUR watercourses 86 to 85, rail and OSM per nation by a few km.
    - **Moved a lot** for Natural Earth's multipart rivers (DEU 5 178 to 3 508 km).
      This page cites their features, nations and regions only, which do not move.
  - The third-region count now covers land edges only: **220 of all 640 edges, or
    203 of the 623 land edges** (the 208 printed earlier was stale).
- **QA corrections (2026-11-29), and how far each moved its numbers.**
  - The recommended road set routes **598**, not 602: 602 is the union with ALL of
    Natural Earth, and four of those edges (ES51–ES52, FRE–FRF, NO09–NO0A, UKM–UKN) are
    NE-only outside the five nations. **Moved: 602 to 598.** The page's count is per
    edge, each file routed alone, because L2 keeps one source per file. Routed as ONE
    graph (EGM plus every NE road line with a vertex in the five), it is 604, land 592
    and sea 12 (`final4/roads_egm_ne5_one_graph.txt`).
  - EGM's road layer covers Kosovo, so the "lacks" list is five nations, not six, and
    NE no longer takes Kosovo (parent ruling 2026-11-29).
    **Moved: 0 edges**: AL01–XK00 and ME00–XK00, the two Kosovo edges only NE routes,
    touch ALB and MNE anyway.
  - A point was located by parity alone and lost a port that sits on the coastline. A
    Point now falls back to the nearest region edge within 1 km. **Moved:** NE ports 234
    to 307 and 26 to 27 nations (ALB gains Durres), NE airports 137 to 141, EGM
    airfields 1 001 to 1 012, EGM ferry stations 579 to 769 (raw runs in `final4/`).
  - OSM's internal edges were counted as "a path exists", not by the four conditions.
    **Moved:** DEU 29 to 28, FRA 23 to 20, POL 35 to 31 for OSM, and NE and EGM likewise;
    the verdict (NE geometry, OSM attributes) does not move.
- **Out of service.** EGM features flagged `EXS` 5 (under construction) or 6 (abandoned)
  are dropped.

**Headline, at 2 km joins** (land of 623, sea of 17):

| Source | Routed of 640 | Land | Sea | Median / p90 detour | Components | Failures, first reason |
|---|---|---|---|---|---|---|
| NE roads | **412** | 409 | 3 | 1.30 / 1.67 | 239 | detour 92, corridor 73, no path 58, no snap 5 |
| NE railroads | **504** | 502 | 2 | 1.28 / 1.56 | 41 | corridor 60, no snap 34, detour 25, no path 17 |
| EGM roads + ferries | **554** | 542 | 12 | 1.19 / 1.31 | 92 | no snap 67, corridor 14, no path 3, detour 2 |
| EGM rail + ferries | **433** | 428 | 5 | 1.28 / 1.60 | 335 | no snap 90, corridor 55, detour 31, no path 31 |
| EGM roads ∪ NE roads, per edge | **602** | 589 | 13 | | | |
| EGM roads + NE roads for the five, as recommended, per edge | **598** | 586 | 12 | | | |
| NE rail ∪ EGM rail, per edge | **523** | 517 | 6 | | | |
| any of the four | **617** | 603 | 14 | | | |

The 23 edges no source routes are concentrated in TUR (9 ends), GRC (7), ALB, MKD, AUT,
HRV and BGR (3 each). They include three Greek sea edges (CY00–EL30, EL30–EL41, EL30–EL42).

**Sensitivity.** No number reads alone. Each threshold is moved with the other three
held, and only the snap radius re-runs the search:

| Source | joins 0.5 / 2 / 5 km | snap 5 / 10 / 20 km | detour 1.5 / 2 / 3 | corridor 0.5 / 0.8 / 0.95 |
|---|---|---|---|---|
| NE roads | 228 / 412 / 481 | 364 / 412 / 415 | 320 / 412 / 452 | 463 / 412 / 367 |
| NE railroads | 502 / 504 / 506 | 501 / 504 / 507 | 420 / 504 / 518 | 551 / 504 / 466 |
| EGM roads | 552 / 554 / – | 553 / 554 / 556 | 546 / 554 / 555 | 564 / 554 / 529 |
| EGM rail | 430 / 433 / – | 431 / 433 / 439 | 364 / 433 / 447 | 478 / 433 / 396 |

Natural Earth roads are **not noded**: 1 632 components at 0.5 km and 239 at 2 km, so the
score moves from 228 to 481 with the join tolerance alone. The other three barely move.
EGM roads are topologically built (`IntercC` nodes) and form one main component of 2.30
million vertices (92 in all, at 2 km joins).

Two samples:

- **FR1–FRB** (Paris to Orléans): 225 km by EGM road and 233 km by NE road, against 203
  great-circle.
- **DE3–DE4** (Berlin to Potsdam, 27 km): 30 km by EGM, 98 km by NE roads (detour 3.6, not routed). That is the
  sparse-NE failure mode.

### What it would add to `data/`

These are the routed paths only (the union, deduplicated), at the roster's 4 decimals.
"Simplified" is Douglas-Peucker at 0.005°, half a screen pixel at max zoom (96 px per
degree), so nothing visible is lost. The committed map holds **50 003 points**
(europe + regions + world, counted by the probe; 37 861 at V3.4).

| Source (2 km joins) | Raw vertices / MB | Simplified vertices (share of the map) | Geometry MB | As GeoJSON MB | Per-edge paths, with repeats, MB |
|---|---|---|---|---|---|
| NE roads | 29 755 / 0.53 | 11 541 (23.1 %) | 0.21 | 0.26 | 0.28 |
| NE railroads | 130 623 / 2.33 | 16 871 (33.7 %) | 0.30 | 0.36 | 0.41 |
| EGM roads | 130 850 / 2.33 | 22 085 (44.2 %) | 0.39 | 0.46 | 0.46 |
| EGM rail | 81 870 / 1.45 | 14 495 (29.0 %) | 0.26 | 0.31 | 0.34 |

The recommended set (EGM roads + NE roads for the five + NE rail) is **under 1.1 MB** as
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
| Rivers | 166 features, 24 339 vertices, 0.43 MB; 38/41 nations, 210/277 regions | 646 features, 0.54 MB, 38/41. **Refused (L8)** | 246 244 features, 4.1 M vertices, 73 MB; 41/41 (TUR 85 km, ALB 17, MNE 3) |
| Navigability | none (`featurecla` River / Lake Centerline only) | none | `NVS`: 3 = 12 322 features, 5 = 160 261, unpopulated = 73 661 |
| Lakes | 170 polygons, 0.31 MB; 24/41 nations | 450 polygons, 0.19 MB. **Refused (L8)** | 98 323 polygons, 3.1 M vertices, 55.75 MB; 39/41 |

**Rivers drawn: Natural Earth. Navigable waterways: EGM `NVS = 3`.** The NVS reading is
inferred from the names, because the data specification's code list could not be
extracted from its PDF:

- **Coded 3:** Wisla, Dunav/Donau/Duna/Dunarea, Rhein, Elbe, Odra, Nemunas, Weser,
  Nistru and Prut. That reads as navigable.
- **Coded 5:** the Loire, Ebro, Tajo, Duero, Inn and Marne. That reads as non-navigable.

The per-nation totals match the real inland networks:

| Nation | EGM navigable km | Real network (approx.) |
|---|---|---|
| DEU | 7 088 | ~7 300 km of federal waterways |
| FRA | 6 056 | ~6 700 km on VNF's network |
| NLD | 5 044 | ~6 200 |

Two flaws to carry into 5.4c:

- **The Rhône is coded 5**, although it carries barges to Lyon.
- **Ukraine's watercourses are almost all unpopulated** (6 359 features), so the Dnipro
  carries no navigable code.

5.4c should keep an authored override list for those two. EGM also flags
`HYP` 2 (intermittent) on 6 118 features.

## Ports and airports

- **Ports.** A port sits on the coastline, where a region's simplified ring can pass
  inland of it, so a point outside every region goes to the nearest region edge within
  1 km (`--coast-km`, lines and polygons never). NE then has **307 points in 27 nations**
  (341 at 5 km, where a port near a border could go to the wrong nation). Of the 14
  without, 11 are landlocked; **BIH, MNE and SVN have a coast but no NE port** even at
  5 km (no Koper, no Bar), so 5.4c authors them. Neither
  source has **inland** ports, so Duisburg or Vienna's river port, where the existing
  `river_flood` and freight would sit, has to be authored or derived from the navigable
  layer.
- **Airports.** NE has 141 points in all 41 nations (143 at 5 km). EGM has 1 012 in 34 nations, none in ALB, BGR, BIH, BLR, MKD, MNE or TUR.

## G2 — the drawn cost

Measured on 2026-11-29, re-run after pass 2. The probe ran alone, windowed, with no other
Godot running (AGENTS "One Godot at a time"), using a no-focus `override.cfg` with the
Dummy audio driver and an isolated user dir. Raw output is in `final3/g2_probe.txt` and
`final3/g2_baseline.txt`.

**Verdict: the network costs nothing the run can resolve.** G2 stays well under its 2.0 ms
gate.

| Open strips, 2 280 of 2 280 lines meshed | Network off, ms | Network on, ms | On − off |
|---|---|---|---|
| N max zoom, run 1 / run 2 | 2.43 / 2.85 | 2.05 / 2.69 | −0.38 / −0.16 |
| N opening fit, run 1 / run 2 | 3.73 / 3.48 | 3.55 / 3.55 | −0.18 / +0.07 |
| N PAN max zoom, run 1 / run 2 | 11.82 / 11.97 | 12.80 / 12.42 | +0.98 / +0.45 |
| N PAN opening fit, run 1 / run 2 | 22.00 / 21.58 | 20.65 / 22.59 | −1.35 / +1.01 |

How to read it:

- **The layer is drawn whole.** All 2 280 lines and 50 497 points are meshed (the probe
  prints both counts). Network on adds one draw call and 96 434 primitives: two triangles
  per segment, 50 497 − 2 280 segments.
- **Every on − off delta lies inside the run's own spread.** The two network-off samples
  of one row differ by 0.42 ms at rest (max zoom) and 0.42 ms while panning; two
  network-on samples of the same pan row differ by 1.94 ms.
- **The base.** The G2 rows of the same build read 1440 max_zoom 2.21 ms against no map
  1.50 ms, so **the map costs 0.71 ms**.
- **With the network.** The worst at-rest delta (+0.07 ms, at the opening fit) leaves G2
  near 0.8 ms against its 2.0 gate.
- **Why it is cheap.** One mesh built once and moved by its transform (V4.10c's lever)
  does not re-record on a pan.

**How far pass 2 moved G2.** The first run meshed the layer with the map's ring builder,
which closes every line into a loop and skips a line under three points: it drew 2 073 of
2 291 lines, each with a chord back to its start. The probe now builds open strips of its
own (`_open_line_mesh`), so every line is drawn and none is closed. Moved: primitives
100 800 to 96 434, the map's own cost 0.68 to 0.71 ms (base-run noise), the worst at-rest
network delta +0.50 to +0.07 ms. The verdict does not move.

The first run, kept for the comparison (`final/g2_probe.txt`):

| Ring mesh, 2 073 of 2 291 lines meshed, each closed by a chord | Network off, ms | Network on, ms | On − off |
|---|---|---|---|
| N max zoom, run 1 / run 2 | 2.54 / 2.90 | 2.70 / 2.03 | +0.16 / −0.87 |
| N opening fit, run 1 / run 2 | 4.24 / 3.43 | 4.33 / 3.93 | +0.09 / +0.50 |
| N PAN max zoom, run 1 / run 2 | 14.25 / 12.42 | 12.10 / 11.67 | −2.15 / −0.75 |
| N PAN opening fit, run 1 / run 2 | 23.83 / 22.64 | 21.55 / 23.58 | −2.28 / +0.94 |

The test file is `F:/Dev/autoclaw-out/v54a/final3/g2_network.geojson`: the three routed
unions above (EGM roads + NE rail + NE roads, join 2.0 km), simplified, **2 280 polylines
and 50 497 points**, 218 of them two-point lines. That is an upper bound on what 5.4b would
draw for roads and rail. It is drawn as ONE line mesh built once, V4.10c's pattern
(`map_line.gdshader` over an open-strip mesh), injected from the probe side. The rows are
"N max", "N fit", "N PAN max" and "N PAN fit", each network-off against network-on, each
pair twice (run 1, run 2) so the run's spread prints beside the delta.

```bash
PROBE_ONLY=N APPDATA="$(mktemp -d)" godot --path . --script res://tools/frame_probe.gd -- --network=F:/Dev/autoclaw-out/v54a/final3/g2_network.geojson
PROBE_ONLY="1440 max" APPDATA="$(mktemp -d)" godot --path . --script res://tools/frame_probe.gd
```

Put a no-focus `override.cfg` beside `project.godot` for both runs (the one
`tools/screenshot_all.py` writes), then delete it.

## OpenStreetMap rail (France, Germany, Poland)

The author approved three Geofabrik country extracts on 2026-11-28, from
`https://download.geofabrik.de/europe/<name>-latest.osm.pbf`:

| Extract | Bytes |
|---|---|
| france | 5 124 374 929 |
| germany | 4 892 491 733 |
| poland | 2 123 963 462 |

Each was checked against Geofabrik's `.md5`. All three carry replication timestamp
**2026-11-27T21:21:21Z** (L5).

The filter is `tools/osm_rail_extract.py`, built on pyosmium 4.3.2 (BSD-2-Clause), which
is installed on the dev machine only, never in the repo or the game. It keeps
`railway=rail` ways. The **running lines** are those with no `service` tag; sidings,
yards, spurs and crossovers carry one. One extract takes about a minute.

**OSM km are track-km.** OSM maps each track of a multi-track line as its own way, while
Natural Earth and EGM draw one line per route. So OSM's km run well above the real route
lengths (approx. DEU 33 000, FRA 28 000, POL 19 000), and its shares are weighted toward
the multi-track main lines. Km are counted inside each nation's regions.

**Connectivity: OSM routes one edge fewer than Natural Earth in each nation.** On the
edges internal to the three nations, under the page's four conditions, Natural Earth routes DED–DEE, FRB–FRD, PL61–PL92 and
PL81–PL84 where OSM does not, and OSM routes PL22–PL72 where Natural Earth does not. Each
of these misses is the corridor test, at 0.59 to 0.80 (DED–DEE 0.797), not a missing line;
FRD–FRH fails every source on detour (2.4). OSM has a path on every edge but one. The one edge both miss for want of a line, FRL–FRM (Provence to Corsica),
only EGM's ferry line carries.

| | DEU | FRA | POL |
|---|---|---|---|
| OSM running lines, track-km | 57 445 | 48 145 | 28 612 |
| Natural Earth rail, km | 31 780 | 22 133 | 24 429 |
| EGM rail, km | 31 798 | 28 740 | 17 363 |
| Internal edges routed: OSM / NE / EGM | 28 / 29 / 29 of 29 | 20 / 21 / 21 of 24 | 31 / 32 / 32 of 35 |
| Internal edges with a path: OSM / NE / EGM | 29 / 29 / 29 | 23 / 23 / 24 | 35 / 35 / 35 |
| Median detour: OSM / NE / EGM | 1.23 / 1.26 / 1.20 | 1.23 / 1.25 / 1.23 | 1.24 / 1.20 / 1.23 |
| Routed union simplified (vertices; GeoJSON MB) | 1 363; 0.03 | 1 236; 0.02 | 882; 0.02 |

**Attributes: what OSM alone brings.**

| | DEU | FRA | POL |
|---|---|---|---|
| OSM running km with `maxspeed` | 83.7 % | 94.2 % | 97.4 % |
| OSM running km with `electrified` | 99.7 % | 99.1 % | 99.5 % |
| OSM running km under a contact line | 65.6 % | 70.5 % | 70.7 % |
| OSM track-km at ≥ 250 km/h | 2 135 | 4 735 | 0 (251 at 200–250) |
| OSM track-km tagged `highspeed=yes` | 5 747 | 5 233 | 646 |
| EGM `RRA` electrified (codes 1, 3, read as electrified by inference, as for `NVS`), share of km | 57 % | 100 %: **every French feature** coded electrified, non-TEN, mixed use, a default fill | 61 % |
| Natural Earth `electric` | 0 km | 0 km | 11 km |

Reading:

- **Line speed is OSM's alone.** It is tagged on 84–97 % of running km, and the LGV and
  Neubaustrecken network shows at ≥ 250 km/h. That is what 5.4c's travel times (the TGV
  Paris–Lyon check) need.
- **Electrification is in OSM everywhere.** It is in EGM only where the national agency
  filled it: not in France. Natural Earth has it nowhere in Europe.
- **EGM's other rail fields** (`TEN`, `TUC`) carry the same per-agency default in France.

**Verdict.** Natural Earth stays the rail geometry (L1). OpenStreetMap becomes the
**attribute** source for 5.4c, as one ODbL file of per-edge attributes:

- **Contents:** the speed band and the electrified share, keyed by the edge's two region
  ids.
- **How it is made:** derived from OSM alone by a committed tool (L2, L6), never merged
  with EGM-derived data.
- **Credits:** "© OpenStreetMap contributors" in the game's credits and on the legend
  (L3).
- **Size:** the file is tiny, a few numbers per edge.

Building it for all 41 nations needs the Europe extract. Per the parent ruling of
2026-11-29, it goes with V5.4b's import if that import needs it, and its name and size go
to the author before any fetch. This block fetched only the three countries.

## The import (V5.4b)

`tools/network_import.py` writes the ruled layers into `data/network/` (2026-12-05).
Nothing draws or reads them yet. It routes with this page's own probe, so the counts are
the ones above, and `tests/test_network_data.gd` pins them. Two builds in separate
processes gave the same bytes. The routed geometry is simplified at 0.005°; a point file
is not simplified. Each file's header names its source, licence and the SHA-256 of its
input.

| File | Source | Features | Points | Bytes | Carries |
|---|---|---|---|---|---|
| `roads_egm.geojson` | EGM `RoadL` + `FerryL` | 863 lines | 22 085 | 474 348 | 554 edges, each with its km by the line |
| `roads_ne.geojson` | NE roads | 62 lines | 1 931 | 40 788 | 44 edges with an end in the five that EGM does not route |
| `rail_ne.geojson` | NE railroads | 796 lines | 16 871 | 376 004 | 504 edges |
| `rivers_ne.geojson` | NE rivers + lake centrelines, EGM widths (below) | 482 river stretches | 12 470 | 282 293 | name, `width_m`, `reach` |
| `rivers_egm_poly.geojson` | EGM `WatrcrsA` (below) | 490 polygons | 19 111 | 408 585 | `reach`, `lod`, `w_p10_m` |
| `rivers_osm_poly.geojson` | OSM river surfaces where EGM has none (below) | 171 polygons | 7 907 | 166 060 | `reach`, `lod`, `w_p10_m` |
| `lakes_ne.geojson` | NE lakes | 170 lakes | 9 280 | 181 593 | name |
| `waterways_egm.geojson` | EGM `WatrcrsL`, `NVS=3`, plus the Rhône (V5.4c) | 3 616 lines | 17 177 | 607 545 | from 12 416 source features |
| `waterways_ne.geojson` | NE rivers, the Dnipro (V5.4c) | 2 lines | 366 | 7 148 | km per region |
| `ports_ne.geojson` | NE ports | 307 | 307 | 39 468 | name, region |
| `airports_ne.geojson` | NE airports | 141 | 141 | 21 106 | name, type, region |
| `rail_speed_osm.json` | OSM (Europe extract) | 456 edges | | 55 036 | km, speed-band shares, electrified share |

**2.81 MB in all.** Road edges: 554 + 44 = **598 of 640**, as recommended above. An edge
is in one road file only.

- **The speed file** comes from Geofabrik's `europe-latest` extract (the author's go,
  2026-12-05; 35 657 953 657 B, one `--osm ALL,...` spec). It names all 41 nations, tries
  the 640 edges of the region graph over OSM's running lines and gives **456** a row. The
  three-country build's 86 rows are all there (28, 20 and 31 inside DEU, FRA and POL), 85
  of them unchanged; FRC–FRK has less unknown speed (0.024 to 0.017).
- **Where it has no row.** None touches Albania (Natural Earth routes its two internal
  edges, OSM does not), Cyprus, Iceland or Malta. Natural Earth routes 65 edges that have
  no speed row, and 17 rows are on edges NE does not route: 5.4c needs a rule for a rail
  edge without a speed. Two sea edges have one, FR1–UKI and DK01–SE22.
- **Unknown speed** (no readable `maxspeed`, or a segment the join added) is 12.0 % of the
  routed km, highest in Turkey (68 % of the km inside it), Ukraine (56 %) and Belarus
  (40 %); 13 rows are 90 % unknown or more.
- **G2 must be run again when the layers are drawn.** The run above drew 50 497 points.
  Roads and rail are 40 887, but rivers, lakes and navigable water add 37 752.
- **Ferries are not tagged** apart from roads in `roads_egm` and `roads_ne`, or from rail
  in `rail_ne`. The drawing step needs a tag if a ferry is to look different.
- Left as this page left them: the ports Natural Earth lacks (BIH, MNE, SVN) and inland
  ports, the Monaco port filed in a French region.
- **The V5.4c import (2026-12-06)** rebuilt every file on the EGM region geometry (the
  files had been routed on the GISCO one) and added what the spec's 1.3 and 3 ask:
  - Rail rows by time, and 817 express rows, in `rail_speed_osm.json` (below).
  - `region_graph.json` has a third edge kind, `fixed`, for the Øresund bridge, the Great Belt
    link and the Channel Tunnel: 621 land, 14 sea, 3 fixed.
  - `rivers_ne.geojson` and `waterways_egm.geojson` carry `km_by_region`: the km of
    drawn river (210 regions) and of navigable water (139) in each region, by segment
    midpoint, so the game reads a table, not the linework.
  - **The Rhône override**: its French features (`NAMN1` "Le Rhône", `ICC` FR) read as navigable
    although EGM codes 94 of them 5, which adds 94 source features. **The Dnipro** comes from
    Natural Earth instead: EGM names none of Ukraine's large watercourses (its features are
    `UNK`, `NVS` unset), so `waterways_ne.geojson` (its own file, L2) carries NE's two Dnipro
    lines, the ones `rivers_ne.geojson` draws, with their own `km_by_region`.
  - The rebuild moved a few edges with the geometry: the EGM roads stay at 552 (596 with
    NE's 44), NE rail goes 502 to 504 (BG32–RO22 and RS12–RS21 swapped for CZ07–SK03, NL22–NL33
    and TR3–TR5, and DE4–PL43 kept), the speed file's corridor rows 454 to 451, ports 307 to 325
    and airports 141 to 142 (the regions' outlines moved the coast).
  - **Two real routes the 0.8 corridor cutoff dropped, kept by name.** UA12–UA65 reads 0.74 to
    0.78 on NE rail and both road layers, DE4–PL43 0.73 to 0.79 on NE rail and OSM, with detours
    of 1.1 to 1.3: the cutoff flips on the region outlines. `CORRIDOR_KEEP` in the gate probe
    admits the two (corridor at least 0.7, detour bound intact). A global 0.73 would admit 55 more
    layer rows (18 NE rail, 15 NE roads, 5 EGM roads, 17 OSM), so the pair is named instead.
    UA12–UA65's speed row stays out: its OSM path reads 0.53, and main's row was all unknown speed.
  - **The speed file now holds 528 edge rows and 817 express rows.** An edge's row is the
    time-routed one where it prices faster than what the edge had (its OSM row, else Natural
    Earth's km at the nations' profile): 37 of the 45 edges only Natural Earth priced would
    have come out slower re-routed, and keep their Natural Earth price. An express row has
    `"express": true` and joins two principal cities two or three edges apart.
- **The credits ship with the game now.** Exported builds did not carry `ATTRIBUTION.md`,
  so the credits screen showed its two-line fallback; the export preset includes it and
  the export audit fails without it.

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
python -E -P tools/osm_rail_extract.py france-latest.osm.pbf rail_fra.geojson --json rail_fra_stats.json
python tools/network_gate_probe.py route rail_fra.geojson --join-km 2.0 --json route_fra.json
```

`osm_rail_extract.py` runs with `-E -P` rather than `-I`, because pyosmium sits in the
user site, which `-I` hides. Run it from a directory outside the download folder.

A route run takes 10 s on Natural Earth and about 3 minutes on EGM roads (2.3 million
vertices). The raw runs are in `F:/Dev/autoclaw-out/v54a/final3/`.

## River widths and surfaces (rivers to scale, 2026-12-07)

`tools/river_polygons.py` (after `network_import.py build`) writes what
[[v5.4b-legend-c]] section 5 asks for, one source per file except the lines:

- **Widths on the lines.** Each stretch of a Natural Earth river takes the EuroGlobalMap
  `WatrcrsL` line running along it within 1.5 km that bears its name (a canal never counts as
  named), else the nearest: the midpoint of `WD7` and `WD8`, or the one bound, or nothing where
  that line codes none. A stretch under 10 km between stretches with no width loses its own, and
  so does a width under 20 m meeting one over 100 m on the same river. The lines are split
  where the width or an EGM polygon changes, so `rivers_ne.geojson` carries EGM data and EGM's
  licence, and no OSM data. The `km_by_region` table is taken from the unsplit lines.
- **Inside an EGM polygon** a line carries the wider of its own width and the polygon's
  `w_p10_m` (Design's ruling at the gate, 2026-12-07): EGM's top line class is open ("125 m and
  more"), so the Rhine's lines read 242 to 310 m there, and the lower Danube and Dnipro, whose
  lines have none, 268 to 841 m. A run in a polygon under 3 km that does not make up a whole
  line part keeps its own, so a tributary's mouth does not take the main river's width.
- **Left without a width: 24 397 of 50 779 km (48 %)**, 36 of 130 named rivers wholly. Where EGM
  codes none or has no coverage: the Dnipro (1 458 of 1 635 km), the rivers of Turkey, the Donets, the Desna, the Prut, the Mures, the Olt, the Swedish rivers,
  the Daugava and Dniester in part, the Shannon.
- **Surfaces.** EGM `WatrcrsA` gives 490 polygons; OpenStreetMap (`water=river`, `riverbank`,
  from the Europe extract of 2026-12-04, `tools/osm_river_extract.py`) gives 171 where EGM has
  no water. A polygon is kept if it is at least 217 m wide (the map's 0.75 px floor at zoom 32),
  and `w_p10_m` is the width a tenth of its water is narrower than: counted by bank length, side
  creeks put the lower Danube under 50 m. Levels 1 and 2 hold the polygons 1 737 m and 579 m
  wide, simplified to half a pixel.
- Nothing draws the polygons yet. G2 must be run again when they are. Lines are not split at OSM
  polygons, so the draw has to work out that hand-over itself.

## River class per crossing (V5.4d T3, D6)

`tools/river_crossings.py` (`selftest`, `build`, `check`; stdlib; no new source) writes
`data/network/river_crossings.geojson` from `rivers_ne`, `waterways_egm`, `waterways_ne`, `lakes_ne` and
the two surface files, for the route search to price a bridge by class (4 plain km for a navigable
river, 1 for another one, per the route-drawing spec).

- **One LineString per stretch** of crossable water: `id` (`r0001`...), `class` (`navigable` or
  `other`), `src` (`ne`: a `rivers_ne` stretch; `egm`: a `waterways_egm` line with no river line
  beside it, a canal or a river Natural Earth lacks, always `navigable`), and `name`, `width_m`,
  `reach` only where `rivers_ne` has them. No width is carried along a river or invented.
- **Navigable = on a waterway row**: a stretch with a `waterways_egm` line running along it (the
  join of the width card: within 1.5 km, bearings within 0.7 cosine), or a river `waterways_ne` names
  (the Dnipro). A run under 10 km between two runs of the other class takes theirs (the weave of two
  scales), so a canal beside a river does not flicker it.
- **One river is one crossing.** A waterway beside a river line is not written again (a path would
  pay two bridges); the build asserts every km in is a km out, in a lake or beside a river line.
- **Open water** is `lakes_ne`: a stretch whose middle lies in a lake polygon is left out (the
  search's mask prices it), counted in the header's `km.lake`.
- **Surfaces** are not copied: the header's `reach_class` maps each `rivers_egm_poly` `reach` to its
  class (navigable if a waterway line or a navigable stretch has a middle inside the polygon, else
  `other`); the OSM reaches are in `river_crossings_osm.json` (ODbL, a file of its own).
- A crossing is where a step's segment meets a stretch's polyline. The stretches are lines of
  the source's own vertices (4 decimals); an 8-connected rasterisation of them lets a diagonal step
  through unpriced, so a search that rasterises should test the segment, not the cell.
