extends RefCounted

## Tuning for src/sim/network.gd. See docs/network-model.md.
##
## ONE SWEPT CONSTANT AND ONE DERIVED LENGTH, which is one more than
## src/sim/region_constants.gd ships and one fewer than the row implied. The graph
## itself carries no constant at all: adjacency is derived from the polygons,
## distance is great-circle, the endowment is measured, and the sea-link count is
## the number of components adjacency leaves. What is genuinely a free parameter is
## how hard a region's position is allowed to move its growth, and that is
## NETWORK_BETA alone. V5.4c adds the mode paces below: measured or cited figures
## (docs/design/v5.4c-network-spec.md 1.1), none swept against an outcome.


## How far a region's growth deviates, in points per year, per unit of
## `specialisation * ln(accessibility)`. The session's only tuned constant.
##
## MULTIPLIED BY SPECIALISATION RATHER THAN STANDING ALONE, and that is the model
## rather than a coefficient: a region that makes what everyone else makes has no
## reason to care how far the market is, and one that makes something nobody near it
## makes has every reason. So the two terms are a product and the sweep sees one
## number -- V1.6e's refusal of a second authored strength, applied to a pair of
## measured quantities instead of to a pair of dials.
##
## BAND, two clauses, fixed before the sweep (docs/network-model.md section 6):
##   (i)  READABLE. Over 60 months the largest mover's share of national output must
##        move at least 0.1 percentage point -- one digit of src/ui/region_panel.gd's
##        own "%.1f%%", V2.6a's clause (i) on the output partition instead of the
##        population one.
##   (ii) BOUNDED. Over 168 months no region's share of national OUTPUT may drift
##        past region_constants.SHARE_DRIFT_MAX, and no region's share of national
##        POPULATION past the 0.0164 ceiling migration_constants.MIGRATION_RATE is
##        measured against -- because the network term moves output per head, which
##        is half of the Harris-Todaro pull, so it moves people too.
##
## MEASURED, at Task 8, on those clauses -- and the sweep has ONE edge, which is
## the session's central finding about the model:
##
##   beta  move@60(pp)  diff@60(pp)  out-drift  pop-drift   verdicts
##   0.00      0.093        0.000      0.0026     0.0160   (i)-- (ii)OK
##   2.00      0.079        0.020      0.0022     0.0160   (i)-- (ii)OK
##   4.00      0.090        0.040      0.0025     0.0160   (i)-- (ii)OK
##   5.00      0.095        0.050      0.0027     0.0160   (i)-- (ii)OK
##   5.50      0.097        0.055      0.0027     0.0160   (i)-- (ii)OK
##   6.00      0.100        0.060      0.0028     0.0160   (i)-- (ii)OK
##   6.50      0.103        0.065      0.0029     0.0160   (i)-- (ii)OK
##   7.00      0.105        0.070      0.0030     0.0160   (i)-- (ii)OK
##   8.00      0.111        0.080      0.0031     0.0160   (i)-- (ii)OK
##  10.00      0.121        0.100      0.0034     0.0160   (i)OK (ii)OK
##
## move@60 is the largest mover's total output-share move over 60 months (clause
## (i) as written); diff@60 is the same month's largest move against the inert
## channel's own run -- the fingerprint the term itself leaves. Clause (ii) NEVER
## BINDS: at beta 10 the worst output drift is 0.0034 against a SHARE_DRIFT_MAX of
## 0.15 (44x slack, the guard rail's own "a France that is one region" is nowhere
## in reach), and the population drift is PINNED by natural change at 0.0160
## against the 0.0164 ceiling -- the drift MIGRATION_RATE already owns, unmoved by
## the term at any candidate. The emulation is validated at the inert row: its
## pop-drift reads 0.01600 against V2.6c's real-harness 0.01599 at the same rate.
##
## THE MIDPOINT RULE HAD NO INTERVAL TO TAKE A MIDPOINT OF. docs/decision-log.md's
## V1.5d rule assumes two crossings; the measured band is [crossing, infinity) --
## widening the grid moves no upper edge, which is V1.5a's "a band an observable
## cannot reach is a bound and not a selector", recorded rather than tuned
## against. So the crossing ships, and the DIFFERENTIAL one rather than the total:
## the total is confounded by the mix term's own 0.093 pp baseline (V2.5's
## divergence -- a content accident that could drift either way), where the
## fingerprint is the channel's own and EXACTLY LINEAR in beta at 0.010 pp per
## unit across the whole grid, so its crossing at 10.0 is grid-independent --
## V1.5b's refinement diagnostic passed by construction. Both readings of clause
## (i) hold here (0.121 total, 0.100 differential), and the value is interior to
## the swept range on the total reading besides.
const NETWORK_BETA := 10.0


## The decay length of the market-potential sum, in HOURS of travel -- V5.4c
## (docs/design/v5.4c-network-spec.md 1.4). It replaced DECAY_KM (2924.9 endowment-
## adjusted km) when an edge's cost became the hours of its best mode.
##
## DERIVED, NOT SWEPT, by docs/network-model.md section 6's own rule: the mean
## shortest cost at the hop row nearest the continental component's mean
## eccentricity. The component is the largest one over the land edges, the three
## fixed links counted as land and the ferries left out: 260 of 277 regions, mean
## eccentricity 18.91 hops, so the 19-hop row (558 pairs). Measured on the committed
## data (`python tools/network_time_probe.py decay`, 2026-12-06, after the import):
## 34.11 hours, about 2 509 km-equivalent, near the 2 925 the 112-region graph gave,
## so the index still reads about a continent. A re-import moves it; the probe
## prints it.
const DECAY_H := 34.11


## The km-equivalent's pace: the 638 edges' great-circle km over their network hours,
## a ratio of sums (same probe, same day). The distance table holds hours x V_REF,
## so industry's relocation read keeps reading kilometres from the ONE table; in the
## index V_REF cancels, since the decay is DECAY_H x V_REF in the same unit.
const V_REF := 73.57


## An edge's hours, by mode (spec 1.1). Each is a property of a mode, not of a
## nation; src/sim/network_time.gd applies them once, at load.
const ROAD_KMH := 95.0
## A train's MEAN RUNNING speed on a stretch of each line-speed band, not the line's
## maximum. Keys are rail_speed_osm.json's band names; the order is the sum's order.
const RAIL_BAND_KMH := {
	"0-100": 70.0, "100-160": 115.0, "160-200": 160.0, "200-250": 200.0, ">=250": 250.0,
}
## One call at the far principal city, charged once per rail edge or express row.
const RAIL_STOP_H := 0.10
const FERRY_KMH := 30.0
## Check-in, boarding, unloading.
const FERRY_FIXED_H := 2.0
## EGM roads' median detour over great-circle (docs/network-data-gate.md): a
## ferry's sailing and an edge no mode carries are priced over it, never free.
const DETOUR := 1.19
## A bridge or tunnel with no road km in the data: rail km at road pace plus this.
const FIXED_LINK_H := 0.5

## The most edges the gap rule may price before the load errors (#537 pass 2). A header
## edge keyed in the other order, or missing, prices silently at the gap rule; 8 of the
## 638 edges fall to it at the V5.4c import, so twice that is a data fault, not a road
## the data lacks.
const GAP_EDGES_MAX := 16
