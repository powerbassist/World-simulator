extends RefCounted

## V5.4d: the line a player draws finds its way over the 1' elevation grid
## (docs/design/v5.4d-route-drawing.md section 2), SLICED over frames as Network.warm_step
## is (Q21: a drag's search runs 24 ms at the median, 59-80 ms at p95, against a 16.7 ms
## frame; the parent's ruling, flow B, about 8 ms a frame, the latest drag wins).
##
##   var search = RouteSearch.new(grid)            # ElevationLoader.load_grid()'s Dictionary
##   var h: int = search.start({"points": [Vector2i(i, j), ...], "mode": RK.MODES["rail"]})
##   while not search.step(h, 8000): (next frame)
##   var r: Dictionary = search.result(h)
##
## A LEAF: it takes the grid and the rings as data and writes no state. ONE job runs at a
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
## items stay on the cells) and real mode figures (T4; route_constants.gd's MODES are N).

const RK = preload("res://src/sim/route_constants.gd")
const Region = preload("res://src/core/region.gd")
const Heap = preload("res://src/sim/route_heap.gd")

var _q: PackedByteArray
var _w := 0
var _h := 0
var _lon0 := 0.0
var _lat0 := 0.0
var _step := 0.0
## Optional: each cell's region as an index into _region_ids (u16, 0 = none), for the mask.
var _rg := PackedByteArray()
var _region_ids: Array = []
var _handle := 0
var _job: Dictionary = {}
## Region bounding boxes for the tally's lookups, built a region per unit the first time a
## request brings these rings (keyed by identity: loader.region_rings is one Dictionary).
var _boxes_for = null
var _box_ids: Array = []
var _boxes: Dictionary = {}


func _init(grid: Dictionary) -> void:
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
## ({max_grade, tunnel}); optional `rings` (loader.region_rings' shape) and
## `region_nation` ({region id: nation id}) give the result its km per region and nation.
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
	if _job["result"].is_empty() and request.has("home") and not _rg.is_empty():
		_nation_mask(points, String(request["home"]), request.get("region_nation", {}))
	return _handle


## The line stays inside two nations (the parent's ruling, 2026-12-07): home and the partner,
## the nation of the first point outside home. A point in a third nation, or on land no nation
## holds, ends the job; otherwise a flag per region index marks the passable regions (the
## sea, which no region holds, stays passable: _expand reads water first).
func _nation_mask(points: Array, home: String, region_nation: Dictionary) -> void:
	var partner := ""
	for p in points:
		var cell := ((p as Vector2i).y * _w + (p as Vector2i).x) * 2
		var k := _rg.decode_u16(cell)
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
			if _boxes_pending(_job["tally"]["rings"]):
				_box_unit(_job["tally"]["rings"])
			else:
				_tally_step()
		elif _job["s"].is_empty():
			_setup_leg()
		else:
			_expand()
		if Time.get_ticks_usec() - t0 >= budget_usec:
			break
	return not _job["result"].is_empty()


## {ok, reason, cells, cost_km, expanded, legs, km (by class), items, km_region, km_nation,
## km_unassigned (land no region holds: km_region sums with it to the line's land km)},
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
	var margin := maxi(RK.CORRIDOR_MIN, int(RK.CORRIDOR_SHARE * maxi(absi(b.y - a.y), absi(b.x - a.x))))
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
	var mode: Dictionary = _job["request"].get("mode", RK.MODES["rail"])
	_job["s"] = {"z": z, "kmx": kmx, "g": g, "closed": closed, "parent": parent, "hk": hk, "hv": hv,
		"ww": ww, "hh": hh, "ilo": ilo, "jlo": jlo, "goal": (b.y - jlo) * ww + (b.x - ilo),
		"gi": b.x - ilo, "gj": b.y - jlo, "expanded": 0, "rg": rg,
		"flags": _job.get("flags", PackedByteArray()),
		"max_grade": float(mode["max_grade"]), "tunnel": float(mode["tunnel"])}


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
			if zv != RK.WATER and not rg.is_empty() and flags[rg.decode_u16(v * 2)] == 0:
				continue  # a third nation's land: the line goes round
			var mult := RK.WATER_MULT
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
	_job["leg"] = int(_job["leg"]) + 1
	if int(_job["leg"]) < (_job["points"] as Array).size() - 1:
		return
	var km := {}
	for name in RK.CLASS_NAMES:
		km[name] = 0.0
	var request: Dictionary = _job["request"]
	_job["tally"] = {"k": 1, "last": "", "max_grade": float(request.get("mode", RK.MODES["rail"])["max_grade"]),
		"rings": request.get("rings", {}), "region_nation": request.get("region_nation", {}),
		"r": {"ok": true, "reason": "", "cells": cells, "cost_km": _job["cost"], "expanded": _job["expanded"],
			"legs": _job["legs"], "km": km, "items": [], "km_region": {}, "km_nation": {}, "km_unassigned": 0.0}}
	if cells.size() < 2:
		_end(_job["tally"]["r"])


