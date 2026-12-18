extends RefCounted

## travel_days()'s geography, moved out of diplomacy.gd verbatim at V5.1-0a so
## that file could take its month in units without growing past its size
## baseline (V5.0c's diplomacy_verbs.gd precedent). Pure reads of the loader; no
## state, and no sim module preloaded beyond the constants.

const DK = preload("res://src/sim/diplomacy_constants.gd")
const Capital = preload("res://src/core/capital.gd")
const Region = preload("res://src/core/region.gd")
## V5.4c: the network's hours. Both leaves -- network.gd preloads only its constants --
## so campaign.gd can read this file and stay a leaf in the sense its test checks.
const Net = preload("res://src/sim/network.gd")
const NK = preload("res://src/sim/network_constants.gd")


## Diplomacy.travel_days()'s body, moved here at V5.1-0d so diplomacy.gd could take
## the embassy register without growing past its size baseline. The contract is
## that function's comment; the pricing is days_for_hours(city_hours()), capital to
## capital.
static func days(loader, graph: Dictionary, from_id: String, to_id: String) -> int:
	var from_city = Capital.city(loader, from_id)
	var to_city = Capital.city(loader, to_id)
	if from_city == null or to_city == null:
		capital_lonlat(loader, from_id)  # each missing capital reports its own error
		capital_lonlat(loader, to_id)
		return DK.TRAVEL_DAYS_MAX
	return days_for_hours(city_hours(loader, graph, from_id, from_city, to_id, to_city))


## RULE A (V5.4c spec 1.6, the parent's ruling, 2026-12-06): a journey takes
## TRAVEL_H_PER_DAY hours of travel a day over the network, clamped as before. It
## replaced 280 km a day of great-circle: the network the player builds shortens the
## president's trips. The president does not fly -- air is not a mode, and a flight
## would make every trip one day and the diary's scarcity nothing. GATED by
## tools/day_probe.gd D2: an unplaceable share under 25 % re-opens the call.
static func days_for_hours(hours: float) -> int:
	if hours == INF:
		return DK.TRAVEL_DAYS_MAX  # no route is never free (TRAVEL_DAYS_MAX's rule)
	return clampi(int(ceil(hours / DK.TRAVEL_H_PER_DAY)), DK.TRAVEL_DAYS_MIN, DK.TRAVEL_DAYS_MAX)


## Best hours from one city to another: the access leg from each city to its region's
## principal city (the graph's node, `cities[0]`) at road pace over the median detour,
## and the network's shortest hours between the two regions. INF where no route joins
## them -- the one INF that is content, priced at TRAVEL_DAYS_MAX without a word. A
## graph that is empty or unpriced, or a city in no region, is a load fault rather
## than geography: it errors loudly before reading as INF, or every partner would sit
## TRAVEL_DAYS_MAX days away in silence (#537 pass 2). `graph` is the state's
## (state.region_graph): the built lines shorten the trip (V5.4e S3a), and every reader of
## the network passing the same graph keeps its one cached table (network.gd).
static func city_hours(loader, graph: Dictionary, from_nation: String, from_city, to_nation: String, to_city) -> float:
	if (graph.get("edges", []) as Array).is_empty() or not graph.has("hours"):
		push_error("travel: the region graph is not loaded or not priced; every trip reads %d days" % DK.TRAVEL_DAYS_MAX)
		return INF
	var from_region = _region_or_error(loader, from_nation, from_city)
	var to_region = _region_or_error(loader, to_nation, to_city)
	if from_region == null or to_region == null:
		return INF
	var network := Net.hours_between(graph, String(from_region.id), String(to_region.id))
	return _leg(from_region, from_city) + network + _leg(to_region, to_city)


static func _region_or_error(loader, nation_id: String, city):
	var region = Region.region_of_city(loader.regions.get(nation_id, []), String(city.id))
	if region == null:
		push_error("travel: city '%s' of nation '%s' lies in no region" % [city.id, nation_id])
	return region


static func _leg(region, city) -> float:
	return haversine_km(city.lonlat, region.cities[0].lonlat) * NK.DETOUR / NK.ROAD_KMH


## A nation's capital as a lon/lat, or null -- src/core/capital.gd's rule, the one
## the map draws (G1: this used an exact name match, so MDA and MLT priced at the
## ceiling). Variant rather than Vector2 because null is the not-found answer, and
## it now means a nation with no city at all, which still errors loudly.
static func capital_lonlat(loader, nation_id: String) -> Variant:
	var at: Variant = Capital.lonlat(loader, nation_id)
	if at == null:
		push_error("diplomacy: nation '%s' has no city to read a capital from" % nation_id)
	return at


## Great-circle distance in kilometres. Half the haversine, on a mean-earth
## radius; it prices only the short access legs, rounded into whole days.
static func haversine_km(a: Vector2, b: Vector2) -> float:
	const EARTH_RADIUS_KM := 6371.0
	var lon1 := deg_to_rad(a.x)
	var lat1 := deg_to_rad(a.y)
	var lon2 := deg_to_rad(b.x)
	var lat2 := deg_to_rad(b.y)
	var dlat := lat2 - lat1
	var dlon := lon2 - lon1
	var h := sin(dlat * 0.5) * sin(dlat * 0.5) \
		+ cos(lat1) * cos(lat2) * sin(dlon * 0.5) * sin(dlon * 0.5)
	return 2.0 * EARTH_RADIUS_KM * asin(minf(1.0, sqrt(h)))
