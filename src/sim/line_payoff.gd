extends RefCounted

## What an open line pays its nation -- V5.4e S3b-1 (docs/design/v5.4e-line-payoff.md
## section 2, the author's option C).
##
## THE MEASURE. A nation's gain from a change of the graph is the rise of the
## output-weighted mean, over its own regions, of ln(raw market potential)
## (Net.raw_potential), read on the graph before the change and after it with ONE set of
## weights, the nation's output shares in the month the section opens. The nation is paid
## LK.LINE_GROWTH_PER_LN points of trend growth a year per unit of that rise, for good, and
## each region is credited LK.LINE_GROWTH_PER_LN x its own rise of ln(raw potential): the
## credits' output-weighted mean, at the opening month's shares, is the nation's payoff, so
## the zero-mean `sited` term (Regions.deviation_by_region, through Projects.sited_pct) gives
## each region its own gain. Later months zero-mean the credits at that month's shares, so
## their mean drifts from the payoff as the shares move: the regions' spread, not the
## national level, which the payoff alone carries.
##
## WHY THESE PROPERTIES HOLD (the spec's list). (1) No line, no relink, nothing written: a
## world without one computes the floats it did. (2) A line that shortens no trip touches no
## row of the table, so every rise is exactly 0.0. (3) The potential is output discounted by
## hours, so hours saved between large markets weigh most. (4) Read only when the graph
## changes (LineLinks.relink_units), section by section. A rise is paid only when it is
## positive: a link slowed or dropped (a mode that lost its speed, a section no longer
## served) withdraws nothing, so both accumulators only grow. (5) A line pays only the
## nations paying for it (the amended rule, Design's ruling on PR #578): the relink names
## the nations whose own register holds a line with a new link (LineLinks.payers), never an
## id; a neighbour's rise is not paid, and a partner's stored cost share counts only once
## card S6 bills it. Two payers in one relink (not possible while only the player builds)
## would each be paid its own rise. (7) The national accumulator is clamped at
## LK.LINE_POTENTIAL_MAX_PCT, and an opening the clamp cuts credits the regions by the same
## fraction, so their mean never exceeds what the nation is paid.
##
## RECORD for V5.4f (QA on #578): a payer is a nation whose lines add a link the old graph
## lacked. Once Lines.served() can turn false, a section unserved then served again re-adds
## its link and is paid a second time; V5.4f's operators owe that case a rule.
##
## ACCUMULATED, NOT DERIVED: the weights are the opening month's, which no load can
## re-read, so the two fields are saved (nation_state.gd says why absent reads right).

const LK = preload("res://src/sim/lines_constants.gd")
const Net = preload("res://src/sim/network.gd")
const Regions = preload("res://src/sim/regions.gd")


## nation id -> its regions' output shares, for the nations `ids` (the payers), read once
## for both sides of a change.
static func shares(state, ids: Array) -> Dictionary:
	var out := {}
	ids = ids.duplicate()
	ids.sort()
	for id in ids:
		var region_list: Array = state.regions.get(id, [])
		if not region_list.is_empty():
			out[id] = Regions.shares_of(state.nations[id], region_list)
	return out


## nation id -> {region id -> ln(raw potential)} on `graph`; a region whose potential is
## not positive (reaches nothing) is left out, so it never enters a rise. `p`: a built
## Net.plan() read in place of the cached table (the what-if's graphs, never installed).
static func read(graph: Dictionary, by_nation: Dictionary, p: Dictionary = {}) -> Dictionary:
	var out := {}
	for id in by_nation:
		var raw: Dictionary = Net.raw_potential(graph, by_nation[id], p)
		var lns := {}
		for region_id in raw:
			if float(raw[region_id]) > 0.0:
				lns[region_id] = log(float(raw[region_id]))
		out[id] = lns
	return out


## Pays each nation its rise from `was` to `now` (two read()s over the same shares).
static func accrue(state, by_nation: Dictionary, was: Dictionary, now: Dictionary) -> void:
	for id in by_nation:
		var ns = state.nations[id]
		var g := gain(by_nation[id], was.get(id, {}), now.get(id, {}))
		var add := float(g["add"])
		if add <= 0.0:
			continue
		var worth := next_worth(ns.line_worth_pct, add)
		# The share of this opening the clamp lets through, 1.0 below it, for both accumulators.
		var through: float = 1.0 if worth == ns.line_worth_pct + add else maxf(worth - ns.line_worth_pct, 0.0) / add
		ns.line_worth_pct = worth
		for region_id in g["rises"]:
			ns.line_gain_by_region[region_id] = float(ns.line_gain_by_region.get(region_id, 0.0)) \
				+ LK.LINE_GROWTH_PER_LN * float(g["rises"][region_id]) * through


## One nation's opening, unclamped, written nowhere (accrue() writes it; the what-if reads
## it): {add: points a year, rises: {region id -> its positive rise of ln(raw potential)}}.
## `weights` its output shares, `before`/`after` its read() rows.
static func gain(weights: Dictionary, before: Dictionary, after: Dictionary) -> Dictionary:
	var weighted := 0.0
	var total := 0.0
	var rises := {}
	for region_id in weights:
		total += float(weights[region_id])
		if not before.has(region_id) or not after.has(region_id):
			continue
		var rise: float = float(after[region_id]) - float(before[region_id])
		if rise > 0.0:
			rises[region_id] = rise
			weighted += float(weights[region_id]) * rise
	if weighted <= 0.0 or total <= 0.0:
		return {"add": 0.0, "rises": {}}
	return {"add": LK.LINE_GROWTH_PER_LN * weighted / total, "rises": rises}


## The nation's accumulated worth after an opening adding `add`, on its clamp (N3).
static func next_worth(worth: float, add: float) -> float:
	return minf(worth + add, LK.LINE_POTENTIAL_MAX_PCT)
