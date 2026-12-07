extends SceneTree

## Route search probe -- V5.4d's flow B budget (Q21, 2026-12-07; the parent's ruling: flow B,
## the search sliced at about 8 ms a frame, the latest drag wins).
##
##   python tools/network_time_probe.py elevation DIR --etopo <main checkout>/sources/etopo
##   APPDATA="$(mktemp -d)" godot --headless --path . --script res://tools/route_search_probe.gd -- --grid=DIR
##
## Flags: --stretches=N random stretch pairs (80), --km=K stretch length (100), --seed=S (7),
## --budget-ms=B the per-frame slice the frames-behind column reads (8). Run it ALONE: it is a
## timing probe (AGENTS.md, "One Godot at a time"), and under a timeout, since a script error
## in _init never quits.
##
## THE SEARCH IS THE ONE 5.4d WOULD SHIP, IN GDSCRIPT, so the numbers are the game's: A* with
## a binary heap on packed arrays, 8 neighbours, over a corridor -- the two points' bounding
## box plus half the stretch's length each side, at least 20 cells -- copied out of the grid
## at the search's start (counted). A step costs its horizontal km times the relief rule's
## multiplier by the step's grade (docs/design/v5.4c-network-spec.md 2.2: < 2 % 1.0, < 5 % 1.4,
## < 10 % 2.5, else 6.0 as a tunnel), a water cell 10.0 (a fixed link). The heuristic is the
## planar km to the goal at the cheapest multiplier, so it is admissible. A drag is the two
## stretches beside the moved point, so the stretches come in chained pairs.
##
## Q21's run (Godot 4.7.2, alone, 80 pairs of ~100 km, seed 7 in Python's generator): one
## stretch p50 10.1 ms p95 29.8 ms; a drag p50 23.7 ms p95 59.0 ms; the Alps line's drag
## 62 ms. This generator is Godot's, so its stretches are not Python's: compare the
## distribution, not the rows. This tool's own two runs, alone, on the same grid: one stretch
## p50 12.4-15.9 ms p95 55-64 ms (cells p50 1271, p95 4992); a drag p50 24.6-31.6 ms p95
## 119-136 ms, 4 frames behind at p50 and 15-18 at p95 at 8 ms a frame; Alps 66-67 ms,
## Pyrenees 67-72 ms, Beauce 12-14 ms. Its random set expands more cells at p95 than
## Q21's (4992 against 3326), hence the heavier tail; the named lines agree.

const KM_LAT := 1.852  # one minute of latitude
const WATER := 65535
const NAMED := {  # [lon, lat] x 3: a drag over each terrain
	"alps_chambery_susa_turin": [[5.92, 45.57], [7.05, 45.14], [7.68, 45.07]],
	"pyrenees_toulouse_andorra_lleida": [[1.44, 43.60], [1.52, 42.51], [0.62, 41.62]],
	"beauce_paris_orleans_blois": [[2.35, 48.86], [1.91, 47.90], [1.33, 47.59]],
}

var _q: PackedByteArray
var _w := 0
var _h := 0
var _lon0 := 0.0
var _lat0 := 0.0
var _step := 0.0


