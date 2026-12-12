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

## The modes a line is built in. Their figures (price, tunnel, bridges, grade) are
## data/network/modes.json's, read by NetworkLoader.load_modes, which refuses a file missing
## one of these; a mode not listed here has no price and is refused (the canal is out, Q1).
const MODES := ["high_speed", "rail", "motorway"]

## A bridge site's classes (T3's river class); each is priced in plain km by the mode's
## `bridge_<class>` cell.
const BRIDGE_CLASSES := ["navigable", "other"]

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

## V5.4e S3b-1 (docs/design/v5.4e-line-payoff.md section 2): what an open line pays its
## nation, points of trend growth a year per unit rise of the nation's output-weighted mean
## of ln(raw market potential) (src/sim/line_payoff.gd). N2, derived from N1 by
## tools/line_effect_probe.gd --payoff: Bordeaux-Toulouse at high speed, drawn alone, pays
## +0.06 pp a year per 10 bn of its quote. AN UNSOURCED STAND-IN: the studies (spec section
## 1) give a once-only gain 4 to 40 times smaller, where this adds to growth for good. A
## game-scale figure, like the national works' own ladder it was pinned on, and the author's
## to accept. Measured 2026-12-12: that line's quote is 5.76 bn and its rise 0.001359, so
## 0.006 x 5.76 / 0.001359 = 25.4.
const LINE_GROWTH_PER_LN := 25.4
## N3: the bound on a nation's accumulated line payoff, points a year: the national works'
## own (projects_constants.PROJECT_POTENTIAL_MAX_PCT). A guard rail on an accumulator, never
## a selector. Not far off for a small neighbour: one London-Birmingham line pays Ireland
## 0.31 (measured 2026-12-12), so a few such lines abroad could reach it.
const LINE_POTENTIAL_MAX_PCT := 1.0
