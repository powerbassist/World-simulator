extends SceneTree

## V5.4e S3a's measured player case: what an open line does to France over a term, in the
## game's own tick order. Dev only, never shipped.
##
##   APPDATA="$(mktemp -d)" godot --headless --path . --script res://tools/line_effect_probe.gd -- [--months=60]
##   ... -- --timing    (#570 pass 2: a 10-stop and a 20-stop line opening at once, hand km;
##                       links(), the table update and its parts, against a full build)
##   ... -- --units     (#570 pass 3: each unit of the month a section opens, Toulouse and a
##                       20-stop line, packed into frames by month_runner.gd's own rule)
##
## Each case is a real route search stop to stop (the line draft's sections), voted through
## UnitBuild.open and inserted at month 1 THROUGH WorldMonth's step hook, before the Units
## step, with every section open and the programme done (paid: no capital bill, so the
## only difference from the base run is the network: a line reserves no Union share and
## moves no bloc at the vote, UnitEnvelope.reserve and UnitBuild.blocs). The Units step then relinks it. Per
## French region: the network's hours from Paris, the accessibility index, GDP growth over
## the run and unemployment at its end, each against the same run with no line. The
## index is normalised to an output-weighted mean of 1 per nation, so the linked regions
## rise and the rest fall: read the regions, not the national sum.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const Regions = preload("res://src/sim/regions.gd")
const Net = preload("res://src/sim/network.gd")
const RouteSearch = preload("res://src/sim/route_search.gd")
const ElevationLoader = preload("res://src/core/loaders/elevation_loader.gd")
const Lines = preload("res://src/sim/lines.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")
const LineLinks = preload("res://src/sim/line_links.gd")
const Travel = preload("res://src/sim/diplomacy_travel.gd")
const NK = preload("res://src/sim/network_constants.gd")
const MonthRunner = preload("res://src/ui/month_runner.gd")