func _init() -> void:
	var args := {"grid": "", "stretches": "80", "km": "100", "seed": "7", "budget-ms": "8"}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2 and args.has(kv[0]):
			args[kv[0]] = kv[1]
	var meta = JSON.parse_string(FileAccess.get_file_as_string(String(args["grid"]).path_join("meta.json")))
	if typeof(meta) != TYPE_DICTIONARY:
		printerr("route_search_probe: no meta.json under --grid=%s (bake it: network_time_probe.py elevation)" % args["grid"])
		quit(1)
		return
	_w = int(meta["w"])
	_h = int(meta["h"])
	_lon0 = float(meta["lon0"])
	_lat0 = float(meta["lat0"])
	_step = float(meta["step"])
	var t0 := Time.get_ticks_usec()
	_q = FileAccess.get_file_as_bytes(String(args["grid"]).path_join("grid.bin"))
	if _q.size() != _w * _h * 2:
		printerr("route_search_probe: grid.bin holds %d bytes, meta says %d" % [_q.size(), _w * _h * 2])
		quit(1)
		return
	print("grid %d x %d read in %.0f ms" % [_w, _h, (Time.get_ticks_usec() - t0) / 1000.0])
	var triples := _random_triples(int(args["stretches"]), float(args["km"]), int(args["seed"]))
	if triples.is_empty():
		printerr("route_search_probe: no land stretch found")
		quit(1)
		return
	_search(triples[0][0], triples[0][1])  # warm-up, not counted
	var budget := float(args["budget-ms"])
	var one: Array = []
	var drag: Array = []
	var cells: Array = []
	for t in triples:
		var a := _search(t[0], t[1])
		var b := _search(t[1], t[2])
		one.append(a[0])
		one.append(b[0])
		drag.append(a[0] + b[0])
		cells.append(a[1])
		cells.append(b[1])
	print("one stretch (~%s km), n=%d: p50 %.1f ms, p95 %.1f ms, max %.1f ms; cells expanded p50 %d, p95 %d" % [
		args["km"], one.size(), _pct(one, 0.5), _pct(one, 0.95), _pct(one, 1.0), int(_pct(cells, 0.5)), int(_pct(cells, 0.95))])
	print("drag (two stretches), n=%d: p50 %.1f ms, p95 %.1f ms, max %.1f ms; frames behind at %.0f ms a frame: p50 %d, p95 %d" % [
		drag.size(), _pct(drag, 0.5), _pct(drag, 0.95), _pct(drag, 1.0), budget,
		int(ceil(_pct(drag, 0.5) / budget)), int(ceil(_pct(drag, 0.95) / budget))])
	for name in NAMED.keys():
		var pts: Array = []
		for ll in NAMED[name]:
			pts.append(_cell(float(ll[0]), float(ll[1])))
		var runs: Array = []
		for rep in 5:
			var a := _search(pts[0], pts[1])
			var b := _search(pts[1], pts[2])
			runs.append([a[0] + b[0], a[1] + b[1], a[2] + b[2]])
		runs.sort_custom(func(x, y): return x[0] < y[0])
		print("%s: drag %.1f ms (median of 5), %d cells, %.0f cost-km" % [name, runs[2][0], runs[2][1], runs[2][2]])
	quit(0)


