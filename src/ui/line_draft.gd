extends RefCounted

## V5.4d card I2: the line the player is drawing, before it is a bill row. Points in order
## (cities and free points), one route search per stretch between two of them, and the row
## Lines reads (src/sim/lines.gd), its sections cut at the stops.
##
## ONE SEARCH PER STRETCH, CACHED. The search's result gives km, items and regions for the
## whole path it ran, not per leg, so a section can only be summed from single stretches;
## and a point added or dragged then re-traces its own stretches alone. The queue runs in
## step()'s budget (about 8 ms a frame, the parent's ruling, flow B): a stretch the draft
## no longer holds is dropped by the next start (the latest drag wins).
##
## Writes no game state: the row is tabled by the caller through FinanceBill.

const ElevationLoader = preload("res://src/core/loaders/elevation_loader.gd")
const Region = preload("res://src/core/region.gd")
const RouteSearch = preload("res://src/sim/route_search.gd")
const Lines = preload("res://src/sim/lines.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")

const ELEVATION := "res://data/network/elevation_1m.%s"
const REGIONS := "res://data/network/regions_1m.%s"

## Undo steps kept; older ones are dropped.
const UNDO_MAX := 50

## The grid's cells and which of them are which region's: read once a session, on first use.
static var _grid_cache: Dictionary = {}

var mode := "high_speed"
## {lonlat: Vector2, city: String ("" = free), stop: bool, region: String}
var points: Array = []
## The line as the pointer would make it (the next click, or a point being dragged), traced
## after the draft's own stretches; [] = none. Set through look().
var preview: Array = []
## Counts every change of the line itself (points, mode, a stretch of it traced): the sheet
## and the map redraw on it.
var revision := 0
## Counts the pointer's own changes: the map and the tag redraw, the sheet does not.
var looked := 0

var _loader
var _state
var _search: RouteSearch
var _rings := {}
## Each city's snapped cell (RouteSearch.city_cell scans up to 61 x 61 cells): once per city,
## never per slice, since _key() asks it of every stretch at every step().
var _city_cells := {}
var _region_nation := {}
var _cache := {}
var _undo: Array = []
var _running: Array = []  # [key, handle] of the stretch being traced


static func load_grid(errors: Array[String]) -> Dictionary:
	if not _grid_cache.is_empty():
		return _grid_cache
	var grid := ElevationLoader.load_grid(ELEVATION % "png", ELEVATION % "json", errors)
	var regions := ElevationLoader.load_grid(REGIONS % "png", REGIONS % "json", errors)
	if grid.is_empty() or regions.is_empty():
		return {}
	grid["region"] = regions["q"]
	grid["region_ids"] = regions["region_ids"]
	_grid_cache = grid
	return _grid_cache


func _init(loader, state, grid: Dictionary) -> void:
	_loader = loader
	_state = state
	_search = RouteSearch.new(grid)
	# Home regions only: the search then masks every other nation's ground, and hashes and
	# boxes a short list at each start.
	for region in _loader.regions.get(_state.player_nation_id, []):
		_rings[String(region.id)] = _loader.region_rings.get(String(region.id), [])
		_region_nation[String(region.id)] = String(_state.player_nation_id)


func state():
	return _state


func ns():
	return _state.player()


## Whether a point may stand there. Home nation only until card S6 asks the partner (the
## parent's ruling, 2026-12-09): the one place to lift then.
func allows(lonlat: Vector2) -> bool:
	return region_of(lonlat) != ""


func region_of(lonlat: Vector2) -> String:
	return Region.region_at_lonlat(_rings, lonlat.x, lonlat.y)


func city(city_id: String):
	return Region.find_city(_loader.regions.get(_state.player_nation_id, []), city_id)


## The region that owns the city, "" for none of the nation's. Not the ring test: a coastal
## city can stand just outside its region's simplified ring.
func region_of_city(city_id: String) -> String:
	for region in _loader.regions.get(_state.player_nation_id, []):
		if Region.find_city([region], city_id) != null:
			return String(region.id)
	return ""


