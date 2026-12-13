extends SceneTree

## V5.4e S3a's measured player case: what an open line does to France over a term, in the
## game's own tick order. Dev only, never shipped.
##
##   APPDATA="$(mktemp -d)" godot --headless --path . --script res://tools/line_effect_probe.gd -- [--months=60]
##   ... -- --timing    (#570 pass 2: a 10-stop and a 20-stop line opening at once, hand km;
##                       links(), the table update and its parts, against a full build)
##   ... -- --units     (#570 pass 3: each unit of the month a section opens, Toulouse and a
##                       20-stop line, packed into frames by month_runner.gd's own rule)
##   ... -- --payoff    (S3b-1, docs/design/v5.4e-line-payoff.md section 4: what each line
##                       pays its nation, the constant N1 implies, the check against the
##                       Spine's rate per point of GDP, and every nation paid)
##   ... -- --whatif    (S3b-2: the what-if of src/sim/line_whatif.gd, start() and each unit
##                       timed, packed into frames by month_runner.gd's budget: the UI path)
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
const LinePayoffK = preload("res://src/sim/lines_constants.gd")
const LinePayoff = preload("res://src/sim/line_payoff.gd")
const LineWhatIf = preload("res://src/sim/line_whatif.gd")

## [name, home, mode, stops]: N1's anchor first, the control second (spec section 4).
const PAYOFF_CASES := [
	["Bordeaux-Toulouse high speed (N1)", "FRA", "high_speed", ["FRI_bordeaux", "FRJ_toulouse"]],
	["Paris-Lyon high speed (control)", "FRA", "high_speed", ["FR1_paris", "FRK_lyon"]],
	["Paris-Bordeaux-Toulouse high speed", "FRA", "high_speed", ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"]],
	["Le Havre-Caen-Rennes rail", "FRA", "rail", ["FRD_le_havre", "FRD_caen", "FRH_rennes"]],
	["Munich-Berlin high speed", "DEU", "high_speed", ["DE2_munich", "DE2_nuremberg", "DEG_erfurt", "DED_leipzig", "DE3_berlin"]],
	["Hamburg-Hannover high speed", "DEU", "high_speed", ["DE6_hamburg", "DE9_hannover"]],
	["London-Birmingham high speed", "GBR", "high_speed", ["UKI_london", "UKG_birmingham"]],
	["Manchester-Leeds rail", "GBR", "rail", ["UKD_manchester", "UKE_leeds"]],
	["Warsaw-Krakow high speed", "POL", "high_speed", ["PL91_warsaw", "PL21_krakow"]],
	["Warsaw-Poznan high speed", "POL", "high_speed", ["PL91_warsaw", "PL71_lodz", "PL41_poznan"]],
]
## The Spine's rate, points of growth a year per point of GDP spent: 0.30 for 0.19 x 8 years.
const SPINE_PER_POINT := 0.30 / (0.19 * 96.0 / 12.0)

const CASES := [
	["Bordeaux-Toulouse high speed", "high_speed", ["FRI_bordeaux", "FRJ_toulouse"]],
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
	if OS.get_cmdline_user_args().has("--payoff"):
		for c in PAYOFF_CASES:
			_payoff(String(c[0]), String(c[1]), _row(String(c[2]), c[3], String(c[1])))
		quit(0)
		return
	if OS.get_cmdline_user_args().has("--whatif"):
		_whatif("Paris-Bordeaux-Toulouse high speed", _row("high_speed", CASES[2][2]))
		_whatif("20 stops high speed, hand km", _hand_row(20))
		quit(0)
		return
	if units:
		_units("Paris-Bordeaux-Toulouse high speed", _row("high_speed", CASES[2][2]))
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
func _row(mode: String, stops: Array, home: String = "FRA") -> Dictionary:
	var sections: Array = []
	for i in range(1, stops.size()):
		var a: Vector2 = _city[stops[i - 1]]
		var b: Vector2 = _city[stops[i]]
		var h: int = _search.start({"points": [_search.city_cell(a.x, a.y, home, _rn), _search.city_cell(b.x, b.y, home, _rn)],
			"mode": Lines.search_mode(_loader, mode), "home": home, "region_nation": _rn})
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
	var out := {"timing": timing, "lines": state.region_graph.get("lines", []), "regions": {},
		"gdp": float(ns.gdp_eur_bn), "paid": ns.line_potential_target_pct}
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
	print("France's lines pay %.4f pp/yr; GDP at the end %.1f > %.1f bn (%+.3f %%)" % [tip["paid"], base["gdp"], tip["gdp"],
		100.0 * (tip["gdp"] / base["gdp"] - 1.0)])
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


## --whatif: start() then every unit, each timed, on a game whose table is warm (the month's
## Access step leaves it so); frames packed as the runner packs them: units while the
## frame's time plus the unit's own stays inside FRAME_BUDGET_USEC, at least one a frame.
## Headless on a shared CPU: an upper bound.
func _whatif(name: String, row: Dictionary) -> void:
	var state = GameState.new_game(_loader, "FRA")
	Net.warm(state.region_graph)
	var t := Time.get_ticks_usec()
	var job: Dictionary = LineWhatIf.start(state, _loader, state.player(), row)
	var start_us := Time.get_ticks_usec() - t
	var us: Array = []
	while not LineWhatIf.done(job):
		t = Time.get_ticks_usec()
		LineWhatIf.run_unit(job)
		us.append(Time.get_ticks_usec() - t)
	var worst := start_us
	var frames := 1
	var i := 0
	while i < us.size():
		var spent := 0
		var n := 0
		while i < us.size() and (n == 0 or spent + int(us[i]) <= MonthRunner.FRAME_BUDGET_USEC):
			spent += int(us[i])
			n += 1
			i += 1
		worst = maxi(worst, spent)
		frames += 1
	var sorted := us.duplicate()
	sorted.sort()
	var total := start_us
	for u in us:
		total += int(u)
	var o: Array = job["result"].get("openings", [])
	print("%s: %d openings; start() %.1f ms, %d units, max unit %.1f ms (the last, the answer: %.1f ms), %d frames, worst frame %.1f ms, total %.0f ms; first opening buys %s pp, %d pairs" % [
		name, o.size(), start_us / 1000.0, us.size(), sorted[-1] / 1000.0, us[-1] / 1000.0, frames, worst / 1000.0,
		total / 1000.0, o[0]["growth_pct"] if not o.is_empty() else 0.0, (o[0]["pairs"] as Array).size() if not o.is_empty() else 0])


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


## --payoff: `row` voted for `home` and every section opened at once, then one relink, on a
## fresh game. The nation's rise of its mean ln(raw potential) is its payoff over the shipped
## constant; N1 (+0.06 pp a year per 10 bn of quote) names the constant this line implies.
func _payoff(name: String, home: String, row: Dictionary) -> void:
	if row.is_empty():
		return
	var state = GameState.new_game(_loader, home)
	Net.warm(state.region_graph)
	var r := row.duplicate(true)
	r["quote"] = UnitPrice.quote(state, state.player(), _loader, r)
	var quote_bn := float(r["quote"].get("estimate_eur_m", 0.0)) / 1000.0
	var p := UnitBuild.open(state, state.player(), _loader, r)
	p["state"] = UK.STATE_DONE
	p["months_left"] = 0
	for s in p["sections"]:
		s["state"] = LK.SECTION_DONE
	# Every nation's rise, read the way the relink reads the payers', so a neighbour's
	# unpaid gain stays measurable (Design's ruling on #578, options A and C).
	var all := LinePayoff.shares(state, state.nations.keys())
	var was := LinePayoff.read(state.region_graph, all)
	LineLinks.relink(state, _loader)
	var now := LinePayoff.read(state.region_graph, all)
	var ns = state.player()
	var rise: float = ns.line_worth_pct / LinePayoffK.LINE_GROWTH_PER_LN
	var points := 100.0 * quote_bn / float(ns.gdp_eur_bn)
	var implied: float = 0.006 * quote_bn / rise if rise > 0.0 else INF
	print("\n%s (%s): quote %.2f bn = %.3f pt of GDP; rise %.6f; pays %.4f pp/yr at k=%.3f; N1 implies k=%.3f; per pt of GDP %.4f (Spine %.4f)" % [
		name, home, quote_bn, points, rise, ns.line_worth_pct, LinePayoffK.LINE_GROWTH_PER_LN, implied,
		ns.line_worth_pct / points if points > 0.0 else 0.0, SPINE_PER_POINT])
	var credits: Array = []
	for region_id in ns.line_gain_by_region:
		credits.append([String(region_id), float(ns.line_gain_by_region[region_id])])
	credits.sort_custom(func(a, b): return a[1] > b[1])
	print("  regions credited (pp/yr): %s" % [", ".join(credits.slice(0, 6).map(func(c): return "%s %+.4f" % c))])
	var others: Array = []
	var paid: Array = []
	for id in all:
		if id == home:
			continue
		if state.nations[id].line_worth_pct != 0.0:
			paid.append(id)
		var w: Dictionary = all[id]
		var weighted := 0.0
		var total := 0.0
		for region_id in w:
			total += float(w[region_id])
			if was[id].has(region_id) and now[id].has(region_id):
				weighted += float(w[region_id]) * maxf(float(now[id][region_id]) - float(was[id][region_id]), 0.0)
		if weighted > 0.0:
			others.append([String(id), LinePayoffK.LINE_GROWTH_PER_LN * weighted / total])
	others.sort_custom(func(a, b): return a[1] > b[1])
	print("  other nations' rise, as pp/yr were it paid (not paid): %s" % [
		", ".join(others.slice(0, 6).map(func(c): return "%s %.4f" % c)) if not others.is_empty() else "none"])
	print("  other nations actually paid: %s" % ["none" if paid.is_empty() else ", ".join(paid)])
