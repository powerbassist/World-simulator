extends RefCounted

## Tuning for src/sim/lines.gd: a line the player draws, as one row of the construction
## register (docs/design/v5.4d-route-drawing.md section 5, docs/design/v5.4d-words.md
## section 5).
##
## MARKS. V = sourced; P = a proxy for a sourced figure; N = a stand-in with no source.
## T4's mode table (D3, D4) replaces the mode figures; until it lands no N figure may be
## read as a fact.

## A register row that is a line carries `kind` = KIND_LINE. Absent (every row before
## V5.4d) it is a unit programme: no save bump.
const KIND_LINE := "line"

## A section's state. Planned is the quote's (before the vote); the vote makes every
## section building; a section is done when its own works end.
const SECTION_PLANNED := "planned"
const SECTION_BUILDING := "building"
const SECTION_DONE := "done"

## The note a section's opening writes (WorldMonth's report key "units").
const NOTE_SECTION_OPENED := "section_opened"

## The budget line a line's capital is billed to, and the portfolio whose minister sets
## its overrun odds.
const BUDGET_LINE := "infrastructure"

## A mode's price per plain km, M EUR. `high_speed` is the ECA's figure (special report
## 19/2018, EUR 25 M a km): P, a mean over lines, read as a plain km. `rail` and
## `motorway` carry the same figure: N, until T4 sources them. A mode not listed here has
## no price and is refused (the canal is out, Q1).
const MODES := {
	"high_speed": {"eur_m_per_km": 25.0, "tunnel": 6.0},
	"rail": {"eur_m_per_km": 25.0, "tunnel": 6.0},
	"motorway": {"eur_m_per_km": 25.0, "tunnel": 6.0},
}

## TEMPORARY COPY of src/sim/route_constants.gd (#547, not on main when S2 branched):
## CLASS_MULTS (plain, rolling, hills) and WATER_MULT, docs/design/v5.4c-network-spec.md
## 2.2. Whichever of #547 and S2 merges second preloads route_constants.gd and deletes
## these, so the search and the price read one table.
const CLASS_MULTS := {"plain": 1.0, "rolling": 1.4, "hills": 2.5}
const WATER_MULT := 10.0

## A bridge site, in plain km, by T3's river class: 5.4c's 4 for a navigable waterway, 1
## for any other drawn river. N (5.4c: no anchor).
const BRIDGE_PLAIN_KM := {"navigable": 4.0, "other": 1.0}

## Words 5.3: a section's build time in months after the vote is the longest of the
## floor, the open line's time and its longest tunnel's time.
## The tunnel's pace, km a year: 5.4c, calibrated on the Lyon-Turin base tunnel. P.
const TUNNEL_KM_A_YEAR := 7.8
## The open line's pace, km a year, the same for the three modes; by the author's pick A
## (words 5.4) it counts the km from the line's start to the section's far stop. N
## (stand-in 3, accepted 2026-12-07).
const OPEN_KM_A_YEAR := 60.0
## The shortest build of a section, months. N (stand-in 4, accepted 2026-12-07: the
## register's quickest unit, a secondary school).
const SECTION_FLOOR_MONTHS := 30

## A line's overrun, as a catalogue row's `overrun_odds` and `overrun_share`: the
## register's own stand-ins for its largest unit (data/units/hospital.json, 0.3 and 0.3).
## N.
const LINE_OVERRUN_ODDS := 0.3
const LINE_OVERRUN_SHARE := 0.3

## How far off a whole number a float quotient may land and still be read as whole
## (unit_overrun.gd's WHOLE, for the months a pace gives).
const WHOLE := 1e-9

## How far, km, a section's tunnel or water km may sit from its items' km summed and still
## agree: the search adds the same steps twice in two orders (km by class, km by run), so
## only a float's last bits may differ. A metre is far above that and far below any item.
const KM_AGREE := 0.001
