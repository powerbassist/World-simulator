extends RefCounted

## What a built line does to the network -- V5.4e S3a (the parent's rulings, 2026-12-11;
## docs/design/v5.4c-network-spec.md section 6, docs/design/v5.4d-route-drawing.md Q15).
##
## THE LINK MODEL. Along a run of a line's sections that run (done and Lines.served), each
## pair of stops (i, j) is one link between their regions' principal cities, the graph's
## nodes, of hours = the road access from the principal city to stop i + the line's time
## from i to j (its sections' own km at the mode's `speed_kmh`, data/network/modes.json) +
## NK.RAIL_STOP_H for each stop called between + the access from stop j to its principal
## city; an access is great-circle km x NK.DETOUR at NK.ROAD_KMH, nothing at a principal
## city (diplomacy_travel.gd's access leg). A pair inside one region links nothing. The
## links join the graph as cost rows beside the content's `express`, and the shortest path
## takes the minimum against what exists: a section opened next to an open one speeds the
## far pair with no rule of its own, and a line slower than today's trip changes nothing.
## The stop dwell applies to every mode, the motorway included, as ruled.
##
## STATE, NEVER CONTENT. The links are derived from the register (`unit_programmes`) on
## every read, never saved: no SAVE_VERSION bump. With no link the state's graph IS the
## loader's (the same instance, so a world with no line reads exactly as before); with one,
## a new dictionary that shares the content's arrays and adds `lines`. Never written into
## the loader's graph, which a new game re-reads.

const LK = preload("res://src/sim/lines_constants.gd")
const NK = preload("res://src/sim/network_constants.gd")
const Lines = preload("res://src/sim/lines.gd")
const Net = preload("res://src/sim/network.gd")
const Travel = preload("res://src/sim/diplomacy_travel.gd")
const LinePayoff = preload("res://src/sim/line_payoff.gd")


## Every running line's links, [region a, region b, hours], the fastest per region pair,
## sorted so the graph reads the same whatever the register's order. `extra`: nation id ->
## programmes read as if in its register (S3b-2's drawn line, never written into it).
## `places`: city id -> _place(), a memo a caller keeps across calls (the what-if's openings).
## `register` false reads `extra` alone (the what-if's copy of the register as it was).
static func links(state, loader, extra: Dictionary = {}, places: Dictionary = {}, register := true) -> Array:
	var best := {}
	var ids: Array = state.nations.keys()
	ids.sort()
	for id in ids:
		for p in _lines_of(state, id, extra, register):
			_links_of(state, loader, p, best, places)
	var keys: Array = best.keys()
	keys.sort()
	var out: Array = []
	for key in keys:
		out.append(best[key])
	return out


## The state's graph: the loader's when no line runs, else a copy with the links.
static func graph_for(state, loader) -> Dictionary:
	return graph_of(loader, links(state, loader))


## The graph a set of links() rows makes: the loader's when there is none.
static func graph_of(loader, rows: Array) -> Dictionary:
	if rows.is_empty():
		return loader.region_graph
	var g: Dictionary = loader.region_graph.duplicate()  # shallow: content shared, never written
	g["lines"] = rows
	return g


## The month's re-read, WorldMonth's Units step, whole: a new link installs the new graph
## with its table (Net.extend). Nothing when nothing changed.
static func relink(state, loader, then: Callable = Callable()) -> void:
	for unit in relink_units(state, loader, then):
		(unit as Callable).call()


## The same re-read as units the month runs one at a time, a frame apart when the clock
## runs in real time (src/ui/month_runner.gd): one Dijkstra row each, ~10-15 ms, then the
## install, which swaps the table and the graph together. Rows are built over the new graph
## into a plan nothing reads until then: a reader between two units (none runs inside a
## step) would see the old graph whole. [] when nothing changed; the read of the links
## themselves is this call, a few ms.
## `then` runs in the last unit, after the payoff is accrued: the caller's follow-up
## (WorldMonth passes Projects.refresh), so the install stays the step's last unit.
static func relink_units(state, loader, then: Callable = Callable()) -> Array:
	var rows := links(state, loader)
	if rows == state.region_graph.get("lines", []):
		return []
	var g := graph_of(loader, rows)
	# S3b-1: what the nations reach before the change, read first, so a table not yet
	# cached is built for the old graph and the plan below can extend it. In the game the
	# month's Access step has already cached it (accessibility on this graph), so this is a
	# lookup; only a harness relinking a cold state pays the whole build here, in one call.
	var by_nation := LinePayoff.shares(state, payers(state, loader, rows, state.region_graph.get("lines", [])))
	var was := LinePayoff.read(state.region_graph, by_nation)
	var p := Net.plan(state.region_graph, g)
	var units: Array = []
	for region_id in p["todo"]:
		units.append(func() -> void: Net.build_row(g, p, String(region_id)))
	units.append(func() -> void:
		Net.install(g, p)
		state.region_graph = g
		# Paid in the month the section opens; WorldMonth's `then` is Projects.refresh(), so
		# the economy reads it from the next month, a finished work's lag.
		LinePayoff.accrue(state, by_nation, was, LinePayoff.read(g, by_nation))
		if then.is_valid():
			then.call())
	return units