## One step of the found path, re-priced under the search's own rule: km by class, one item
## per run of tunnel or open-water steps, and km per region and nation by the step's midpoint.
## SLICED like the search: a step's region costs a Region.contains() on the last region and,
## where the line leaves it, a scan of the regions whose box holds the midpoint (_region_at):
## unsliced, with region_at_lonlat()'s full scans, one stretch's tally took up to 73 ms
## (into Andorra, which has no region; measured).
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
	r["km"][RK.CLASS_NAMES[cls]] += d
	if cls >= RK.TUNNEL:
		var items: Array = r["items"]
		var kind: String = RK.CLASS_NAMES[cls]
		if not items.is_empty() and items.back()["kind"] == kind and items.back()["to"] == a:
			items.back()["km"] += d
			items.back()["to"] = b
		else:
			items.append({"kind": kind, "km": d, "from": a, "to": b})
	_tally_region(t, r, a, b, d, cls)
	t["k"] = k + 1
	if k + 1 == cells.size():
		_job.erase("tally")
		_end(r)


func _tally_region(t: Dictionary, r: Dictionary, a: Vector2i, b: Vector2i, d: float, cls: int) -> void:
	var rings: Dictionary = t["rings"]
	var last: String = t["last"]
	if rings.is_empty() or (last == "" and cls == RK.OPEN_WATER):
		return  # at sea: no region, and no scan per step
	var mid := (lonlat_of(a) + lonlat_of(b)) * 0.5
	if last == "" or not Region.contains(rings[last], mid.x, mid.y):
		last = _region_at(rings, mid)
		t["last"] = last
	if last == "":
		if cls != RK.OPEN_WATER:
			r["km_unassigned"] = float(r["km_unassigned"]) + d  # land with no region (Andorra): kept, not dropped
		return
	r["km_region"][last] = float(r["km_region"].get(last, 0.0)) + d
	var nation := String((t["region_nation"] as Dictionary).get(last, ""))
	if nation != "":
		r["km_nation"][nation] = float(r["km_nation"].get(nation, 0.0)) + d


func _boxes_pending(rings: Dictionary) -> bool:
	return not rings.is_empty() and (not is_same(_boxes_for, rings) or _boxes.size() < _box_ids.size())


## One unit of the boxes' build: the first resets for new rings and sorts their ids; each
## later one boxes one region over its outer rings' native convex hulls.
func _box_unit(rings: Dictionary) -> void:
	if not is_same(_boxes_for, rings):
		_boxes_for = rings
		_box_ids = rings.keys()
		_box_ids.sort()
		_boxes = {}
		return
	var id = _box_ids[_boxes.size()]
	var box := Rect2()
	var first := true
	for polygon in rings[id]:
		if (polygon as Array).is_empty():
			continue
		for pt in Geometry2D.convex_hull(polygon[0]):
			box = Rect2(pt, Vector2.ZERO) if first else box.expand(pt)
			first = false
	_boxes[id] = box.grow(1e-6)


## Region.region_at_lonlat()'s answer (the first of the SORTED ids whose rings hold the point),
## asking Region.contains() only of the regions whose box holds it: a full scan costs 1.2 to
## 6.7 ms on the real rings (measured), past a slice.
func _region_at(rings: Dictionary, at: Vector2) -> String:
	for id in _box_ids:
		if (_boxes[id] as Rect2).has_point(at) and Region.contains(rings[id], at.x, at.y):
			return String(id)
	return ""