## The point a click would make: {} where none may stand. A city's own position wins over
## the pointer's.
func point_at(lonlat: Vector2, city_id := "") -> Dictionary:
	if city_id != "":
		var c = city(city_id)
		if c == null:
			return {}
		return {"lonlat": c.lonlat, "city": city_id, "stop": true, "region": region_of_city(city_id)}
	if not allows(lonlat):
		return {}
	return {"lonlat": lonlat, "city": "", "stop": false, "region": region_of(lonlat)}


## A line starts in a city; a city already on it is not a target (words section 2).
func add_city(city_id: String) -> bool:
	return _add(point_at(Vector2.ZERO, city_id))


func add_point(lonlat: Vector2) -> bool:
	return not points.is_empty() and _add(point_at(lonlat))


func index_of_city(city_id: String) -> int:
	for i in points.size():
		if city_id != "" and points[i]["city"] == city_id:
			return i
	return -1


## Point `i` as a drag to there would leave it, {} where it may not go: the start stays a
## city, a city already on the line is not a target, and a passed city stays passed.
func moved(i: int, lonlat: Vector2, city_id := "") -> Dictionary:
	var p := point_at(lonlat, city_id)
	if p.is_empty() or (i == 0 and city_id == "") or (index_of_city(city_id) >= 0 and index_of_city(city_id) != i):
		return {}
	if i > 0 and city_id != "" and points[i]["city"] != "":
		p["stop"] = points[i]["stop"]
	return p


func move(i: int, lonlat: Vector2, city_id := "") -> bool:
	var p := moved(i, lonlat, city_id)
	if p.is_empty():
		return false
	remember()
	points[i] = p
	_prune()
	return true


## Removing the start makes the next city the start and drops the free points before it.
func remove(i: int) -> void:
	remember()
	points.remove_at(i)
	while not points.is_empty() and points[0]["city"] == "":
		points.remove_at(0)
	if not points.is_empty():
		points[0] = points[0].duplicate()
		points[0]["stop"] = true
	_prune()


func set_stop(i: int, stop: bool) -> void:
	if i <= 0 or i >= points.size() or points[i]["city"] == "" or points[i]["stop"] == stop:
		return
	remember()
	points[i] = points[i].duplicate()
	points[i]["stop"] = stop


func remember() -> void:
	_undo.append(points.duplicate())
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	revision += 1


func undo() -> void:
	if not _undo.is_empty():
		points = _undo.pop_back()
		_prune()
		revision += 1


func set_mode(id: String) -> void:
	mode = id
	preview = []
	_prune()
	revision += 1


## Sets the pointer's line, dropping the last one's own stretches: a pointer that wanders
## must not keep every path it passed over.
func look(through: Array) -> void:
	if through == preview:
		return
	preview = through
	_prune()
	looked += 1


## Drops the traced paths neither the line nor the pointer's line holds: each is a deep copy
## of thousands of cells.
func _prune() -> void:
	var kept := {}
	for list in [points, preview]:
		for i in range(1, list.size()):
			var key := _key(list[i - 1], list[i])
			if _cache.has(key):
				kept[key] = _cache[key]
	_cache = kept


# --- the search ----------------------------------------------------------------

