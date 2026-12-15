extends SceneTree

## Headless test: godot --headless --script res://tests/test_panel_charts.gd
## Non-zero exit on any failure.
##
## V5.2-0a, the charts on the five first panels, in the real game. On a new game a
## term chart has no line and says it fills in; after real months (the console's
## `skip`, WorldMonth.tick_month() itself) the Overview draws its four lines over
## the term, the Economy its three, the Budget one
## stacked share that adds up to the whole of spending, and the Legislature the
## assembly by party with the majority marked.
##
## V5.2 b+ (gate b: "les graphiques m'aident ... pourrai s'etendre a d'autres
## panneaux"): the Budget also draws revenue against spending over the term (Regions'
## share-of-output bars left at screen 6) -- every value the history's or the state's,
## never computed here. The Society tab draws its own charts: test_approval_record.gd.

const ChartLine = preload("res://src/ui/chart_line.gd")
const ChartStack = preload("res://src/ui/chart_stack.gd")
const ChartHemicycle = preload("res://src/ui/chart_hemicycle.gd")
const ElectionK = preload("res://src/sim/election_constants.gd")
const ChartBars = preload("res://src/ui/chart_bars.gd")

## Which of main.gd's panels each window id is.
const PANELS := {"economy": "_economy_panel", "legislature": "_law_panel", "region": "_region_panel"}

var _failures: Array[String] = []
var _main
var _frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


## Under interface size 1.0 a stroke of width 1 is under one device pixel: at 0.75 it covers no pixel row at one
## position in four and is not drawn. Width -1 is always one pixel. Headless draws nothing, so every chart's source is
## read instead. Blind to a width passed by name, a call over two lines, a 1 px filled rect, and a chart in a file not
## named chart_*, growth_* or approval_*.
func _check_hairlines() -> void:
	var thin := RegEx.create_from_string("(?m)draw_(line|rect|dashed_line)\\(.*, (1(\\.0+)?|0\\.\\d+)(, [\\d.]+)?\\)\\s*(#.*)?$")
	var charts: Array = Array(DirAccess.get_files_at("res://src/ui")).filter(func(f: String) -> bool:
		return f.ends_with(".gd") and (f.begins_with("chart_") or f.begins_with("growth_")
			or f.begins_with("approval_")))
	if charts.size() < 15:
		_fail("only %d chart files found to scan" % charts.size())
	for file: String in charts:
		for found in thin.search_all(FileAccess.get_file_as_string("res://src/ui/" + file)):
			_fail("%s draws a stroke that can vanish: %s" % [file, found.get_string()])


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_main._windows.open("economy")
		5:
			_check_hairlines()
			_check_fresh()
			var console = _console()
			if console != null:
				console.run_command("skip 4")
			_main._windows.open("economy")
		9:
			_check_lines("economy", 3)
			_check_revenue_against_spending()
			_check_year_lines()
			_check_growth_door()
			_main._windows.open("legislature")
		13:
			pass
		15:
			_check_seats()
			_main._windows.open("region")
		17:
			_check_regions()
			_load_a_twin()
		20:
			_check_the_twin()
			_finish()
			return true
	return false


func _console():
	for child in _main.get_children():
		if child.has_method("run_command"):
			return child
	_fail("the game scene has no dev console to skip months with")
	return null


func _charts(id: String) -> Node:
	var panel: Node = _main.get(PANELS[id])
	return panel.find_child("Charts", true, false) if panel != null else null


func _all(node: Node, script: Script) -> Array:
	var out: Array = []
	if node.get_script() == script:
		out.append(node)
	for child in node.get_children():
		out.append_array(_all(child, script))
	return out


func _check_fresh() -> void:
	var charts := _charts("economy")
	if charts == null:
		_fail("the economy has no charts")
		return
	if _main._state.history.size() >= 2:
		return  # a new game with history already: nothing to say about the empty case
	for line in _all(charts, ChartLine):
		# Today's point alone, with its figure, is no line (R2: today's figures stand from the first day).
		if line.has_line() and not (line._dot != "" and line._count() == 1):
			_fail("a new game drew a term line from %d month(s)" % _main._state.history.size())


func _check_lines(id: String, want: int) -> void:
	var charts := _charts(id)
	if charts == null:
		_fail("%s has no charts" % id)
		return
	var lines := _all(charts, ChartLine)
	var drawn := 0
	for line in lines:
		if line.has_line():
			drawn += 1
	if lines.size() != want or drawn != want:
		_fail("%s holds %d line charts, %d with a line, after four months (want %d)" % [id, lines.size(), drawn, want])


## Public finances draws the month's revenue against its spending as two bars with the gap outlined (R1: the term's
## two flat lines left), the history's last month, never computed here.
func _check_revenue_against_spending() -> void:
	var flows: Array = _all(_main._economy_panel, ChartBars).filter(func(c) -> bool: return c._rows.size() == 2)
	var last: Dictionary = _main._state.history[-1]
	if flows.size() != 1:
		_fail("the economy has no revenue-against-spending bars (%d two-row bar charts)" % flows.size())
		return
	var ends := [float(flows[0]._rows[0]["value"]), float(flows[0]._rows[1]["value"])]
	if absf(ends[0] - float(last["total_revenue_pct_gdp"])) > 1e-9 or absf(ends[1] - float(last["total_spending_pct_gdp"])) > 1e-9:
		_fail("the revenue-against-spending bars read %s, not the history's revenue and spending" % [ends])
	if not flows[0]._gap:
		_fail("the revenue-against-spending bars do not mark the gap")


