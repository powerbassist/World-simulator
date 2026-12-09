extends RefCounted

## Tuning for src/sim/route_search.gd: the line a player draws finds its way over the 1'
## elevation grid (docs/design/v5.4d-route-drawing.md section 2).
##
## MARKS. V = sourced; P = a proxy for a sourced figure; N = a stand-in with no source,
## which T4's mode table (D3, D4) replaces. Until it lands no N figure may be read as a fact.


## One minute of latitude, in km: the grid's row pitch. A column's width is this times
## cos(latitude), computed per row.
const KM_LAT := 1.852

## The grid's encoding (tools/network_time_probe.py `elevation`): q = round(z / 10 m) + 100,
## clipped to [0, 65534]; 65535 marks open water (sea, lake). V (the bake's own rule).
const Q_STEP_M := 10.0
const WATER := 65535

## The relief classes by the grade of one step, and their multipliers on a mode's price
## per plain km: plain < 2 %, rolling < 5 %, hills < 10 % (docs/design/v5.4c-network-spec.md
## 2.2, the 5.4c pricing rule). A step at or past the last bound, or past the mode's
## maximum grade, is a tunnel. V (5.4c's rule, its anchors cited there). Scalars, not a
## table: the search reads them for every neighbour of every cell it expands.
const GRADE_PLAIN := 0.02
const GRADE_ROLLING := 0.05
const GRADE_HILLS := 0.10
## Indexed by RouteSearch.relief_class(): plain, rolling, hills (a tunnel's is the mode's).
const CLASS_MULTS := [1.0, 1.4, 2.5]
const CLASS_NAMES := ["plain", "rolling", "hills", "tunnel", "water"]
const TUNNEL := 3
const OPEN_WATER := 4

## Open water per km, in plain km: a fixed link the line goes round when it can (spec 2,
## "Water"). P (5.4c's open-water mask; the figure is the spec's, not a source's).
const WATER_MULT := 10.0

## The search's corridor around a stretch: its two points' bounding box plus this share of
## its longer side on every side, never less than CORRIDOR_MIN cells. Q21's probe ran with
## these (tools/route_search_probe.gd); a line forced wider than this by a ridge would need a
## free point, which is the player's tool for steering anyway.
const CORRIDOR_SHARE := 0.5
const CORRIDOR_MIN := 20
## A MASKED leg that finds no route in that corridor is searched once more in a wider one
## (S2b (d)): the way round a third nation can lie past the first box (Strasbourg to Milan
## round Switzerland, Linz to Dresden round Czechia). Unmasked, every cell is passable and the
## first box always answers. RETRY_SHARE: see its measure line.
const CORRIDOR_RETRY_SHARE := 1.5

## A city's search cell (RouteSearch.city_cell): the nearest land cell of its own nation, at
## most this many cells away in rows or columns, when its own cell is not one (S2b (b)).
const CITY_SNAP_CELLS := 30

## A mode's limits, per mode id: `max_grade` (a step steeper than this tunnels) and `tunnel`
## (the tunnel's price per km in plain km). N: stand-ins until T4 (D4 grade, D3 prices).
## `high_speed`'s tunnel is 5.4c's mountain class (x 6, the Lyon-Turin base tunnel at
## EUR 150 M a km against EUR 25 M a plain km, spec 2): P. Its 10 % grade is the probe's,
## not the TSI's, and no mode's figure here has been read from a source.
## A max_grade above GRADE_HILLS reads as GRADE_HILLS: no class exists past hills but the tunnel.
const MODES := {
	"high_speed": {"max_grade": 0.10, "tunnel": 6.0},
	"rail": {"max_grade": 0.10, "tunnel": 6.0},
	"motorway": {"max_grade": 0.10, "tunnel": 6.0},
}