const CASES := [
	["Paris-Lyon high speed", "high_speed", ["FR1_paris", "FRK_lyon"]],
	["Paris-Bordeaux-Toulouse high speed", "high_speed", ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"]],
	["Le Havre-Caen-Rennes rail", "rail", ["FRD_le_havre", "FRD_caen", "FRH_rennes"]],
]

var _loader
var _search
var _rn := {}
var _city := {}


func _init() -> void:
	var months := 60
	var timing := false
	var units := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--months="):
			months = int(arg.get_slice("=", 1))
		timing = timing or arg == "--timing"
		units = units or arg == "--units"
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty() or not _grid():
		printerr("line_effect_probe: load failed %s" % [_loader.errors])
		quit(1)
		return
	if units:
		_units("Paris-Bordeaux-Toulouse high speed", _row("high_speed", CASES[1][2]))
		_units("20 stops high speed, hand km", _hand_row(20))
		quit(0)
		return
	if timing:
		_timing(10)
		_timing(20)
		quit(0)
		return
	Net.warm(_loader.region_graph)
	var base := _run(null, months)
	print("line_effect_probe: %d months from the scenario start, FRA" % months)
	for c in CASES:
		var row := _row(String(c[1]), c[2])
		if row.is_empty():
			quit(1)
			return
		Net.warm(_loader.region_graph)  # the game's case: the content table warm, a line opens
		var tip := _run(row, months)
		_report(String(c[0]), row, base, tip)
	quit(0)


func _grid() -> bool:
	var errors: Array[String] = []
	var grid := ElevationLoader.load_grid("res://data/network/elevation_1m.png", "res://data/network/elevation_1m.json", errors)
	var regions := ElevationLoader.load_grid("res://data/network/regions_1m.png", "res://data/network/regions_1m.json", errors)
	if not errors.is_empty():
		return false
	grid["region"] = regions["q"]
	grid["region_ids"] = regions["region_ids"]
	_search = RouteSearch.new(grid)
	for nation_id in _loader.regions:
		for r in _loader.regions[nation_id]:
			_rn[String(r.id)] = String(nation_id)
			for c in r.cities:
				_city[c.id] = c.lonlat
	return true


## The bill row a draft of `stops` makes: one routed stretch per section.
func _row(mode: String, stops: Array) -> Dictionary:
	var sections: Array = []
	for i in range(1, stops.size()):
		var a: Vector2 = _city[stops[i - 1]]
		var b: Vector2 = _city[stops[i]]
		var h: int = _search.start({"points": [_search.city_cell(a.x, a.y, "FRA", _rn), _search.city_cell(b.x, b.y, "FRA", _rn)],
			"mode": Lines.search_mode(_loader, mode), "home": "FRA", "region_nation": _rn})
		while not _search.step(h, 1000000000):
			pass
		var r: Dictionary = _search.result(h)
		if not bool(r.get("ok", false)):
			printerr("line_effect_probe: no route %s-%s: %s" % [stops[i - 1], stops[i], r.get("reason")])
			return {}
		var items: Array = []
		for item in r["items"]:
			items.append({"kind": item["kind"], "km": item.get("km", 0.0), "class": item.get("class", "")})
		sections.append({"from": stops[i - 1], "to": stops[i], "km": r["km"], "items": items,
			"km_region": r["km_region"], "km_nation": r["km_nation"]})
	return {"kind": LK.KIND_LINE, "type": mode, "op": UK.OP_BUILD, "path": [0, 0], "sections": sections}


## One run; `row` is voted and opened through the hook before month 1's Units step.
func _run(row, months: int) -> Dictionary:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var start: Dictionary = ns.region_gdp_eur_bn.duplicate()
	var timing := {"units_ms": 0, "rows": 0}
	var units_at := [0, {}]
	for m in months:
		var hook := func(step: String, after: bool, _report: Dictionary) -> void:
			if step != "Units":
				return
			if not after:
				units_at[0] = Time.get_ticks_usec()
				units_at[1] = Net._matrix_rows
				if m == 0 and row != null:
					_open(state, row)
			elif m == 0:
				timing["units_ms"] = (Time.get_ticks_usec() - units_at[0]) / 1000
				for id in Net._matrix_rows:
					timing["rows"] += 0 if is_same(Net._matrix_rows[id], units_at[1].get(id)) else 1
		WorldMonth.tick_month(state, _loader, hook)
	var list: Array = state.regions["FRA"]
	var access := Regions.accessibility_for(ns, list, state.region_graph)
	var sites: Dictionary = state.project_sited_pct.get("FRA", {})
	var out := {"timing": timing, "lines": state.region_graph.get("lines", []), "regions": {}}
	for r in list:
		var id := String(r.id)
		out["regions"][id] = {"hours": Net.hours_between(state.region_graph, "FR1", id), "access": float(access.get(id, 0.0)),
			"growth": 100.0 * (float(ns.region_gdp_eur_bn[id]) / float(start[id]) - 1.0),
			"unemp": Regions.unemployment_pct(ns, list, id, access, sites)}
	return out


func _open(state, row: Dictionary) -> void:
	var r := row.duplicate(true)
	r["quote"] = UnitPrice.quote(state, state.player(), _loader, r)
	var p := UnitBuild.open(state, state.player(), _loader, r)
	p["state"] = UK.STATE_DONE
	p["months_left"] = 0
	for s in p["sections"]:
		s["state"] = LK.SECTION_DONE


func _report(name: String, row: Dictionary, base: Dictionary, tip: Dictionary) -> void:
	var km: Array = []
	for s in row["sections"]:
		var total := 0.0
		for c in s["km"]:
			total += float(s["km"][c])
		km.append("%.0f" % total)
	print("\n%s: sections %s km; month-1 Units step %d ms, %d table rows recomputed; links %s" % [name, ", ".join(km),
		int(tip["timing"]["units_ms"]), int(tip["timing"]["rows"]), tip["lines"]])
	print("region | h from FR1 base>tip | access base>tip (d) | growth %% base>tip (d pp) | unemp %% base>tip (d pp)")
	var ids: Array = (base["regions"] as Dictionary).keys()
	ids.sort()
	for id in ids:
		var b: Dictionary = base["regions"][id]
		var t: Dictionary = tip["regions"][id]
		print("%s | %.2f>%.2f | %.4f>%.4f (%+.4f) | %.3f>%.3f (%+.3f) | %.3f>%.3f (%+.3f)" % [id,
			b["hours"], t["hours"], b["access"], t["access"], t["access"] - b["access"],
			b["growth"], t["growth"], t["growth"] - b["growth"], b["unemp"], t["unemp"], t["unemp"] - b["unemp"]])


## #570 pass 2, TAKE 2 and finding 5: a line of `n` stops through French cities (in the
## regions' file order, city k of each in turn, hand km = great circle x 1.2), every section open, at once.
func _timing(n: int) -> void:
	var stops: Array = []
	for k in 8:  # round the regions: city k of each, so consecutive stops change region
		for r in _loader.regions["FRA"]:
			if stops.size() < n and r.cities.size() > k:
				stops.append(r.cities[k])
	var sections: Array = []
	for i in range(1, stops.size()):
		var km := Travel.haversine_km(stops[i - 1].lonlat, stops[i].lonlat) * 1.2
		sections.append({"from": stops[i - 1].id, "to": stops[i].id, "items": [], "km_region": {}, "km_nation": {"FRA": km},
			"km": {"plain": km, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0}})
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	_open(state, {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": [0, 0], "sections": sections})
	var t := Time.get_ticks_usec()
	var rows := LineLinks.links(state, _loader)
	var links_ms := (Time.get_ticks_usec() - t) / 1000.0
	var base: Dictionary = state.region_graph
	var g := LineLinks.graph_for(state, _loader)
	t = Time.get_ticks_usec()
	var touched := {}
	for row in rows:
		Net._touched(Net._matrix_rows, String(row[0]), String(row[1]), float(row[2]) * NK.V_REF, touched)
	var scan_ms := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	Net.extend(base, g)
	var extend_ms := (Time.get_ticks_usec() - t) / 1000.0
	var updated: Dictionary = Net._matrix_rows
	t = Time.get_ticks_usec()
	Net._foreign_graph = {}
	Net._foreign_rows = {}
	Net._foreign_part(g)
	var foreign_ms := (Time.get_ticks_usec() - t) / 1000.0
	Net.forget(g)
	t = Time.get_ticks_usec()
	Net.warm(g)
	var full_ms := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	state.region_graph = g
	LineLinks.relink(state, _loader)  # a month with nothing new: links() and the compare
	var quiet_ms := (Time.get_ticks_usec() - t) / 1000.0
	print("%d stops, %d links: links() %.1f ms; extend %.0f ms (%d of %d rows recomputed; touched scan %.1f ms, foreign part %.0f ms); full build %.0f ms; bit-equal %s; a quiet month's relink %.1f ms" % [
		stops.size(), rows.size(), links_ms, extend_ms, touched.size(), updated.size(), scan_ms, foreign_ms, full_ms,
		updated == Net._matrix_rows, quiet_ms])


## The N-stop line of --timing: city k of each French region in turn, hand km.
func _hand_row(n: int) -> Dictionary:
	var stops: Array = []
	for k in 8:
		for r in _loader.regions["FRA"]:
			if stops.size() < n and r.cities.size() > k:
				stops.append(r.cities[k])
	var sections: Array = []
	for i in range(1, stops.size()):
		var km := Travel.haversine_km(stops[i - 1].lonlat, stops[i].lonlat) * 1.2
		sections.append({"from": stops[i - 1].id, "to": stops[i].id, "items": [], "km_region": {}, "km_nation": {"FRA": km},
			"km": {"plain": km, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0}})
	return {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": [0, 0], "sections": sections}


## --units: a quiet month first (the runner's remembered cost per unit key), then the month
## the line opens, every unit timed; frames packed by month_runner.gd's rule (run units
## while the frame's time plus the key's remembered cost stays inside its budget, at least
## one a frame). Headless and on a shared CPU: an upper bound.
func _units(name: String, row: Dictionary) -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var quiet := _timed_month(state, {})
	var cost := {}
	for u in quiet:
		cost[u["key"]] = u["us"]
	var opening := _timed_month(state, row)
	var at := WorldMonth.STEPS.find("Units")
	var step_us: Array = []
	for u in opening:
		if u["step"] == at:
			step_us.append(u["us"])
	var sorted := step_us.duplicate()
	sorted.sort()
	var total := 0
	for us in step_us:
		total += us
	var p95: int = sorted[mini(sorted.size() - 1, int(ceil(0.95 * sorted.size())) - 1)]
	var frames := _pack(opening, cost.duplicate(), at)
	var quiet_frames := _pack(quiet, cost.duplicate(), at)
	print("%s: Units step %d units, max %.1f ms, p95 %.1f ms, total %.0f ms; %d frames for the step, at most %d units a frame; worst frame of the month %.1f ms (the step's %.1f ms), a quiet month's %.1f ms; whole month %.0f ms" % [
		name, step_us.size(), sorted[-1] / 1000.0, p95 / 1000.0, total / 1000.0, frames["step_frames"], frames["step_most"],
		frames["worst"] / 1000.0, frames["step_worst"] / 1000.0, quiet_frames["worst"] / 1000.0, frames["sum"] / 1000.0])


func _timed_month(state, row: Dictionary) -> Array:
	var month := WorldMonth.begin(state, _loader)
	var at := WorldMonth.STEPS.find("Units")
	var out: Array = []
	while not WorldMonth.done(month):
		if not row.is_empty() and month.step == at and not month.running:
			_open(state, row)
			row = {}
		var key := WorldMonth.unit_key(month)
		var step: int = month.step
		var t := Time.get_ticks_usec()
		WorldMonth.run_unit(month)
		out.append({"key": key, "step": step, "us": Time.get_ticks_usec() - t})
	return out


func _pack(units: Array, cost: Dictionary, at: int) -> Dictionary:
	var out := {"worst": 0, "step_worst": 0, "step_frames": 0, "step_most": 0, "sum": 0}
	var i := 0
	while i < units.size():
		var spent := 0
		var n := 0
		var in_step := false
		while i < units.size():
			if n > 0 and spent + int(cost.get(units[i]["key"], 0)) > MonthRunner.FRAME_BUDGET_USEC:
				break
			spent += int(units[i]["us"])
			in_step = in_step or units[i]["step"] == at
			cost[units[i]["key"]] = units[i]["us"]
			n += 1
			i += 1
		out["sum"] += spent
		out["worst"] = maxi(out["worst"], spent)
		if in_step:
			out["step_frames"] += 1
			out["step_most"] = maxi(out["step_most"], n)
			out["step_worst"] = maxi(out["step_worst"], spent)
	return out