## S3b-1, rule 5 as amended (Design, PR #578): the nations that pay for a change of the
## links from `old` rows to `rows`, read from the register (and `extra`, links()'): each
## whose own lines make a link `rows` holds and `old` did not. Today the bill is the
## builder's alone (Lines' header: a partner's cost share is stored, billed only from card
## S6), so the builder is the payer.
static func payers(state, loader, rows: Array, old: Array, extra: Dictionary = {}, places: Dictionary = {},
		register := true) -> Array:
	var out: Array = []
	var ids: Array = state.nations.keys()
	ids.sort()
	for id in ids:
		var best := {}
		for p in _lines_of(state, id, extra, register):
			_links_of(state, loader, p, best, places)
		for row in best.values():
			if rows.has(row) and not old.has(row):
				out.append(id)
				break
	return out


## Nation `id`'s lines: its register's (unless `register` is false), then `extra`'s.
static func _lines_of(state, id, extra: Dictionary, register := true) -> Array:
	var out: Array = []
	for p in state.nations[id].unit_programmes if register else []:
		if Lines.is_line(p):
			out.append(p)
	out.append_array(extra.get(id, []))
	return out


static func _links_of(state, loader, p: Dictionary, best: Dictionary, places_of: Dictionary = {}) -> void:
	var sections: Array = p.get("sections", [])
	# A saved line in a mode this build's modes.json lost links nothing, loudly (#570 pass 2).
	var speed := float(loader.line_modes.get(String(p["type"]), {}).get("speed_kmh", 0.0))
	if speed <= 0.0:
		push_error("line_links: line '%s' is in mode '%s', which has no speed: it links nothing" % [p.get("id", ""), p["type"]])
		return
	var i := 0
	while i < sections.size():
		var j := i
		while j < sections.size() and _runs(state, p, j):
			j += 1
		# Sections i..j-1 run: stops i..j (section k joins stop k and stop k + 1). Each
		# stop's place is found once: a scan of every city, ~3 ms a stop (#570 pass 2).
		var places: Array = []
		if j > i:
			for k in range(i, j + 1):
				var city := _stop(sections, k)
				if not places_of.has(city):
					places_of[city] = _place(loader, city)
				places.append(places_of[city])
		for a in range(i, j):
			var from: Dictionary = places[a - i]
			var line_h := 0.0
			for b in range(a + 1, j + 1):
				line_h += _km(sections[b - 1]) / speed
				var to: Dictionary = places[b - i]
				if from.is_empty() or to.is_empty() or from["region"] == to["region"]:
					continue
				var h: float = float(from["access"]) + line_h + NK.RAIL_STOP_H * (b - a - 1) + float(to["access"])
				var ends := [String(from["region"]), String(to["region"])]
				ends.sort()
				var key := "%s|%s" % ends
				if not best.has(key) or h < float(best[key][2]):
					best[key] = [ends[0], ends[1], h]
		i = j + 1


static func _runs(state, p: Dictionary, k: int) -> bool:
	return String(p["sections"][k].get("state", "")) == LK.SECTION_DONE and Lines.served(state, p, k)


## Stop k's city id: section k's start, or the last section's end.
static func _stop(sections: Array, k: int) -> String:
	return String(sections[k]["from"]) if k < sections.size() else String(sections[k - 1]["to"])


## Summed in key order: a loaded register reads its keys sorted (the save sorts them), the
## live one in the pricing's order, and the link must be the same float either way.
static func _km(section: Dictionary) -> float:
	var keys: Array = (section.get("km", {}) as Dictionary).keys()
	keys.sort()
	var km := 0.0
	for c in keys:
		km += float(section["km"][c])
	return km


## {region, access hours} of a stop's city, over every nation's regions (a line may cross
## into its partner); {} for a city no region holds, which then links nothing.
static func _place(loader, city_id: String) -> Dictionary:
	for nation_id in loader.regions:
		for r in loader.regions[nation_id]:
			for c in r.cities:
				if c.id == city_id:
					var km := Travel.haversine_km(c.lonlat, r.cities[0].lonlat)
					return {"region": String(r.id), "access": km * NK.DETOUR / NK.ROAD_KMH}
	return {}
