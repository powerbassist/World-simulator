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
## credits' output-weighted mean is the nation's payoff, so the zero-mean `sited` term
## (Regions.deviation_by_region, through Projects.sited_pct) gives each region its own gain
## and the national sum stays the nation's.
##
## WHY THESE PROPERTIES HOLD (the spec's list). (1) No line, no relink, nothing written: a
## world without one computes the floats it did. (2) A line that shortens no trip touches no
## row of the table, so every rise is exactly 0.0. (3) The potential is output discounted by
## hours, so hours saved between large markets weigh most. (4) Read only when the graph
## changes (LineLinks.relink_units), section by section; distances only shrink, so no rise
## is negative. (5) Every nation is read, whoever built the line, and no id is named.
## (7) The national accumulator is clamped at LK.LINE_POTENTIAL_MAX_PCT.
##
## ACCUMULATED, NOT DERIVED: the weights are the opening month's, which no load can
## re-read, so the two fields are saved (nation_state.gd says why absent reads right).

const LK = preload("res://src/sim/lines_constants.gd")
const Net = preload("res://src/sim/network.gd")
const Regions = preload("res://src/sim/regions.gd")


## nation id -> its regions' output shares, read once for both sides of a change.
static func shares(state) -> Dictionary:
	var out := {}
	var ids: Array = state.nations.keys()
	ids.sort()
	for id in ids:
		var region_list: Array = state.regions.get(id, [])
		if not region_list.is_empty():
			out[id] = Regions.shares_of(state.nations[id], region_list)
	return out


## nation id -> {region id -> ln(raw potential)} on `graph`; a region whose potential is
## not positive (reaches nothing) is left out, so it never enters a rise.
static func read(graph: Dictionary, by_nation: Dictionary) -> Dictionary:
	var out := {}
	for id in by_nation:
		var raw: Dictionary = Net.raw_potential(graph, by_nation[id])
		var lns := {}
		for region_id in raw:
			if float(raw[region_id]) > 0.0:
				lns[region_id] = log(float(raw[region_id]))
		out[id] = lns
	return out


## Pays each nation its rise from `was` to `now` (two read()s over the same shares).
static func accrue(state, by_nation: Dictionary, was: Dictionary, now: Dictionary) -> void:
	for id in by_nation:
		var weights: Dictionary = by_nation[id]
		var before: Dictionary = was.get(id, {})
		var after: Dictionary = now.get(id, {})
		var ns = state.nations[id]
		var weighted := 0.0
		var total := 0.0
		for region_id in weights:
			total += float(weights[region_id])
			if not before.has(region_id) or not after.has(region_id):
				continue
			var rise: float = float(after[region_id]) - float(before[region_id])
			if rise == 0.0:
				continue
			weighted += float(weights[region_id]) * rise
			ns.line_gain_by_region[region_id] = float(ns.line_gain_by_region.get(region_id, 0.0)) + LK.LINE_GROWTH_PER_LN * rise
		if weighted == 0.0 or total <= 0.0:
			continue
		ns.line_worth_pct = clampf(ns.line_worth_pct + LK.LINE_GROWTH_PER_LN * weighted / total,
			0.0, LK.LINE_POTENTIAL_MAX_PCT)