## Chained land triples, each leg about `km` long: the second leg turns by up to a radian.
func _random_triples(n: int, km: float, seed_n: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var out: Array = []
	var guard := 0
	while out.size() < n and guard < n * 1000:
		guard += 1
		var p0 := [rng.randi_range(0, _h - 1), rng.randi_range(0, _w - 1)]
		if not _land(p0):
			continue
		var ang := rng.randf_range(0.0, TAU)
		var p1 := _ahead(p0, ang, km)
		var p2 := _ahead(p1, ang + rng.randf_range(-1.0, 1.0), km)
		if _land(p1) and _land(p2):
			out.append([p0, p1, p2])
	return out


func _ahead(p: Array, ang: float, km: float) -> Array:
	var kmx := KM_LAT * cos(deg_to_rad(_lat0 + int(p[0]) * _step))
	return [int(p[0]) + int(round(km / KM_LAT * sin(ang))), int(p[1]) + int(round(km / kmx * cos(ang)))]


func _land(p: Array) -> bool:
	var j := int(p[0])
	var i := int(p[1])
	return j >= 0 and j < _h and i >= 0 and i < _w and _q.decode_u16((j * _w + i) * 2) != WATER


func _cell(lon: float, lat: float) -> Array:
	return [clampi(int(round((lat - _lat0) / _step)), 0, _h - 1), clampi(int(round((lon - _lon0) / _step)), 0, _w - 1)]


static func _pct(xs: Array, p: float) -> float:
	var s := xs.duplicate()
	s.sort()
	return float(s[mini(int(floor(p * (s.size() - 1) + 0.5)), s.size() - 1)])


## [ms, cells expanded, path cost in cost-km]
func _search(from: Array, to: Array) -> Array:
	var t0 := Time.get_ticks_usec()
	var j0 := int(from[0])
	var i0 := int(from[1])
	var j1 := int(to[0])
	var i1 := int(to[1])
	var margin := maxi(20, int(0.5 * maxi(absi(j1 - j0), absi(i1 - i0))))
	var jlo := maxi(0, mini(j0, j1) - margin)
	var jhi := mini(_h - 1, maxi(j0, j1) + margin)
	var ilo := maxi(0, mini(i0, i1) - margin)
	var ihi := mini(_w - 1, maxi(i0, i1) + margin)
	var ww := ihi - ilo + 1
	var hh := jhi - jlo + 1
	var n := ww * hh
	var z := PackedInt32Array()
	z.resize(n)
	for j in hh:
		var row := ((jlo + j) * _w + ilo) * 2
		for i in ww:
			z[j * ww + i] = _q.decode_u16(row + i * 2)
	var kmx := PackedFloat32Array()
	kmx.resize(hh)
	for j in hh:
		kmx[j] = KM_LAT * cos(deg_to_rad(_lat0 + (jlo + j) * _step))
	var g := PackedFloat32Array()
	g.resize(n)
	g.fill(INF)
	var closed := PackedByteArray()
	closed.resize(n)
	var hk := PackedFloat32Array()
	var hv := PackedInt32Array()
	var start := (j0 - jlo) * ww + (i0 - ilo)
	var goal := (j1 - jlo) * ww + (i1 - ilo)
	var gj := j1 - jlo
	var gi := i1 - ilo
	g[start] = 0.0
	_push(hk, hv, 0.0, start)
	var expanded := 0
	while hv.size() > 0:
		var u := _pop(hk, hv)
		if closed[u] == 1:
			continue
		closed[u] = 1
		expanded += 1
		if u == goal:
			break
		var uj := u / ww
		var ui := u % ww
		var zu := z[u]
		for dj in [-1, 0, 1]:
			var vj: int = uj + dj
			if vj < 0 or vj >= hh:
				continue
			for di in [-1, 0, 1]:
				if dj == 0 and di == 0:
					continue
				var vi: int = ui + di
				if vi < 0 or vi >= ww:
					continue
				var v: int = vj * ww + vi
				if closed[v] == 1:
					continue
				var dx: float = di * 0.5 * (kmx[uj] + kmx[vj])
				var dy: float = dj * KM_LAT
				var d := sqrt(dx * dx + dy * dy)
				var zv := z[v]
				var mult := 10.0
				if zv != WATER and zu != WATER:
					var grade := absf(float(zv - zu)) * 10.0 / (d * 1000.0)
					mult = 1.0 if grade < 0.02 else (1.4 if grade < 0.05 else (2.5 if grade < 0.10 else 6.0))
				var nd: float = g[u] + d * mult
				if nd < g[v]:
					g[v] = nd
					var hx: float = (gi - vi) * kmx[vj]
					var hy: float = (gj - vj) * KM_LAT
					_push(hk, hv, nd + sqrt(hx * hx + hy * hy), v)
	return [(Time.get_ticks_usec() - t0) / 1000.0, expanded, g[goal]]


## The heap: parallel packed arrays, which GDScript passes by reference (class_packedfloat32array:
## "Packed arrays are always passed by reference").
static func _push(k: PackedFloat32Array, v: PackedInt32Array, key: float, val: int) -> void:
	k.append(key)
	v.append(val)
	var c := k.size() - 1
	while c > 0:
		var p := (c - 1) >> 1
		if k[p] <= k[c]:
			break
		var tk := k[p]
		k[p] = k[c]
		k[c] = tk
		var tv := v[p]
		v[p] = v[c]
		v[c] = tv
		c = p


static func _pop(k: PackedFloat32Array, v: PackedInt32Array) -> int:
	var top := v[0]
	var last := k.size() - 1
	k[0] = k[last]
	v[0] = v[last]
	k.resize(last)
	v.resize(last)
	var c := 0
	while true:
		var l := 2 * c + 1
		if l >= last:
			break
		var r := l + 1
		var m := l if (r >= last or k[l] <= k[r]) else r
		if k[c] <= k[m]:
			break
		var tk := k[m]
		k[m] = k[c]
		k[c] = tk
		var tv := v[m]
		v[m] = v[c]
		v[c] = tv
		c = m
	return top
