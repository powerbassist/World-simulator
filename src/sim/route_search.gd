extends RefCounted

## V5.4d: the line a player draws finds its way over the 1' elevation grid
## (docs/design/v5.4d-route-drawing.md section 2), SLICED over frames as Network.warm_step
## is (Q21: a drag's search runs 24 ms at the median, 59-80 ms at p95, against a 16.7 ms
## frame; the parent's ruling, flow B, about 8 ms a frame, the latest drag wins).
##
##   var search = RouteSearch.new(grid)            # ElevationLoader.load_grid()'s Dictionary
##   var h: int = search.start({"points": [Vector2i(i, j), ...], "mode": Lines.search_mode(loader, "rail")})
##   while not search.step(h, 8000): (next frame)
##   var r: Dictionary = search.result(h)
##
## A LEAF: it takes the grid as data and writes no state. ONE job runs at a
## time: start() replaces the running one, whose handle then finishes at once, empty. The
## caller holds the newest handle; a drag that moves on simply starts again.
##
## THE SEARCH IS tools/route_search_probe.gd's, KEPT TO ITS ARITHMETIC so the pin in
## tests/test_route_search.gd holds to the probe's float32 cost and its expanded count: A*
## with a binary heap on packed arrays (float32 keys, the same sift order), 8 neighbours in
## the same order, a corridor around each stretch, a step's cost its horizontal km times the
## relief class's multiplier by the step's grade, the heuristic the planar km to the goal at
## the cheapest multiplier (admissible). Added: a parent per cell for the path, and the
## mode's maximum grade (a steeper step tunnels). The path runs through every point in order,
## one leg per stretch; free points, stops and ends are all just points here.
##
## Not here yet, each waiting on a data card: bridges at river crossings (T3's river class),
## the smoothing to a mode's minimum curve radius (T4's radius; a draw-only output, cost and
## items stay on the cells). A mode's figures come in the request (Lines.search_mode reads
## data/network/modes.json).

const RK = preload("res://src/sim/route_constants.gd")
const Heap = preload("res://src/sim/route_heap.gd")
const RouteCells = preload("res://src/sim/route_cells.gd")

var _grid: Dictionary
var _q: PackedByteArray
var _w := 0
var _h := 0
var _lon0 := 0.0
var _lat0 := 0.0
var _step := 0.0
## Optional: each cell's region as an index into _region_ids (u16, 0 = none), for the mask
## and the tally's km per region and nation (S2b: one geometry for both).
var _rg := PackedByteArray()
var _region_ids: Array = []
var _handle := 0
var _job: Dictionary = {}


func _init(grid: Dictionary) -> void:
	_grid = grid
	_q = grid["q"]
	_w = int(grid["w"])
	_h = int(grid["h"])
	_lon0 = float(grid["lon0"])
	_lat0 = float(grid["lat0"])
	_step = float(grid["step"])
	_rg = grid.get("region", PackedByteArray())
	_region_ids = grid.get("region_ids", [])


func cell_of(lon: float, lat: float) -> Vector2i:
	return Vector2i(int(round((lon - _lon0) / _step)), int(round((lat - _lat0) / _step)))


func lonlat_of(cell: Vector2i) -> Vector2:
	return Vector2(_lon0 + cell.x * _step, _lat0 + cell.y * _step)


## The cell a city's line starts from: RouteCells.city_cell (S2b (b)), on this grid.
func city_cell(lon: float, lat: float, nation: String, region_nation: Dictionary) -> Vector2i:
	return RouteCells.city_cell(_grid, lon, lat, nation, region_nation)


## The relief class of one step by its grade (rise over run): 0 plain, 1 rolling, 2 hills,
## RK.TUNNEL past the mode's maximum grade or the hills' bound. The ONE rule the search and
## the tally both read.
static func relief_class(grade: float, max_grade: float) -> int:
	if grade >= max_grade or grade >= RK.GRADE_HILLS:
		return RK.TUNNEL
	if grade < RK.GRADE_PLAIN:
		return 0
	return 1 if grade < RK.GRADE_ROLLING else 2