## Runs the stretches still to trace for `budget_usec`; true once none is left.
func step(budget_usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	while true:
		var next := _next_missing()
		if next.is_empty():
			_running = []
			return true
		var left := budget_usec - (Time.get_ticks_usec() - t0)
		if left <= 0:
			return false
		if _running.is_empty() or _running[0] != next["key"]:
			_running = [next["key"], _search.start({"points": [next["a"], next["b"]], "mode": Lines.search_mode(_loader, mode),
				"home": _state.player_nation_id, "region_nation": _region_nation})]
			continue
		if _search.step(_running[1], left):
			_cache[_running[0]] = _search.result(_running[1]).duplicate(true)
			if next["own"]:
				revision += 1
			else:
				looked += 1
			_running = []
	return true


## Whether a stretch of the draft itself is still to trace (the pointer's is not the
## draft's: its own line says "Tracing…").
func tracing() -> bool:
	for i in range(1, points.size()):
		if stretch(i - 1, i).is_empty():
			return true
	return false


## The search's result between points i and j, {} while it is not traced.
func stretch(i: int, j: int) -> Dictionary:
	return result_between(points[i], points[j])


func result_between(a: Dictionary, b: Dictionary) -> Dictionary:
	return _cache.get(_key(a, b), {})


## The first stretch with no route, -1 when every traced one has one.
func failed_stretch() -> int:
	for i in range(1, points.size()):
		var r := stretch(i - 1, i)
		if not r.is_empty() and not bool(r["ok"]):
			return i - 1
	return -1


## A city's point starts from its own land (RouteSearch.city_cell: a city on the lake, on a
## neighbour's cell or on coast no region holds snaps to the nearest home cell); a free point
## stands where it was put.
func cell(p: Dictionary) -> Vector2i:
	var at := p["lonlat"] as Vector2
	var id := String(p.get("city", ""))
	if id != "":
		if not _city_cells.has(id):
			_city_cells[id] = _search.city_cell(at.x, at.y, _state.player_nation_id, _region_nation)
		return _city_cells[id]
	return _search.cell_of(at.x, at.y)


func lonlat_of(c: Vector2i) -> Vector2:
	return _search.lonlat_of(c)


# --- the row -------------------------------------------------------------------

## The line ends in a city it stops at.
func ends_in_city() -> bool:
	return points.size() >= 2 and points[-1]["city"] != "" and points[-1]["stop"]


## The bill row Lines reads; {} while the line cannot be one (not ended, a stretch still
## traced or with no route).
func row() -> Dictionary:
	if not ends_in_city() or tracing() or failed_stretch() >= 0:
		return {}
	return row_of(points)


## The row of the draft's stretches up to its last point, whatever that point is: the
## sheet's figures "so far". {} while one is not traced.
func partial_row() -> Dictionary:
	if points.size() < 2 or tracing() or failed_stretch() >= 0:
		return {}
	return row_of(points)


## The row `through` would make: sections cut at the cities the line stops at (the last
## point ends the last one, a city or not).
func row_of(through: Array) -> Dictionary:
	var sections: Array = []
	var path: Array = []
	var section := {}
	for i in range(1, through.size()):
		var r := result_between(through[i - 1], through[i])
		if r.is_empty() or not bool(r["ok"]):
			return {}
		if section.is_empty():
			section = {"from": String(through[i - 1]["city"]), "to": "", "km": {}, "items": [],
				"km_region": {}, "km_nation": {}}
		for key in ["km", "km_region", "km_nation"]:
			for k in r[key]:
				section[key][k] = float(section[key].get(k, 0.0)) + float(r[key][k])
		for item in r["items"]:
			var mid := (lonlat_of(item["from"]) + lonlat_of(item["to"])) * 0.5
			section["items"].append({"kind": item["kind"], "km": item["km"], "at": region_of(mid)})
		var cells: Array = r["cells"]
		for c in range(0 if path.is_empty() else 1, cells.size()):
			path.append_array([cells[c].x, cells[c].y])
		var end: Dictionary = through[i]
		if i == through.size() - 1 or (end["city"] != "" and end["stop"]):
			section["to"] = String(end["city"])
			sections.append(section)
			section = {}
	return {"kind": LK.KIND_LINE, "type": mode, "op": UK.OP_BUILD, "path": path, "sections": sections}


func _add(p: Dictionary) -> bool:
	if p.is_empty() or index_of_city(String(p["city"])) >= 0:
		return false
	remember()
	points.append(p)
	return true


func _next_missing() -> Dictionary:
	for list in [points, preview]:
		for i in range(1, list.size()):
			var key := _key(list[i - 1], list[i])
			if not _cache.has(key):
				return {"key": key, "a": cell(list[i - 1]), "b": cell(list[i]), "own": is_same(list, points)}
	return {}


func _key(a: Dictionary, b: Dictionary) -> String:
	return "%s|%s|%s" % [mode, cell(a), cell(b)]
