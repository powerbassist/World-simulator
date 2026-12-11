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


## Every running line's links, [region a, region b, hours], the fastest per region pair,
## sorted so the graph reads the same whatever the register's order.
static func links(state, loader) -> Array:
	var best := {}
	var ids: Array = state.nations.keys()
	ids.sort()
	for id in ids:
		for p in state.nations[id].unit_programmes:
			if Lines.is_line(p):
				_links_of(state, loader, p, best)
	var keys: Array = best.keys()
	keys.sort()
	var out: Array = []
	for key in keys:
		out.append(best[key])
	return out


## The state's graph: the loader's when no line runs, else a copy with the links.
static func graph_for(state, loader) -> Dictionary:
	var rows := links(state, loader)
	if rows.is_empty():
		return loader.region_graph
	var g: Dictionary = loader.region_graph.duplicate()  # shallow: content shared, never written
	g["lines"] = rows
	return g


## The month's re-read, WorldMonth's Units step: a new link installs the new graph and
## hands the network its table by the decrease-only update (Net.extend), so the month a
## section opens pays a few table passes, not a rebuild. Nothing when nothing changed.
static func relink(state, loader) -> void:
	var rows := links(state, loader)
	if rows == state.region_graph.get("lines", []):
		return
	var g := graph_for(state, loader)
	Net.extend(state.region_graph, g)
	state.region_graph = g


static func _links_of(state, loader, p: Dictionary, best: Dictionary) -> void:
	var sections: Array = p.get("sections", [])
	var speed := float(loader.line_modes[String(p["type"])]["speed_kmh"])
	var i := 0
	while i < sections.size():
		var j := i
		while j < sections.size() and _runs(state, p, j):
			j += 1
		# Sections i..j-1 run: stops i..j (section k joins stop k and stop k + 1).
		for a in range(i, j):
			var from := _place(loader, _stop(sections, a))
			var line_h := 0.0
			for b in range(a + 1, j + 1):
				line_h += _km(sections[b - 1]) / speed
				var to := _place(loader, _stop(sections, b))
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


static func _km(section: Dictionary) -> float:
	var km := 0.0
	for c in section.get("km", {}):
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