## Starts a search through `request.points` (cells, in order) for `request.mode`
## ({max_grade, tunnel}); on a grid with a region raster, optional `region_nation`
## ({region id: nation id}) gives the result its km per nation.
func start(request: Dictionary) -> int:
	_handle += 1
	_job = {"handle": _handle, "request": request, "points": request.get("points", []),
		"leg": 0, "cells": [], "legs": [], "expanded": 0, "cost": 0.0, "s": {}, "result": {}}
	var points: Array = _job["points"]
	if points.size() < 2:
		_end({"ok": false, "reason": "too_few_points"})
	for p in points:
		if typeof(p) != TYPE_VECTOR2I:
			_end({"ok": false, "reason": "bad_point"})
			continue
		var c: Vector2i = p
		if c.x < 0 or c.x >= _w or c.y < 0 or c.y >= _h:
			_end({"ok": false, "reason": "outside"})
	var mode = request.get("mode")
	if not (mode is Dictionary and _number(mode.get("max_grade")) and _number(mode.get("tunnel")) and _number(mode.get("water"))):
		_end({"ok": false, "reason": "bad_mode"})
	# Two nations need the region raster: without it the mask cannot be drawn, and a line that
	# crossed a third nation would come back ok (pass 2 on #547). So do km per nation asked of a
	# line with no home: with no raster they would come back empty, a line naming no nation.
	if (request.has("home") or not (request.get("region_nation", {}) as Dictionary).is_empty()) and _rg.is_empty():
		_end({"ok": false, "reason": "no_region_raster"})
	if _job["result"].is_empty() and request.has("home"):
		_nation_mask(points, String(request["home"]), request.get("region_nation", {}))
	return _handle


static func _number(v) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


## The line stays inside two nations (the parent's ruling, 2026-12-07): home and the partner,
## the nation of the first point outside home. A point in a third nation, or on land no nation
## holds, ends the job; otherwise a flag per region index marks the passable regions (the
## sea, which no region holds, stays passable: _expand reads water first).
func _nation_mask(points: Array, home: String, region_nation: Dictionary) -> void:
	var partner := ""
	for p in points:
		var cell := ((p as Vector2i).y * _w + (p as Vector2i).x) * 2
		var k := _rg.decode_u16(cell)
		if k > _region_ids.size():
			_end({"ok": false, "reason": "bad_region_raster"})  # a stale sidecar
			return
		var n := "" if k == 0 else String(region_nation.get(_region_ids[k - 1], ""))
		if n == home or (n == "" and _q.decode_u16(cell) == RK.WATER):
			continue
		if n == "" or (partner != "" and n != partner):
			_end({"ok": false, "reason": "third_nation"})
			return
		partner = n
	var flags := PackedByteArray()
	flags.resize(_region_ids.size() + 1)
	for k in _region_ids.size():
		var n := String(region_nation.get(_region_ids[k], ""))
		flags[k + 1] = 1 if n != "" and (n == home or n == partner) else 0
	_job["flags"] = flags


## Runs units of work (a leg's setup, one cell's expansion, one step of the path's tally)
## until `budget_usec` is spent;
## true once the job is done or `handle` is no longer the running one. The clock is read
## after each unit, so a slice overruns its budget by at most one unit.
func step(handle: int, budget_usec: int) -> bool:
	if _job.is_empty() or int(_job["handle"]) != handle:
		return true
	var t0 := Time.get_ticks_usec()
	while _job["result"].is_empty():
		if _job.has("tally"):
			_tally_step()
		elif _job["s"].is_empty():
			_setup_leg()
		else:
			_expand()
		if Time.get_ticks_usec() - t0 >= budget_usec:
			break
	return not _job["result"].is_empty()


