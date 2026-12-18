extends RefCounted

## The spine LIST -- V3.4. V2.7 modelled a transport graph and V3.3 grew it to 463
## edges; one straight city-to-city line per edge. V5.4b stopped DRAWING them: the
## map shows the real linework of data/network/ (src/ui/map_net.gd). What stays is
## the list itself, because the convoys of src/ui/map_flows.gd ride it -- a flow
## between two regions is still a movement between their principal cities.
##
## ANCHORED ON cities[0], NOT ON THE LARGEST SHARE. src/sim/campaign.gd picks a
## principal city by max share, which is the right rule for a campaign stop; the
## importer's build_region_graph() wrote each edge's kilometres between the two
## regions' cities[0] in the authored descending order. A convoy has to end where
## the number was measured, or its length disagrees with the distance the sim
## discounts accessibility by and nothing would say so.
##
## Knows no projection: nothing here reaches for one.

## The spine list, built once from content that never mutates.
##
## Returns lon/lat, not screen points: the cull happens in degrees against the
## view rect BEFORE anything is transformed, which is docs/map-platform-model.md
## §7's gate for this block in its own words. A list of screen points would have
## to be rebuilt on every pan.
static func spines(loader) -> Array:
	var out: Array = []
	if loader == null:
		return out

	var anchor := {}   ## region id -> Vector2 lon/lat
	var owner := {}    ## region id -> nation id
	var nation_ids: Array = loader.regions.keys()
	nation_ids.sort()
	for nation_id in nation_ids:
		for region in loader.regions[nation_id]:
			if region.cities.is_empty():
				continue
			anchor[String(region.id)] = region.cities[0].lonlat
			owner[String(region.id)] = String(nation_id)

	for edge in loader.region_graph.get("edges", []):
		var a_id := String(edge[0])
		var b_id := String(edge[1])
		if not anchor.has(a_id) or not anchor.has(b_id):
			# Not silently skipped: tests/test_map_network.gd asserts the count
			# against the edge count, so a region that loses its cities turns
			# the suite red rather than the map quiet.
			continue
		var a: Vector2 = anchor[a_id]
		var b: Vector2 = anchor[b_id]
		out.append({
			"a": a,
			"b": b,
			"kind": String(edge[3]),
			"region_a": a_id,
			"region_b": b_id,
			"nation_a": owner[a_id],
			"nation_b": owner[b_id],
			"km": float(edge[2]),
			"box": Rect2(a, Vector2.ZERO).expand(b),
		})
	return out
