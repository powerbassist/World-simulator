extends SceneTree

## V5.4d S1. The 1' elevation grid's loader and the sliced route search, on synthetic grids
## built here (no file needed): the pin against tools/route_search_probe.gd, the slicing,
## the latest-request-wins rule, the waypoint order, the relief classes and the tunnel
## choice. The real-grid pin waits on T1's data/network/elevation_1m.png.

const RouteSearch = preload("res://src/sim/route_search.gd")
const RK = preload("res://src/sim/route_constants.gd")
const Lines = preload("res://src/sim/lines.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const NetworkLoader = preload("res://src/core/loaders/network_loader.gd")
const ElevationLoader = preload("res://src/core/loaders/elevation_loader.gd")

## The probe's own rule, passed explicitly so the pin does not move the day T4's real
## grades replace the stand-ins in route_constants.gd.
const PROBE_MODE := {"max_grade": 0.10, "tunnel": 6.0, "water": RK.WATER_MULT}

## tools/route_search_probe.gd's _search() on _pin_grid() (scratch copy run at main 08521176,
## 2026-12-07): [from, to, cost-km as the probe's float32 g, cells expanded].
const PINS := [
	[Vector2i(10, 10), Vector2i(150, 100), 434.612609863, 13349],
	[Vector2i(5, 60), Vector2i(155, 60), 488.620819092, 16379],
	[Vector2i(80, 5), Vector2i(80, 115), 342.918060303, 9051],
	[Vector2i(15, 40), Vector2i(45, 40), 108.530998230, 1133],
	[Vector2i(100, 20), Vector2i(112, 20), 43.001827240, 224],
]

var _failures: Array[String] = []


func _init() -> void:
	_check_leaf()
	_check_relief_classes()
	_check_probe_pins()
	_check_slices()
	_check_latest_wins()
	_check_waypoint_order()
	_check_tunnel_or_round()
	_check_tally()
	_check_tunnel_gaps()
	_check_qa_water_gap()
	_check_orientation()
	_check_tie()
	_check_regions()
	_check_outside()
	_check_nation_mask()
	_check_inland_water()
	_check_refusals()
	_check_no_graze()
	_check_city_cell()
	_check_corridor_retry()
	_check_loader()
	_check_water_never_cheaper()
	_report()


func _check_leaf() -> void:
	for path in ["res://src/sim/route_search.gd", "res://src/sim/route_cells.gd"]:
		var text := FileAccess.get_file_as_string(path)
		for forbidden in ["game_state.gd", "data_loader.gd", "src/ui/", "loaders/"]:
			if text.contains(forbidden):
				_fail("%s names %s -- it is a leaf and takes the grid as data" % [path, forbidden])


## The probe's grid, as tools/route_search_probe.gd's pin run baked it: hills rising from a
## valley at column 90, a lake of radius 10 around (30, 40), 160 x 120 cells at 1'.
func _pin_grid() -> Dictionary:
	var w := 160
	var h := 120
	var q := PackedByteArray()
	q.resize(w * h * 2)
	for j in h:
		for i in w:
			var v := 100 + absi(i - 90) * 6 + (i * 31 + j * 17) % 23 + (j % 40) * 2
			if (i - 30) * (i - 30) + (j - 40) * (j - 40) < 100:
				v = RK.WATER
			q.encode_u16((j * w + i) * 2, v)
	return {"w": w, "h": h, "lon0": 5.0, "lat0": 45.0, "step": 1.0 / 60.0, "q": q}


## A flat grid at `z` (raw quantised value), with `cells` overwritten: {Vector2i: value}.
func _flat_grid(w: int, h: int, z: int, cells: Dictionary) -> Dictionary:
	var q := PackedByteArray()
	q.resize(w * h * 2)
	for k in w * h:
		q.encode_u16(k * 2, z)
	for c in cells:
		q.encode_u16((c.y * w + c.x) * 2, int(cells[c]))
	return {"w": w, "h": h, "lon0": 5.0, "lat0": 45.0, "step": 1.0 / 60.0, "q": q}


func _run(search, request: Dictionary, budget_usec: int = 1000000) -> Dictionary:
	var handle: int = search.start(request)
	var guard := 0
	while not search.step(handle, budget_usec):
		guard += 1
		if guard > 10000000:
			_fail("search never finished")
			return {}
	return search.result(handle)


## The class bounds: < 2 % plain, < 5 % rolling, < 10 % hills, past the mode's maximum a
## tunnel. Each edge is tested on both sides, so a moved bound or a swapped multiplier dies.
func _check_relief_classes() -> void:
	var mode := {"max_grade": 0.035, "tunnel": 6.0, "water": RK.WATER_MULT}
	var cases := [[0.0, 1.0, PROBE_MODE], [0.0199, 1.0, PROBE_MODE], [0.02, 1.4, PROBE_MODE],
		[0.0499, 1.4, PROBE_MODE], [0.05, 2.5, PROBE_MODE], [0.0999, 2.5, PROBE_MODE],
		[0.10, 6.0, PROBE_MODE], [0.5, 6.0, PROBE_MODE],
		[0.0349, 1.4, mode], [0.035, 6.0, mode]]
	for c in cases:
		var cls: int = RouteSearch.relief_class(float(c[0]), float(c[2]["max_grade"]))
		var got: float = float(c[2]["tunnel"]) if cls == RK.TUNNEL else float(RK.CLASS_MULTS[cls])
		if got != float(c[1]):
			_fail("relief_class(%.4f, max %.3f) = %.2f, expected %.2f" % [c[0], c[2]["max_grade"], got, c[1]])


func _check_probe_pins() -> void:
	var search = RouteSearch.new(_pin_grid())
	for pin in PINS:
		var r := _run(search, {"points": [pin[0], pin[1]], "mode": PROBE_MODE})
		if not r.get("ok", false):
			_fail("pin %s -> %s: no route (%s)" % [pin[0], pin[1], r.get("reason", "")])
			continue
		if absf(float(r["cost_km"]) - float(pin[2])) > 1e-4:
			_fail("pin %s -> %s: cost %.9f, the probe's %.9f" % [pin[0], pin[1], r["cost_km"], pin[2]])
		if int(r["expanded"]) != int(pin[3]):
			_fail("pin %s -> %s: %d cells expanded, the probe's %d" % [pin[0], pin[1], r["expanded"], pin[3]])
		var cells: Array = r["cells"]
		if cells.front() != pin[0] or cells.back() != pin[1]:
			_fail("pin %s -> %s: the path runs %s -> %s" % [pin[0], pin[1], cells.front(), cells.back()])
		for k in range(1, cells.size()):
			var d: Vector2i = cells[k] - cells[k - 1]
			if maxi(absi(d.x), absi(d.y)) != 1:
				_fail("pin %s -> %s: path jumps %s -> %s" % [pin[0], pin[1], cells[k - 1], cells[k]])
				break


## At 0 us a slice does exactly one unit of work (a leg's setup, one expansion, or one step of
## the path's tally), the precedent of Network.warm_step; the answer does not depend on the budget.
func _check_slices() -> void:
	var search = RouteSearch.new(_pin_grid())
	var request := {"points": [Vector2i(100, 20), Vector2i(112, 20), Vector2i(120, 40)], "mode": PROBE_MODE}
	var whole := _run(search, request)
	var handle: int = search.start(request)
	var steps := 1
	while not search.step(handle, 0):
		steps += 1
	var sliced: Dictionary = search.result(handle)
	var expected := int(whole["expanded"]) + 2 + (whole["cells"] as Array).size() - 1  # two setups, the tally
	if steps != expected:
		_fail("at 0 us the search took %d slices, expected one per unit (%d)" % [steps, expected])
	if sliced["cells"] != whole["cells"] or sliced["cost_km"] != whole["cost_km"] or sliced["km"] != whole["km"]:
		_fail("a sliced search found another path than a whole one")


## A newer request replaces a running one: the old handle finishes empty at once, and never
## returns the new job's result.
func _check_latest_wins() -> void:
	var search = RouteSearch.new(_pin_grid())
	var old: int = search.start({"points": [Vector2i(10, 10), Vector2i(150, 100)], "mode": PROBE_MODE})
	search.step(old, 1)
	var new: int = search.start({"points": [Vector2i(100, 20), Vector2i(112, 20)], "mode": PROBE_MODE})
	if not search.step(old, 1000000):
		_fail("a superseded handle did not finish at once")
	var stale: Dictionary = search.result(old)
	if stale.get("ok", true) or stale.get("reason", "") != "superseded":
		_fail("a superseded handle returned %s, expected {ok: false, reason: superseded}" % [stale])
	while not search.step(new, 1000000):
		pass
	if absf(float(search.result(new)["cost_km"]) - 43.001827240) > 1e-4:
		_fail("the newer request's result is not its own")


## The line passes through every point in the order given.
func _check_waypoint_order() -> void:
	var search = RouteSearch.new(_pin_grid())
	var a := Vector2i(100, 20)
	var b := Vector2i(112, 20)
	var c := Vector2i(106, 50)
	var acb := _run(search, {"points": [a, c, b], "mode": PROBE_MODE})
	var ac := _run(search, {"points": [a, c], "mode": PROBE_MODE})
	var cb := _run(search, {"points": [c, b], "mode": PROBE_MODE})
	if not (acb["cells"] as Array).has(c):
		_fail("the path a-c-b does not pass through c")
	var sum := float(ac["cost_km"]) + float(cb["cost_km"])
	if absf(float(acb["cost_km"]) - sum) > 1e-3:
		_fail("a-c-b costs %.4f, its two legs %.4f" % [acb["cost_km"], sum])
	var abc := _run(search, {"points": [a, b, c], "mode": PROBE_MODE})
	if absf(float(abc["cost_km"]) - float(acb["cost_km"])) < 1.0:
		_fail("a-b-c costs the same as a-c-b: the waypoint order is not read")
	if (acb["cells"] as Array).find(c) > (acb["cells"] as Array).find(b):
		_fail("the path a-c-b reaches b before c")


## A ridge too steep to climb across a flat plain. With its pass far away, the line tunnels
## (one item); with the pass beside the straight line, it goes round (no tunnel).
func _check_tunnel_or_round() -> void:
	for gap in [[50, true], [21, false]]:
		var ridge := {}
		for j in 60:
			if j != int(gap[0]):
				ridge[Vector2i(10, j)] = 600  # 5 km up over one cell: past any grade
		var search = RouteSearch.new(_flat_grid(21, 60, 100, ridge))
		var r := _run(search, {"points": [Vector2i(2, 20), Vector2i(18, 20)], "mode": PROBE_MODE})
		var tunnels: Array = (r["items"] as Array).filter(func(it): return it["kind"] == "tunnel")
		if bool(gap[1]) and (tunnels.size() != 1 or float(r["km"]["tunnel"]) <= 0.0):
			_fail("pass at row %d: expected one tunnel, items %s" % [gap[0], r["items"]])
		if not bool(gap[1]) and not tunnels.is_empty():
			_fail("pass at row %d: expected the line round, it tunnels: %s" % [gap[0], r["items"]])


## The tally re-prices the path the search found: km by class times each class's
## multiplier is the search's cost, and each tunnel item's km sum to the tunnel class.
func _check_tally() -> void:
	var search = RouteSearch.new(_pin_grid())
	var r := _run(search, {"points": [Vector2i(10, 10), Vector2i(150, 100)], "mode": PROBE_MODE})
	var km: Dictionary = r["km"]
	var priced: float = float(km["plain"]) * 1.0 + float(km["rolling"]) * 1.4 + float(km["hills"]) * 2.5 \
		+ float(km["tunnel"]) * 6.0 + float(km["water"]) * RK.WATER_MULT
	if absf(priced - float(r["cost_km"])) > 1e-2:
		_fail("km by class price to %.4f, the search's cost is %.4f" % [priced, r["cost_km"]])
	var tunnel_km := 0.0
	for it in r["items"]:
		if it["kind"] == "tunnel":
			tunnel_km += float(it["km"])
	if absf(tunnel_km - float(km["tunnel"])) > 1e-6:
		_fail("tunnel items sum to %.4f km, the tunnel class holds %.4f" % [tunnel_km, km["tunnel"]])


## Two walls the line must tunnel through, `g` open steps apart (route_constants.gd
## TUNNEL_GAP_STEPS): a gap of 1 or 2 is the raster's valley inside one tunnel, so the line
## has one tunnel item and those km are tunnel; 3 or more stays two tunnels. A run that ends
## one open step before the path does gives that step back to its class. Every case keeps
## the path's km (the flat run's) and the items summing to the tunnel class.
func _check_tunnel_gaps() -> void:
	var flat := _run(RouteSearch.new(_flat_grid(40, 5, 100, {})), {"points": [Vector2i(2, 2), Vector2i(30, 2)], "mode": PROBE_MODE})
	var step_km: float = float(flat["km"]["plain"]) / 28.0
	for g in range(1, RK.TUNNEL_GAP_STEPS + 2):
		var c := [g, 1 if g <= RK.TUNNEL_GAP_STEPS else 2]
		var walls := {}
		for j in 5:
			walls[Vector2i(10, j)] = 600
			walls[Vector2i(12 + g, j)] = 600
		var r := _run(RouteSearch.new(_flat_grid(40, 5, 100, walls)), {"points": [Vector2i(2, 2), Vector2i(30, 2)], "mode": PROBE_MODE})
		var tunnels: Array = (r["items"] as Array).filter(func(it): return it["kind"] == "tunnel")
		var want_tunnel_km: float = (4 + g) * step_km if int(c[1]) == 1 else 4 * step_km
		if tunnels.size() != int(c[1]) or absf(float(r["km"]["tunnel"]) - want_tunnel_km) > 1e-6:
			_fail("walls %d open steps apart: %d tunnels, %.4f km of tunnel, expected %d and %.4f (items %s)" % [g, tunnels.size(), r["km"]["tunnel"], c[1], want_tunnel_km, r["items"]])
		_check_km_kept(r, flat, "walls %d open steps apart" % g)
	# A tunnel run that the path's end follows by one open step: that step stays plain.
	var end := _run(RouteSearch.new(_flat_grid(40, 5, 100, {Vector2i(10, 2): 600, Vector2i(10, 1): 600, Vector2i(10, 3): 600, Vector2i(10, 0): 600, Vector2i(10, 4): 600})),
		{"points": [Vector2i(2, 2), Vector2i(12, 2)], "mode": PROBE_MODE})
	var short := _run(RouteSearch.new(_flat_grid(40, 5, 100, {})), {"points": [Vector2i(2, 2), Vector2i(12, 2)], "mode": PROBE_MODE})
	if absf(float(end["km"]["tunnel"]) - 2.0 * step_km) > 1e-6 or absf(float(end["km"]["plain"]) - 8.0 * step_km) > 1e-6:
		_fail("a tunnel one open step before the end: km %s, expected 2 steps of tunnel and 8 plain" % [end["km"]])
	_check_km_kept(end, short, "a tunnel one open step before the end")


## QA's two cases on #566: a wall and a water column one open step apart, in both orders.
## Only a tunnel closes a gap: the open step between a tunnel and water stays open, so the
## tunnel class holds the wall's two steps alone.
func _check_qa_water_gap() -> void:
	var flat := _run(RouteSearch.new(_flat_grid(40, 5, 100, {})), {"points": [Vector2i(2, 2), Vector2i(30, 2)], "mode": PROBE_MODE})
	var step_km: float = float(flat["km"]["plain"]) / 28.0
	for c in [[10, 13, "tunnel, 1 open, water"], [13, 10, "water, 1 open, tunnel"]]:
		var cells := {}
		for j in 5:
			cells[Vector2i(c[0], j)] = 600
			cells[Vector2i(c[1], j)] = RK.WATER
		var r := _run(RouteSearch.new(_flat_grid(40, 5, 100, cells)), {"points": [Vector2i(2, 2), Vector2i(30, 2)], "mode": PROBE_MODE})
		if absf(float(r["km"]["tunnel"]) - 2.0 * step_km) > 1e-6:
			_fail("%s: km %s items %s" % [c[2], r["km"], r["items"]])
		_check_km_kept(r, flat, c[2])


func _check_km_kept(r: Dictionary, flat: Dictionary, what: String) -> void:
	var total := 0.0
	for k in r["km"]:
		total += float(r["km"][k])
	if absf(total - float(flat["km"]["plain"])) > 1e-6:
		_fail("%s: the classes hold %.4f km, the path is %.4f" % [what, total, flat["km"]["plain"]])
	var items_km := 0.0
	for it in r["items"]:
		if it["kind"] == "tunnel":
			items_km += float(it["km"])
	if absf(items_km - float(r["km"]["tunnel"])) > LK.KM_AGREE:
		_fail("%s: tunnel items sum to %.4f km, the class holds %.4f" % [what, items_km, r["km"]["tunnel"]])


## QA on #547 (survivor): row 0 is the grid's SOUTH edge, as the bake and the loader lay it
## (lat0 is the bottom row's latitude); a search that read rows from the north would put
## every km by region and nation in the mirrored place, which north-south test regions hide.
func _check_orientation() -> void:
	var search = RouteSearch.new(_flat_grid(120, 60, 100, {}))
	var step := 1.0 / 60.0
	var checks := {Vector2i(0, 0): Vector2(5.0, 45.0), Vector2i(60, 30): Vector2(6.0, 45.5),
		Vector2i(0, 59): Vector2(5.0, 45.0 + 59.0 * step)}
	for cell in checks:
		var at: Vector2 = search.lonlat_of(cell)
		if not at.is_equal_approx(checks[cell]):
			_fail("cell %s is at %s, not %s: row 0 is the south edge" % [cell, at, checks[cell]])
		if search.cell_of(checks[cell].x, checks[cell].y) != cell:
			_fail("%s is cell %s, not %s" % [checks[cell], search.cell_of(checks[cell].x, checks[cell].y), cell])


## QA on #547 (survivor): on a tie the search's own expansion order picks the path, and
## a pinned path is what keeps it the probe's. The grid straddles the equator (row 5 at 0
## degrees), so the rows above and below have the same km a degree: a water cell on the row
## forces a detour round it, north or south, at exactly the same cost (and in a column,
## east or west). The pin is the side
## the neighbour order and the heap's equal-key order choose today; reversed, the line goes
## round the other side.
func _check_tie() -> void:
	var grid := _flat_grid(3, 11, 100, {Vector2i(1, 5): RK.WATER})
	grid["lat0"] = -5.0 / 60.0
	var search = RouteSearch.new(grid)
	var r := _run(search, {"points": [Vector2i(0, 5), Vector2i(2, 5)], "mode": PROBE_MODE})
	var cells: Array = r.get("cells", [])
	if cells != [Vector2i(0, 5), Vector2i(1, 4), Vector2i(2, 5)]:
		_fail("the tie round the water goes by %s, not (1, 4), its south side" % [cells])
	# East or west round a water cell in a column: a degree of longitude has the same km on
	# either side of it, so this tie needs no equator.
	var column := RouteSearch.new(_flat_grid(11, 3, 100, {Vector2i(5, 1): RK.WATER}))
	cells = _run(column, {"points": [Vector2i(5, 0), Vector2i(5, 2)], "mode": PROBE_MODE}).get("cells", [])
	if cells != [Vector2i(5, 0), Vector2i(4, 1), Vector2i(5, 2)]:
		_fail("the tie round the water in a column goes by %s, not (4, 1), its west side" % [cells])


## km per region and per nation, read off the region raster the mask reads (S2b: ONE geometry;
## the polygon tally at step midpoints put a few km of a masked Dunkirk-Longwy line in Belgium).
## Half of each step goes to each end cell's region. Grid 60 x 10, region W1 (NAT_W) left of
## column `split`, then E1 (NAT_E), or land of no region (k 0), or the sea.
func _split_grid(split: int, east: String) -> Dictionary:
	var sea := {}
	if east == "sea":
		for j in 10:
			for i in range(split, 60):
				sea[Vector2i(i, j)] = RK.WATER
	var grid := _flat_grid(60, 10, 100, sea)
	var rg := PackedByteArray()
	rg.resize(60 * 10 * 2)
	for j in 10:
		for i in 60:
			rg.encode_u16((j * 60 + i) * 2, 1 if i < split else (2 if east == "region" else 0))
	grid["region"] = rg
	grid["region_ids"] = ["W1", "E1"]
	return grid


func _check_regions() -> void:
	var nations := {"W1": "NAT_W", "E1": "NAT_E"}
	var ends := [Vector2i(2, 5), Vector2i(58, 5)]
	var r := _run(RouteSearch.new(_split_grid(30, "region")), {"points": ends, "mode": PROBE_MODE, "region_nation": nations})
	var by_region: Dictionary = r["km_region"]
	var total := _line_km(r)
	if absf(float(by_region.get("W1", 0.0)) + float(by_region.get("E1", 0.0)) - total) > 1e-6:
		_fail("km per region %s do not sum to the line's %.3f km" % [by_region, total])
	# Cells 2-29 are W1, 30-58 E1: 27 whole steps in W1, 28 in E1, the step across halved.
	var step_km := total / 56.0
	if absf(float(by_region.get("W1", 0.0)) - 27.5 * step_km) > 1e-6:
		_fail("W1 holds %.4f km, expected 27.5 steps of %.4f: half of each step to each end cell" % [float(by_region.get("W1", 0.0)), step_km])
	if r["km_nation"].get("NAT_W", -1.0) != by_region.get("W1") or r["km_nation"].get("NAT_E", -1.0) != by_region.get("E1"):
		_fail("km per nation %s do not follow the regions %s" % [r["km_nation"], by_region])
	# Land no region holds is counted apart, never dropped; the sea is no one's and is in the
	# water class: region km + unassigned + the sea's km are the line's km.
	var half := _run(RouteSearch.new(_split_grid(30, "none")), {"points": ends, "mode": PROBE_MODE, "region_nation": nations})
	if float(half.get("km_unassigned", 0.0)) <= 0.0 \
			or absf(float(half["km_region"].get("W1", 0.0)) + float(half.get("km_unassigned", 0.0)) - _line_km(half)) > 1e-6:
		_fail("a line half on land of no region: W1 %s + unassigned %s, the line %.3f km"
			% [half["km_region"].get("W1"), half.get("km_unassigned"), _line_km(half)])
	var wet := _run(RouteSearch.new(_split_grid(30, "sea")), {"points": [ends[0], Vector2i(40, 5)], "mode": PROBE_MODE,
		"region_nation": nations})
	# 38 steps, cells 2-29 on land: 27.5 steps in W1 (the step to the shore is water class but
	# half of it is the shore cell's), the rest at sea, nowhere.
	if float(wet.get("km_unassigned", -1.0)) != 0.0 or float(wet["km"]["water"]) <= 0.0 \
			or wet["km_region"].keys() != ["W1"] \
			or absf(float(wet["km_region"]["W1"]) - 27.5 * _line_km(wet) / 38.0) > 1e-6:
		_fail("a line out to sea: regions %s, sea %s, unassigned %s, the line %.3f km"
			% [wet["km_region"], wet["km"]["water"], wet.get("km_unassigned"), _line_km(wet)])
	# No raster: no region is known, so none is named (the mask refuses such a grid itself).
	var bare := _run(RouteSearch.new(_flat_grid(60, 10, 100, {})), {"points": ends, "mode": PROBE_MODE})
	if not (bare["km_region"] as Dictionary).is_empty() or not (bare["km_nation"] as Dictionary).is_empty():
		_fail("a grid with no region raster named regions %s, nations %s" % [bare["km_region"], bare["km_nation"]])
	var bad := _run(RouteSearch.new(_flat_grid(60, 10, 100, {})), {"points": [Vector2(2, 5), Vector2i(58, 5)], "mode": PROBE_MODE})
	if bad.get("ok", true) or bad.get("reason", "") != "bad_point":
		_fail("a Vector2 point returned %s, expected {ok: false, reason: bad_point}" % [bad])


## The graze (QA's RECORD on #547): a masked line is tallied on the cells the mask let it use,
## so it names no third nation, however close it runs. _nation_grid(true): the way round runs
## along the third nation's edge, row 15 against row 14.
func _check_no_graze() -> void:
	var nations := {"A": "N1", "B": "N2", "C": "N3", "D": "N1"}
	var r := _run(RouteSearch.new(_nation_grid(true)), {"points": [Vector2i(2, 5), Vector2i(27, 5)], "mode": PROBE_MODE,
		"home": "N1", "region_nation": nations})
	var on_edge := false
	for c in r.get("cells", []):
		on_edge = on_edge or (c.x >= 10 and c.x < 20 and c.y == 15)
	if not on_edge:
		_fail("the way round does not run along the third nation's edge: the graze pin pins nothing")
	var by_nation: Dictionary = r.get("km_nation", {})
	if by_nation.has("N3") or absf(float(by_nation.get("N1", 0.0)) + float(by_nation.get("N2", 0.0)) - _line_km(r)) > 1e-6:
		_fail("a masked line names %s, the line %.3f km: only home and partner" % [by_nation, _line_km(r)])


## A city's search cell (S2b (b), rule 1: one rule, no city named): its own cell when that is
## land of its own nation; else the nearest such cell in km, a tie to the lower row then the
## lower column; none within RK.CITY_SNAP_CELLS, its own cell (the mask then says why).
func _check_city_cell() -> void:
	var rn := {"A": "N1", "B": "N2", "C": "N3", "D": "N1"}
	var grid := _nation_grid(true)
	var search = RouteSearch.new(grid)
	var at := func(c: Vector2i, nation: String) -> Vector2i:
		var ll: Vector2 = search.lonlat_of(c)
		return search.city_cell(ll.x, ll.y, nation, rn)
	if at.call(Vector2i(3, 5), "N1") != Vector2i(3, 5):
		_fail("a city on its own nation's land moved to %s" % [at.call(Vector2i(3, 5), "N1")])
	# In the third nation's strip: column 9 (A) is 3 cells west, region D 10 rows north.
	if at.call(Vector2i(12, 5), "N1") != Vector2i(9, 5):
		_fail("a city on a foreign region snapped to %s, expected the nearest home cell (9, 5)" % [at.call(Vector2i(12, 5), "N1")])
	if at.call(Vector2i(12, 5), "N9") != Vector2i(12, 5):
		_fail("a city with no home cell in reach moved to %s, expected its own cell" % [at.call(Vector2i(12, 5), "N9")])
	# On water: the two cells beside it east and west are equally near (a column is shorter
	# than a row at 45 N): the lower column wins.
	var wet := _nation_grid(true)
	var q: PackedByteArray = wet["q"]
	q.encode_u16((5 * 30 + 4) * 2, RK.WATER)
	wet["q"] = q
	var on_lake = RouteSearch.new(wet)
	var ll: Vector2 = on_lake.lonlat_of(Vector2i(4, 5))
	if on_lake.city_cell(ll.x, ll.y, "N1", rn) != Vector2i(3, 5):
		_fail("a city on a water cell snapped to %s, expected the tie's lower column (3, 5)" % [on_lake.city_cell(ll.x, ll.y, "N1", rn)])
	# Nearest in km, not in rings of cells: 4 columns west (4 x 1.31 km at 45 N) beats 3 rows
	# north (3 x 1.85 km), though it lies on the farther ring.
	var far := _flat_grid(20, 20, 100, {})
	var rg := PackedByteArray()
	rg.resize(20 * 20 * 2)
	for k in 400:
		rg.encode_u16(k * 2, 3)
	rg.encode_u16((10 * 20 + 2) * 2, 1)
	rg.encode_u16((13 * 20 + 6) * 2, 4)
	far["region"] = rg
	far["region_ids"] = ["A", "B", "C", "D"]
	var ring = RouteSearch.new(far)
	ll = ring.lonlat_of(Vector2i(6, 10))
	if ring.city_cell(ll.x, ll.y, "N1", rn) != Vector2i(2, 10):
		_fail("the snap took %s, the first ring's home cell, not the nearest in km (2, 10)" % [ring.city_cell(ll.x, ll.y, "N1", rn)])
	# A column is shorter at the row's own latitude: at 60 N two home cells 20 columns east and
	# 20 rows north or south are not equally near, the northern one is (pass 1 on #560).
	var high := _flat_grid(60, 60, 100, {})
	high["lat0"] = 59.5
	var hg := PackedByteArray()
	hg.resize(60 * 60 * 2)
	for k in 3600:
		hg.encode_u16(k * 2, 3)
	hg.encode_u16((50 * 60 + 30) * 2, 1)
	hg.encode_u16((10 * 60 + 30) * 2, 1)
	high["region"] = hg
	high["region_ids"] = ["A", "B", "C"]
	var north = RouteSearch.new(high)
	ll = north.lonlat_of(Vector2i(10, 30))
	if north.city_cell(ll.x, ll.y, "N1", rn) != Vector2i(30, 50):
		_fail("the snap at 60 N took %s, not the nearer northern cell (30, 50)" % [north.city_cell(ll.x, ll.y, "N1", rn)])
	# No raster: nothing to snap to, the plain cell.
	var plain = RouteSearch.new(_flat_grid(10, 10, 100, {}))
	ll = plain.lonlat_of(Vector2i(4, 4))
	if plain.city_cell(ll.x, ll.y, "N1", rn) != Vector2i(4, 4):
		_fail("a grid with no region raster snapped a city to %s" % [plain.city_cell(ll.x, ll.y, "N1", rn)])


## S2b (d): a masked leg that finds no route in its corridor tries once more in a wider one.
## Grid 80 x 90: home N1 everywhere but a third-nation wall (columns 25-35) from row 0 to 74;
## the way round, rows 75-89, lies past the first corridor (rows 11-69 for a 58-cell leg).
func _check_corridor_retry() -> void:
	var grid := _flat_grid(80, 90, 100, {})
	var rg := PackedByteArray()
	rg.resize(80 * 90 * 2)
	for j in 90:
		for i in 80:
			rg.encode_u16((j * 80 + i) * 2, 3 if i >= 25 and i <= 35 and j < 75 else 1)
	grid["region"] = rg
	grid["region_ids"] = ["A", "B", "C"]
	var rn := {"A": "N1", "B": "N2", "C": "N3"}
	var r := _run(RouteSearch.new(grid), {"points": [Vector2i(2, 40), Vector2i(60, 40)], "mode": PROBE_MODE,
		"home": "N1", "region_nation": rn})
	if not r.get("ok", false):
		_fail("a masked leg whose way round lies past its corridor returned %s: no wider retry" % [r.get("reason")])
	else:
		var deep := false
		for c in r["cells"]:
			deep = deep or c.y >= 75
		if not deep:
			_fail("the retried line does not go round the wall's end")
		if int(r["expanded"]) <= int(r["legs"][0]["expanded"]):
			_fail("expanded %d does not count the failed first corridor's cells" % [r["expanded"]])
	# No wider box to try: a short leg (both margins CORRIDOR_MIN) and a box that already holds
	# the whole grid are refused at once, not searched twice over the same cells (pass 1 on #560).
	for c in [[100, Vector2i(45, 50), Vector2i(55, 50)], [30, Vector2i(2, 15), Vector2i(28, 15)]]:
		var n: int = c[0]
		var walled := _flat_grid(n, n, 100, {})
		var wall := PackedByteArray()
		wall.resize(n * n * 2)
		for k in n * n:
			wall.encode_u16(k * 2, 3 if k % n == n / 2 else 1)
		walled["region"] = wall
		walled["region_ids"] = ["A", "B", "C"]
		var search = RouteSearch.new(walled)
		var shut := _run(search, {"points": [c[1], c[2]], "mode": PROBE_MODE, "home": "N1", "region_nation": rn})
		if shut.get("ok", true) or int(search._job["expanded"]) != 0:
			_fail("a leg with no wider box (%s to %s) returned %s and retried: expanded %d" % [c[1], c[2], shut.get("reason"), search._job["expanded"]])
	# The first search never reached its box's edge: the home ground it can walk lies whole
	# inside the box, so a wider one holds nothing new. Refused at once (the parent's gate on
	# #560: a home no_route would otherwise walk a whole nation twice).
	var isle := _flat_grid(100, 100, 100, {})
	var ig := PackedByteArray()
	ig.resize(100 * 100 * 2)
	for j in 100:
		for i in 100:
			var home := j >= 45 and j <= 55 and ((i >= 40 and i <= 60) or (i >= 85 and i <= 95))
			ig.encode_u16((j * 100 + i) * 2, 1 if home else 3)
	isle["region"] = ig
	isle["region_ids"] = ["A", "B", "C"]
	var enclosed = RouteSearch.new(isle)
	var cut := _run(enclosed, {"points": [Vector2i(45, 50), Vector2i(90, 50)], "mode": PROBE_MODE, "home": "N1", "region_nation": rn})
	if cut.get("ok", true) or int(enclosed._job["expanded"]) != 0:
		_fail("a first search shut in by a third nation returned %s and retried: expanded %d" % [cut.get("reason"), enclosed._job["expanded"]])
	# Unmasked, nothing is ever walled: the first corridor's answer, one attempt.
	var free := _run(RouteSearch.new(grid), {"points": [Vector2i(2, 40), Vector2i(60, 40)], "mode": PROBE_MODE})
	if int(free["expanded"]) != int(free["legs"][0]["expanded"]):
		_fail("an unmasked leg was searched twice: expanded %d, its leg %d" % [free["expanded"], free["legs"][0]["expanded"]])


func _line_km(r: Dictionary) -> float:
	var total := 0.0
	for k in r["km"].values():
		total += float(k)
	return total


## The line stays inside two nations: home and the nation of the first point outside it (the
## parent's ruling, 2026-12-07). A third nation's cells are impassable, so the line goes round
## a third nation's corridor by itself; sea stays passable; with no way round, no route.
## Grid: 30 x 20 flat; columns 0-9 region A (N1), 20-29 region B (N2); columns 10-19 region C
## (N3) on rows 0-14 and region D (N1) on rows 15-19, the way round.
func _nation_grid(way_round: bool, by_sea: bool = false) -> Dictionary:
	var sea := {}
	if by_sea:
		for j in range(15, 20):
			for i in range(10, 20):
				sea[Vector2i(i, j)] = RK.WATER
	var grid := _flat_grid(30, 20, 100, sea)
	var rg := PackedByteArray()
	rg.resize(30 * 20 * 2)
	for j in 20:
		for i in 30:
			var k := 1 if i < 10 else (2 if i >= 20 else (4 if j >= 15 and way_round else 3))
			if by_sea and i >= 10 and i < 20 and j >= 15:
				k = 0  # the sea: no region
			rg.encode_u16((j * 30 + i) * 2, k)
	grid["region"] = rg
	grid["region_ids"] = ["A", "B", "C", "D"]
	return grid


func _check_nation_mask() -> void:
	var nations := {"A": "N1", "B": "N2", "C": "N3", "D": "N1"}
	var ends := [Vector2i(2, 5), Vector2i(27, 5)]
	var search = RouteSearch.new(_nation_grid(true))
	var free := _run(search, {"points": ends, "mode": PROBE_MODE})
	var r := _run(search, {"points": ends, "mode": PROBE_MODE, "home": "N1", "region_nation": nations})
	if not r.get("ok", false):
		_fail("a line with a way round two nations found none: %s" % [r.get("reason")])
		return
	for c in r["cells"]:
		if c.x >= 10 and c.x < 20 and c.y < 15:
			_fail("the line crosses the third nation at %s" % [c])
			break
	if float(r["cost_km"]) <= float(free["cost_km"]):
		_fail("the masked line costs %.3f, no more than the straight one's %.3f" % [r["cost_km"], free["cost_km"]])
	var wet = RouteSearch.new(_nation_grid(false, true))
	if not _run(wet, {"points": ends, "mode": PROBE_MODE, "home": "N1", "region_nation": nations}).get("ok", false):
		_fail("a line whose only way round is by sea found no route: the sea must stay passable")
	# A home island across the sea (the fixed link, spec 2): reached, its sea km priced x 10.
	var island := {}
	for j in 20:
		for i in range(10, 20):
			island[Vector2i(i, j)] = RK.WATER
	var iso := _flat_grid(30, 20, 100, island)
	var irg := PackedByteArray()
	irg.resize(30 * 20 * 2)
	for j in 20:
		for i in 30:
			irg.encode_u16((j * 30 + i) * 2, 1 if i < 10 else (0 if i < 20 else 2))
	iso["region"] = irg
	iso["region_ids"] = ["A", "E"]
	var ferry := _run(RouteSearch.new(iso), {"points": ends, "mode": PROBE_MODE, "home": "N1",
		"region_nation": {"A": "N1", "E": "N1"}})
	if not ferry.get("ok", false) or float(ferry["km"]["water"]) <= 0.0:
		_fail("a home island across the sea was not reached by a fixed link: %s" % [ferry.get("reason")])
	elif absf(float(ferry["km"]["plain"]) + float(ferry["km"]["water"]) * RK.WATER_MULT - float(ferry["cost_km"])) > 1e-3:
		_fail("the island line's sea km are not priced x %.0f: %s against cost %.3f" % [RK.WATER_MULT, ferry["km"], ferry["cost_km"]])
	var shut = RouteSearch.new(_nation_grid(false))
	var none := _run(shut, {"points": ends, "mode": PROBE_MODE, "home": "N1", "region_nation": nations})
	if none.get("ok", true) or none.get("reason", "") != "no_route":
		_fail("a line walled off by a third nation returned %s, expected no_route" % [none.get("reason")])
	var third := _run(search, {"points": [ends[0], Vector2i(15, 5), ends[1]], "mode": PROBE_MODE,
		"home": "N1", "region_nation": nations})
	if third.get("ok", true) or third.get("reason", "") != "third_nation":
		_fail("a point in a third nation returned %s, expected third_nation" % [third.get("reason")])


## Inland water is its region's (pass 2 on #547): a third nation's lake is that nation's, so the
## line does not cross it (the Swiss half of Lake Geneva); a home lake it may, at the fixed link's
## price. Grid: _nation_grid(false) with region C (columns 10-19) all water.
func _check_inland_water() -> void:
	var ends := [Vector2i(2, 5), Vector2i(27, 5)]
	var lake := _nation_grid(false)
	var q: PackedByteArray = lake["q"]
	for j in 20:
		for i in range(10, 20):
			q.encode_u16((j * 30 + i) * 2, RK.WATER)
	lake["q"] = q
	var foreign := _run(RouteSearch.new(lake), {"points": ends, "mode": PROBE_MODE, "home": "N1",
		"region_nation": {"A": "N1", "B": "N2", "C": "N3", "D": "N1"}})
	if foreign.get("ok", true) or foreign.get("reason", "") != "no_route":
		_fail("a line across a third nation's lake returned %s, expected no_route" % [foreign.get("reason")])
	var own := _run(RouteSearch.new(lake), {"points": ends, "mode": PROBE_MODE, "home": "N1",
		"region_nation": {"A": "N1", "B": "N2", "C": "N1", "D": "N1"}})
	if not own.get("ok", false) or float(own["km"]["water"]) <= 0.0:
		_fail("a line across a home lake was not built over it: %s" % [own.get("reason")])


## A request the search cannot honour ends with a reason, never a crash or a silent answer
## (pass 2 on #547): a two-nation request on a grid with no region raster cannot be masked; a
## region index past the raster's region_ids is a stale sidecar, met at a point or mid-search;
## a mode without its two figures cannot price a step.
func _check_refusals() -> void:
	var ends := [Vector2i(2, 5), Vector2i(27, 5)]
	var nations := {"A": "N1", "B": "N2", "C": "N3", "D": "N1"}
	var bare := _run(RouteSearch.new(_flat_grid(30, 20, 100, {})), {"points": ends, "mode": PROBE_MODE,
		"home": "N1", "region_nation": nations})
	if bare.get("ok", true) or bare.get("reason", "") != "no_region_raster":
		_fail("a two-nation request on a grid with no region raster returned %s, expected no_region_raster" % [bare.get("reason")])
	# km per nation asked with no raster to read them from: refused too, never an ok line that
	# names no nation (pass 1 on #560).
	var asked := _run(RouteSearch.new(_flat_grid(30, 20, 100, {})), {"points": ends, "mode": PROBE_MODE, "region_nation": nations})
	if asked.get("ok", true) or asked.get("reason", "") != "no_region_raster":
		_fail("km per nation asked of a grid with no region raster returned %s, expected no_region_raster" % [asked.get("reason")])
	var stale := _nation_grid(true)
	var rg: PackedByteArray = stale["region"]
	for j in 20:
		rg.encode_u16((j * 30 + 5) * 2, 9)
	stale["region"] = rg
	for points in [ends, [Vector2i(5, 5), ends[1]]]:
		var r := _run(RouteSearch.new(stale), {"points": points, "mode": PROBE_MODE, "home": "N1", "region_nation": nations})
		if r.get("ok", true) or r.get("reason", "") != "bad_region_raster":
			_fail("a region index past region_ids (from %s) returned %s, expected bad_region_raster" % [points[0], r.get("reason")])
	var unmasked := _run(RouteSearch.new(stale), {"points": ends, "mode": PROBE_MODE, "region_nation": nations})
	if unmasked.get("ok", true) or unmasked.get("reason", "") != "bad_region_raster":
		_fail("a region index past region_ids on a line with no home returned %s, expected bad_region_raster" % [unmasked.get("reason")])
	for mode in [{"max_grade": 0.1}, {"tunnel": 6.0}, {"max_grade": "steep", "tunnel": 6.0, "water": 10.0},
			{"max_grade": 0.1, "tunnel": 6.0}]:
		var r := _run(RouteSearch.new(_flat_grid(10, 10, 100, {})), {"points": [Vector2i(1, 1), Vector2i(8, 8)], "mode": mode})
		if r.get("ok", true) or r.get("reason", "") != "bad_mode":
			_fail("the mode %s returned %s, expected bad_mode" % [mode, r.get("reason")])


func _check_outside() -> void:
	var search = RouteSearch.new(_flat_grid(10, 10, 100, {}))
	var r := _run(search, {"points": [Vector2i(2, 2), Vector2i(12, 2)], "mode": PROBE_MODE})
	if r.get("ok", true) or r.get("reason", "") != "outside":
		_fail("a point off the grid returned %s, expected {ok: false, reason: outside}" % [r])


## The grid file: an 8-bit grey+alpha PNG whose bytes are little-endian u16 (grey the low
## byte, alpha the high one), because Godot strips a 16-bit PNG to 8 bits on load
## (drivers/png/png_driver_common.cpp, "convert 16 bit components to 8 bit"; measured on 4.7.2).
func _check_loader() -> void:
	var dir := OS.get_user_data_dir().path_join("test_route_search")
	DirAccess.make_dir_recursive_absolute(dir)
	var samples := [1, 256, 300, RK.WATER]
	var data := PackedByteArray()
	data.resize(8)
	for k in samples.size():
		data.encode_u16(k * 2, samples[k])
	var img := Image.create_from_data(2, 2, false, Image.FORMAT_LA8, data)
	var png := dir.path_join("grid.png")
	var meta := dir.path_join("grid.json")
	FileAccess.open(png, FileAccess.WRITE).store_buffer(img.save_png_to_buffer())
	FileAccess.open(meta, FileAccess.WRITE).store_string(JSON.stringify({"w": 2, "h": 2, "lon0": 5.0, "lat0": 45.0, "step": 1.0 / 60.0}))
	var errors: Array[String] = []
	var grid: Dictionary = ElevationLoader.load_grid(png, meta, errors)
	if not errors.is_empty() or grid.is_empty():
		_fail("a good grid did not load: %s" % [errors])
	else:
		for k in samples.size():
			if (grid["q"] as PackedByteArray).decode_u16(k * 2) != samples[k]:
				_fail("cell %d reads %d, written %d" % [k, grid["q"].decode_u16(k * 2), samples[k]])
		if int(grid["w"]) != 2 or float(grid["lat0"]) != 45.0:
			_fail("the grid's meta did not carry: %s" % [grid])
	# The region raster (T1b) is the same format; its sidecar adds region_ids, which carry.
	FileAccess.open(meta, FileAccess.WRITE).store_string(JSON.stringify({"w": 2, "h": 2, "lon0": 5.0, "lat0": 45.0,
		"step": 1.0 / 60.0, "region_ids": ["A", "B"]}))
	errors.clear()
	var regions: Dictionary = ElevationLoader.load_grid(png, meta, errors)
	if regions.get("region_ids", []) != ["A", "B"]:
		_fail("a region raster's region_ids did not carry: %s %s" % [regions.get("region_ids"), errors])
	# A 16-bit grey PNG (1 x 4: 1, 256, 300, 65535), which Godot would read as its high bytes.
	FileAccess.open(png, FileAccess.WRITE).store_buffer(Marshalls.base64_to_raw(
		"iVBORw0KGgoAAAANSUhEUgAAAAQAAAABEAAAAACMx4xSAAAAEUlEQVR4nGNgYGRkYNT5/x8AA5sCLuFR4VQAAAAASUVORK5CYII="))
	errors.clear()
	if not ElevationLoader.load_grid(png, meta, errors).is_empty() or errors.is_empty():
		_fail("a 16-bit grey PNG loaded without an error")
	# A meta that disagrees with the picture's size.
	FileAccess.open(png, FileAccess.WRITE).store_buffer(img.save_png_to_buffer())
	FileAccess.open(meta, FileAccess.WRITE).store_string(JSON.stringify({"w": 3, "h": 2, "lon0": 5.0, "lat0": 45.0, "step": 1.0 / 60.0}))
	errors.clear()
	if not ElevationLoader.load_grid(png, meta, errors).is_empty() or errors.is_empty():
		_fail("a meta of 3 x 2 over a 2 x 2 picture loaded without an error")
	# A step that is not a positive size (cell_of divides by it).
	for step in [0.0, -1.0 / 60.0]:
		FileAccess.open(meta, FileAccess.WRITE).store_string(JSON.stringify({"w": 2, "h": 2, "lon0": 5.0, "lat0": 45.0, "step": step}))
		errors.clear()
		if not ElevationLoader.load_grid(png, meta, errors).is_empty() or errors.is_empty():
			_fail("a grid of step %s loaded without an error" % step)
	errors.clear()
	if not ElevationLoader.load_grid(dir.path_join("missing.png"), meta, errors).is_empty() or errors.is_empty():
		_fail("a missing grid file loaded without an error")


func _fail(message: String) -> void:
	_failures.append(message)


func _report() -> void:
	for message in _failures:
		printerr("FAIL: %s" % message)
	if _failures.is_empty():
		print("test_route_search: all checks passed")
	quit(1 if not _failures.is_empty() else 0)


## OPEN WATER IS NEVER CHEAPER THAN A TUNNEL (the parent's ruling, 2026-12-10): a fixed link
## costs more a km than a base tunnel, so a line must not cross a strait to dodge a mountain.
## Per mode of data/network/modes.json, the same crossing priced twice: a barrier column of
## open water, then one of rock too steep to climb (it tunnels). Water costs at least as much.
func _check_water_never_cheaper() -> void:
	var modes := {"errors": [] as Array[String], "line_modes": {}}
	NetworkLoader.load_modes(modes, "res://data/network/modes.json")
	if not modes["errors"].is_empty():
		_fail("the mode table did not load: %s" % [modes["errors"]])
		return
	var wet := {}
	var rock := {}
	for j in 7:
		wet[Vector2i(5, j)] = RK.WATER
		rock[Vector2i(5, j)] = 4000
	for mode_id in LK.MODES:
		var mode := Lines.search_mode(modes, mode_id)
		var by_water := _run(RouteSearch.new(_flat_grid(11, 7, 100, wet)), {"points": [Vector2i(0, 3), Vector2i(10, 3)], "mode": mode})
		var by_tunnel := _run(RouteSearch.new(_flat_grid(11, 7, 100, rock)), {"points": [Vector2i(0, 3), Vector2i(10, 3)], "mode": mode})
		if float(by_tunnel["km"]["tunnel"]) <= 0.0 or float(by_water["km"]["water"]) <= 0.0:
			_fail("%s: the staged crossings did not cross (tunnel %s, water %s)" % [mode_id, by_tunnel["km"], by_water["km"]])
		elif float(by_water["cost_km"]) < float(by_tunnel["cost_km"]):
			_fail("%s crosses water for %.3f, cheaper than tunnelling for %.3f" % [mode_id, by_water["cost_km"], by_tunnel["cost_km"]])