## {ok, reason, cells, cost_km, expanded, legs, km (by class), items, km_region, km_nation,
## km_unassigned (land no region holds)}. Half of each step goes to each end cell: km_region
## and km_unassigned hold every half on land or a region's water, a half on the open sea is no
## one's, so they sum to the line's km less its sea halves (not to its land classes' km)},
## {} while the job runs. READ ONLY: it is the job's own Dictionary, returned again on the
## next call. A superseded handle gets {ok: false, reason: "superseded"}, never
## the running job's answer.
func result(handle: int) -> Dictionary:
	if _job.is_empty() or int(_job["handle"]) != handle:
		return {"ok": false, "reason": "superseded"}
	return _job["result"]


func _end(r: Dictionary) -> void:
	if _job["result"].is_empty():
		_job["result"] = r


## A stretch's corridor, copied a row at a time with native slices (a 300 km stretch's
## corridor is about 100 000 cells, which a per-cell copy would spend well past a slice on).
func _setup_leg() -> void:
	var points: Array = _job["points"]
	var a: Vector2i = points[_job["leg"]]
	var b: Vector2i = points[int(_job["leg"]) + 1]
	var share: float = RK.CORRIDOR_RETRY_SHARE if _job.get("wide", false) else RK.CORRIDOR_SHARE
	var margin := maxi(RK.CORRIDOR_MIN, int(share * maxi(absi(b.y - a.y), absi(b.x - a.x))))
	var jlo := maxi(0, mini(a.y, b.y) - margin)
	var jhi := mini(_h - 1, maxi(a.y, b.y) + margin)
	var ilo := maxi(0, mini(a.x, b.x) - margin)
	var ihi := mini(_w - 1, maxi(a.x, b.x) + margin)
	var ww := ihi - ilo + 1
	var hh := jhi - jlo + 1
	var n := ww * hh
	var z := PackedByteArray()
	var rg := PackedByteArray()
	var masked: bool = _job.has("flags")
	var kmx := PackedFloat32Array()
	kmx.resize(hh)
	for j in hh:
		var row := ((jlo + j) * _w + ilo) * 2
		z.append_array(_q.slice(row, row + ww * 2))
		if masked:
			rg.append_array(_rg.slice(row, row + ww * 2))
		kmx[j] = RK.KM_LAT * cos(deg_to_rad(_lat0 + (jlo + j) * _step))
	var g := PackedFloat32Array()
	g.resize(n)
	g.fill(INF)
	var closed := PackedByteArray()
	closed.resize(n)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var start := (a.y - jlo) * ww + (a.x - ilo)
	var hk := PackedFloat32Array()
	var hv := PackedInt32Array()
	g[start] = 0.0
	Heap.push(hk, hv, 0.0, start)
	var mode: Dictionary = _job["request"]["mode"]
	_job["s"] = {"z": z, "kmx": kmx, "g": g, "closed": closed, "parent": parent, "hk": hk, "hv": hv,
		"ww": ww, "hh": hh, "ilo": ilo, "jlo": jlo, "goal": (b.y - jlo) * ww + (b.x - ilo),
		"gi": b.x - ilo, "gj": b.y - jlo, "expanded": 0, "rg": rg, "margin": margin, "span": maxi(absi(b.y - a.y), absi(b.x - a.x)),
		"flags": _job.get("flags", PackedByteArray()),
		"max_grade": float(mode["max_grade"]), "tunnel": float(mode["tunnel"]), "water": float(mode["water"])}


