extends RefCounted

## An edge's hours by its best mode -- V5.4c (docs/design/v5.4c-network-spec.md 1.1).
##
## Pure arithmetic over content, run ONCE at load by src/core/loaders/network_loader.gd:
## the result is content too, so the graph keeps one compact key of hours beside its
## edges and none of data/network/'s rows. The graph is value-compared by the network
## caches, hashed by industry every month and deep-copied by every projection, so the
## speed rows inside it would be paid for in all three places. The rule lives here and
## not in the loader because 5.4d re-prices an edge a built line changes with the same
## rule, from state.
##
## The reference is tools/network_time_probe.py's World.edge_hours() and rail_hours();
## tests/test_network.gd pins pair times and the index against it.

const K = preload("res://src/sim/network_constants.gd")


## {"hours": [h per edge, aligned with `edges`], "express": [[a, b, h], ...], "gaps": the
## count of edges no data priced, which fell to the gap rule (the loader checks it)}.
##
## `edges` is region_graph's [[a, b, great-circle km, kind]]; `region_nation` region id ->
## nation id; `road_egm`, `road_ne`, `rail_ne` "a-b" -> routed km; `rows` the
## rail_speed_osm.json rows ({a, b, km, speed, express?}) in file order.
static func price(edges: Array, region_nation: Dictionary, road_egm: Dictionary,
		road_ne: Dictionary, rail_ne: Dictionary, rows: Array) -> Dictionary:
	var osm: Dictionary = {}
	for row in rows:
		osm[_key(String(row["a"]), String(row["b"]))] = row
	var profiles := _nation_profiles(rows, region_nation)
	var hours: Array = []
	var gaps := 0
	for edge in edges:
		var h := measured_hours(String(edge[0]), String(edge[1]), float(edge[2]), String(edge[3]),
			region_nation, profiles, road_egm, road_ne, rail_ne, osm)
		if h == INF:
			gaps += 1
			h = gap_hours(float(edge[2]))
		hours.append(h)
	var express: Array = []
	for row in rows:
		if not bool(row.get("express", false)):
			continue
		var a := String(row["a"])
		var b := String(row["b"])
		express.append([a, b, rail_hours(a, b, region_nation, profiles, rail_ne, osm)])
	return {"hours": hours, "express": express, "gaps": gaps}


## The road exists in the world when the data does not carry it: priced at road pace
## over the median detour, never dropped (a gap must not cut Greece off).
static func gap_hours(km_gc: float) -> float:
	return km_gc * K.DETOUR / K.ROAD_KMH


## The best of road and rail on one edge, with the sea and fixed-link rules: INF where no
## data prices the edge, which price() then sends to gap_hours().
static func measured_hours(a: String, b: String, km_gc: float, kind: String, region_nation: Dictionary,
		profiles: Dictionary, road_egm: Dictionary, road_ne: Dictionary, rail_ne: Dictionary,
		osm: Dictionary) -> float:
	var key := _key(a, b)
	if kind == "sea":
		return km_gc * K.DETOUR / K.FERRY_KMH + K.FERRY_FIXED_H
	var road := INF
	if road_egm.has(key):
		road = float(road_egm[key]) / K.ROAD_KMH
	elif road_ne.has(key):
		road = float(road_ne[key]) / K.ROAD_KMH
	# A bridge or tunnel carries cars at land pace; the data says which edge is one
	# (region_graph's `fixed` kind), the code names no crossing.
	if kind == "fixed" and road == INF:
		var km := km_gc
		if osm.has(key):
			km = float(osm[key]["km"])
		elif rail_ne.has(key):
			km = float(rail_ne[key])
		road = km / K.ROAD_KMH + K.FIXED_LINK_H
	return minf(road, rail_hours(a, b, region_nation, profiles, rail_ne, osm))


## Rail hours on an edge or express row, INF where no rail is known. The OSM row's km
## wins over Natural Earth's (its shares were measured along it); unknown-speed km take
## the two nations' own known-band profile, never a fixed band.
static func rail_hours(a: String, b: String, region_nation: Dictionary, profiles: Dictionary,
		rail_ne: Dictionary, osm: Dictionary) -> float:
	var key := _key(a, b)
	var profile = _profile_for(a, b, region_nation, profiles)
	if osm.has(key):
		var row: Dictionary = osm[key]
		var speed: Dictionary = row["speed"]
		var unknown := float(speed.get("none", 0.0))
		var known: Dictionary = {}
		for band in speed.keys():
			if String(band) != "none":
				known[band] = float(speed[band])
		var prof: Dictionary = profile if profile != null else known
		if prof.is_empty():
			return INF  # all-unknown km with no profile: no speed known, never a free edge
		return _band_hours(known, unknown, prof) * float(row["km"]) + K.RAIL_STOP_H
	if rail_ne.has(key):
		if profile == null:
			return INF
		return _band_hours({}, 1.0, profile) * float(rail_ne[key]) + K.RAIL_STOP_H
	return INF


## Hours per km: sum over the bands of (known share + unknown x profile share) / speed.
static func _band_hours(known: Dictionary, unknown: float, profile: Dictionary) -> float:
	var t := 0.0
	for band in K.RAIL_BAND_KMH.keys():
		var share := float(known.get(band, 0.0)) + unknown * float(profile.get(band, 0.0))
		t += share / float(K.RAIL_BAND_KMH[band])
	return t


## Nation id -> km-weighted band shares of every edge row touching it, unknown excluded.
## Express rows are left out: a line between distant cities is not an edge's own mix.
static func _nation_profiles(rows: Array, region_nation: Dictionary) -> Dictionary:
	var acc: Dictionary = {}
	for row in rows:
		if bool(row.get("express", false)):
			continue
		for region_id in [String(row["a"]), String(row["b"])]:
			var nation := String(region_nation.get(region_id, ""))
			if nation == "":
				continue  # a region in no nation has no profile to feed (#537 pass 2)
			if not acc.has(nation):
				acc[nation] = {}
			var d: Dictionary = acc[nation]
			var speed: Dictionary = row["speed"]
			for band in speed.keys():
				if String(band) != "none":
					d[band] = float(d.get(band, 0.0)) + float(speed[band]) * float(row["km"]) * 0.5
	var out: Dictionary = {}
	for nation in acc.keys():
		var d: Dictionary = acc[nation]
		var total := 0.0
		for band in d.keys():
			total += float(d[band])
		if total <= 0.0:
			continue
		var norm: Dictionary = {}
		for band in d.keys():
			norm[band] = float(d[band]) / total
		out[nation] = norm
	return out


## The mean of the two ends' nation profiles (one where only one is known), or null.
static func _profile_for(a: String, b: String, region_nation: Dictionary, profiles: Dictionary) -> Variant:
	var found: Array = []
	for region_id in [a, b]:
		if not region_nation.has(region_id):
			continue
		var p = profiles.get(String(region_nation[region_id]))
		if p != null:
			found.append(p)
	if found.is_empty():
		return null
	var out: Dictionary = {}
	for p in found:
		for band in (p as Dictionary).keys():
			out[band] = float(out.get(band, 0.0)) + float(p[band]) / float(found.size())
	return out


static func _key(a: String, b: String) -> String:
	return a + "-" + b