## Each chart sheet draws one year (thirteen months, N3) of its measure in the text colour, ending at the history's last.
func _check_year_lines() -> void:
	var keys := ["growth_annual_pct", "unemployment_pct", "debt_to_gdp_pct"]
	var lines := _all(_charts("economy"), ChartLine)
	for i in keys.size():
		var values: PackedFloat64Array = lines[i]._series[0]["values"]
		if values.size() > 13 or absf(values[-1] - float(_main._state.history[-1][keys[i]])) > 1e-9:
			_fail("the %s chart draws %d months ending at %s" % [keys[i], values.size(), values[-1]])
		if not lines[i]._ink:
			_fail("the %s chart is not in the text colour" % keys[i])


## The growth block's table reads the game's own month, and its first door (the trend's,
## to Finances) opens that screen through the window manager.
func _check_growth_door() -> void:
	var last: Dictionary = _main._state.history[-1]
	if last.get("growth_terms", {}).is_empty():
		_fail("the game's history carries no growth terms")
		return
	var charts := _charts("economy")
	var rows: Array = charts.find_children("*", "HBoxContainer", true, false).filter(
		func(n: Node) -> bool: return n.get_meta("term", "") == "trend")
	if rows.size() != 1:
		_fail("the economy has no long-run trend row (%d)" % rows.size())
		return
	var doors: Array = rows[0].find_children("*", "Button", true, false)
	if doors.is_empty():
		_fail("the long-run trend row has no door")
		return
	doors[0].pressed.emit()
	if not _main._windows.open_ids().has("finances"):
		_fail("the trend's door did not open Finances: %s is open" % [_main._windows.open_ids()])


## Regions: the share-of-output bars left the tab at screen 6 (Gameplay's regions brief,
## section 3's cut list): the region's own sheet and the map say where it stands.
func _check_regions() -> void:
	var charts := _charts("region")
	if charts != null and not _all(charts, ChartBars).is_empty():
		_fail("the regions tab still draws the share-of-output bars")


func _check_seats() -> void:
	# V5.3 screen 4: the chamber left the page; it is the forecast bar's hover (law_seats_tip.gd).
	if _charts("legislature") != null:
		_fail("the Bills tab still draws the chamber on the page")
	var tip: Control = preload("res://src/ui/law_seats_tip.gd").build(_main._law_panel)
	# R6: the assembly is a hemicycle, one dot per seat.
	var stacks := _all(tip, ChartHemicycle)
	if stacks.size() != 1 or not stacks[0].has_marker():
		_fail("the hovered chamber has no hemicycle with its majority marked")
		tip.free()
		return
	var ns = _main._state.player()
	# Seated left to right as an assembly sits: the economic axis plus half the
	# social one (ElectionK.SLOT_POSITION); a party keeps its colour whatever its seat.
	var slot := {}
	for party in _main._loader.parties.get(String(ns.id), []):
		slot[String(party.party_name)] = String(party.ideology_slot)
	var last := -INF
	for p in stacks[0]._parts:
		var pos: Dictionary = ElectionK.SLOT_POSITION[slot[String(p["label"])]]
		var x := float(pos["economic"]) + float(pos["social"]) / 2.0
		if x < last:
			_fail("the hemicycle seats %s right of a party further right" % p["label"])
		last = x
	var seats := 0.0
	for p in stacks[0]._parts:
		seats += float(p["value"])
	if int(seats) != int(ns.assembly_seats):
		_fail("the seat share counts %d seats, the assembly has %d" % [int(seats), ns.assembly_seats])
	tip.free()


## QA on #93: a load swaps the panel's state for another game; one with the same
## history length and term month must still redraw. A twin of this game, its
## unemployment set to 30 in every month, loaded the way main.gd does (setup() on the
## kept panel), must show 30 at the line's end.
func _load_a_twin() -> void:
	var twin = _main._state.get_script().from_dict(_main._state.to_dict())
	for entry in twin.history:
		entry["unemployment_pct"] = 30.0
	_main._economy_panel.setup(twin, _main._loader)
	_main._windows.open("economy")


func _check_the_twin() -> void:
	var charts := _charts("economy")
	for line in _all(charts, ChartLine):
		if String(line._series[0]["label"]) == "Unemployment":
			var values: PackedFloat64Array = line._series[0]["values"]
			if values.is_empty() or absf(values[-1] - 30.0) > 1e-9:
				_fail("after loading a game of the same length the Unemployment line still ends at %s, not the loaded 30" % [values[-1] if not values.is_empty() else "nothing"])
			return
	_fail("the economy has no Unemployment line after a load")


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_panel_charts: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