## One cell's expansion: pops until an open cell, closes it, relaxes its 8 neighbours.
func _expand() -> void:
	var s: Dictionary = _job["s"]
	var hk: PackedFloat32Array = s["hk"]
	var hv: PackedInt32Array = s["hv"]
	var closed: PackedByteArray = s["closed"]
	var u := -1
	while hv.size() > 0:
		u = Heap.pop(hk, hv)
		if closed[u] == 0:
			break
		u = -1
	if u < 0:
		# Only a masked leg gets here (unmasked, every cell is passable): the way round may lie
		# past the box, so one wider try, its cells counted in the job's expanded beside the
		# leg's own (S2b (d)). The first try is untouched. Refused at once when a wider box holds
		# nothing new: the first search never reached its box's edge where the grid goes on (the
		# ground it can walk lies whole inside: a home no_route would walk a nation twice), or
		# both margins are CORRIDOR_MIN (pass 1 and the parent's gate on #560).
		if not _job.get("wide", false) and s.get("edge", false) and maxi(RK.CORRIDOR_MIN, int(RK.CORRIDOR_RETRY_SHARE * int(s["span"]))) > int(s["margin"]):
			_job["wide"] = true
			_job["expanded"] = int(_job["expanded"]) + int(s["expanded"])
			_job["s"] = {}
			return
		_end({"ok": false, "reason": "no_route"})
		return
	closed[u] = 1
	s["expanded"] = int(s["expanded"]) + 1
	if u == int(s["goal"]):
		_finish_leg(s)
		return
	var z: PackedByteArray = s["z"]
	var kmx: PackedFloat32Array = s["kmx"]
	var g: PackedFloat32Array = s["g"]
	var parent: PackedInt32Array = s["parent"]
	var ww: int = s["ww"]
	var hh: int = s["hh"]
	var gi: int = s["gi"]
	var gj: int = s["gj"]
	var max_grade: float = s["max_grade"]
	var tunnel: float = s["tunnel"]
	var rg: PackedByteArray = s["rg"]  # empty unless the line is masked to two nations
	var flags: PackedByteArray = s["flags"]
	var uj := u / ww
	var ui := u % ww
	if (uj == 0 and int(s["jlo"]) > 0) or (uj == hh - 1 and int(s["jlo"]) + hh < _h) or (ui == 0 and int(s["ilo"]) > 0) or (ui == ww - 1 and int(s["ilo"]) + ww < _w):
		s["edge"] = true  # reached the box's edge, and the grid goes on past it
	var zu := z.decode_u16(u * 2)
	for dj in range(-1, 2):
		var vj: int = uj + dj
		if vj < 0 or vj >= hh:
			continue
		for di in range(-1, 2):
			if dj == 0 and di == 0:
				continue
			var vi: int = ui + di
			if vi < 0 or vi >= ww:
				continue
			var v: int = vj * ww + vi
			if closed[v] == 1:
				continue
			var dx: float = di * 0.5 * (kmx[uj] + kmx[vj])
			var dy: float = dj * RK.KM_LAT
			var d := sqrt(dx * dx + dy * dy)
			var zv := z.decode_u16(v * 2)
			if not rg.is_empty():
				var k := rg.decode_u16(v * 2)
				if k >= flags.size():
					_end({"ok": false, "reason": "bad_region_raster"})  # a stale sidecar
					return
				# A third nation's land or inland water (its half of a lake is its own), or land
				# no nation holds: the line goes round. The sea, which no region holds, stays open.
				if flags[k] == 0 and (k > 0 or zv != RK.WATER):
					continue
			var mult: float = s["water"]
			if zv != RK.WATER and zu != RK.WATER:
				var cls := relief_class(absf(float(zv - zu)) * RK.Q_STEP_M / (d * 1000.0), max_grade)
				mult = tunnel if cls == RK.TUNNEL else RK.CLASS_MULTS[cls]
			var nd: float = g[u] + d * mult
			if nd < g[v]:
				g[v] = nd
				parent[v] = u
				var hx: float = (gi - vi) * kmx[vj]
				var hy: float = (gj - vj) * RK.KM_LAT
				Heap.push(hk, hv, nd + sqrt(hx * hx + hy * hy), v)


func _finish_leg(s: Dictionary) -> void:
	var ww: int = s["ww"]
	var parent: PackedInt32Array = s["parent"]
	var back: Array[Vector2i] = []
	var v: int = s["goal"]
	while v >= 0:
		back.append(Vector2i(int(s["ilo"]) + v % ww, int(s["jlo"]) + v / ww))
		v = parent[v]
	back.reverse()
	var cells: Array = _job["cells"]
	cells.append_array(back.slice(1) if not cells.is_empty() else back)
	var cost: float = (s["g"] as PackedFloat32Array)[int(s["goal"])]
	_job["legs"].append({"cost_km": cost, "expanded": s["expanded"]})
	_job["cost"] = float(_job["cost"]) + cost
	_job["expanded"] = int(_job["expanded"]) + int(s["expanded"])
	_job["s"] = {}
	_job["wide"] = false
	_job["leg"] = int(_job["leg"]) + 1
	if int(_job["leg"]) < (_job["points"] as Array).size() - 1:
		return
	var km := {}
	for name in RK.CLASS_NAMES:
		km[name] = 0.0
	var request: Dictionary = _job["request"]
	_job["tally"] = {"k": 1, "held": [], "max_grade": float(request["mode"]["max_grade"]),
		"region_nation": request.get("region_nation", {}),
		"r": {"ok": true, "reason": "", "cells": cells, "cost_km": _job["cost"], "expanded": _job["expanded"],
			"legs": _job["legs"], "km": km, "items": [], "km_region": {}, "km_nation": {}, "km_unassigned": 0.0}}
	if cells.size() < 2:
		_end(_job["tally"]["r"])


## One step of the found path, re-priced under the search's own rule: km by class, one item
## per run of tunnel or open-water steps (TUNNEL_GAP_STEPS open steps or fewer between two
## tunnel steps are held, then priced as tunnel when a tunnel step closes the gap), and km per
## region and nation, half of the step to each end cell's region in the raster the mask reads. ONE geometry (S2b): the polygons at
## the step's midpoint, which this read before, put a few km of a masked line in the third
## nation it skirted (Dunkirk-Longwy, 4.4 km in Belgium), and Lines.refusal() refuses a line
## that names a third nation.
func _tally_step() -> void:
	var t: Dictionary = _job["tally"]
	var r: Dictionary = t["r"]
	var cells: Array = r["cells"]
	var k: int = t["k"]
	var a: Vector2i = cells[k - 1]
	var b: Vector2i = cells[k]
	var dx: float = (b.x - a.x) * 0.5 * RK.KM_LAT * (cos(deg_to_rad(_lat0 + a.y * _step)) + cos(deg_to_rad(_lat0 + b.y * _step)))
	var dy: float = (b.y - a.y) * RK.KM_LAT
	var d := sqrt(dx * dx + dy * dy)
	var za := _q.decode_u16((a.y * _w + a.x) * 2)
	var zb := _q.decode_u16((b.y * _w + b.x) * 2)
	var cls := RK.OPEN_WATER
	if za != RK.WATER and zb != RK.WATER:
		cls = relief_class(absf(float(zb - za)) * RK.Q_STEP_M / (d * 1000.0), float(t["max_grade"]))
	var items: Array = r["items"]
	var held: Array = t["held"]  # [class, km, cell] of the open steps since a tunnel run
	if cls < RK.TUNNEL and held.size() < RK.TUNNEL_GAP_STEPS and not items.is_empty() \
			and items.back()["kind"] == "tunnel" and (items.back()["to"] == a or not held.is_empty()):
		held.append([cls, d, b])
	else:
		if cls == RK.TUNNEL and not held.is_empty():  # TUNNEL_GAP_STEPS: the gap is inside the tunnel
			for h in held:
				r["km"]["tunnel"] += h[1]
				items.back()["km"] += h[1]
			items.back()["to"] = held.back()[2]
			held.clear()
		RouteCells.release_held(r, held)
		r["km"][RK.CLASS_NAMES[cls]] += d
		if cls >= RK.TUNNEL:
			var kind: String = RK.CLASS_NAMES[cls]
			if not items.is_empty() and items.back()["kind"] == kind and items.back()["to"] == a:
				items.back()["km"] += d
				items.back()["to"] = b
			else:
				items.append({"kind": kind, "km": d, "from": a, "to": b})
	if not (RouteCells.tally_cell(_grid, t, a, d * 0.5) and RouteCells.tally_cell(_grid, t, b, d * 0.5)):
		_job.erase("tally")
		_end({"ok": false, "reason": "bad_region_raster"})  # a stale sidecar, on a line with no home
		return
	t["k"] = k + 1
	if k + 1 == cells.size():
		RouteCells.release_held(r, held)
		_job.erase("tally")
		_end(r)
