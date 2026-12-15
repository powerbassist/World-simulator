extends SceneTree

## V5.4d card I2: the line being drawn (src/ui/line_draft.gd) -- its points, one route
## search per stretch run in slices, and the bill row it hands to Lines. On the real grid.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Region = preload("res://src/core/region.gd")
const Lines = preload("res://src/sim/lines.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const LineDraft = preload("res://src/ui/line_draft.gd")

var _loader
var _grid: Dictionary
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	var errors: Array[String] = []
	_grid = LineDraft.load_grid(errors)
	if not _loader.errors.is_empty() or not errors.is_empty():
		_failures.append("data did not load: %s %s" % [_loader.errors, errors])
		_finish()
		return
	_test_two_cities_make_one_section()
	_test_a_slice_stops_at_its_budget()
	_test_a_dragged_pass_stays_a_pass()
	_test_the_latest_drag_wins()
	_test_no_route_to_corsica()
	_test_departed_paths_are_dropped()
	_test_a_stop_splits_and_a_pass_does_not()
	_test_a_line_must_end_in_a_city()
	_test_a_point_outside_the_nation_is_refused()
	_test_a_city_drafts_from_home_land()
	_test_undo_puts_a_move_back()
	_test_the_row_is_tabled()
	_test_the_way_back_is_the_same_line()
	_test_two_cities_in_one_cell_are_no_line()
	_finish()


func _draft():
	var state = GameState.new_game(_loader, "FRA")
	return LineDraft.new(_loader, state, _grid)


func _trace(draft) -> void:
	var slices := 0
	while not draft.step(8000) and slices < 5000:
		slices += 1
	_check(not draft.tracing(), "the search finishes")


func _city(name: String) -> String:
	for region in _loader.regions["FRA"]:
		for city in region.cities:
			if String(city.city_name) == name:
				return String(city.id)
	_failures.append("no city %s" % name)
	return ""


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures.append(what)


func _test_two_cities_make_one_section() -> void:
	var draft = _draft()
	_check(draft.add_city(_city("Lyon")), "Lyon is taken")
	_check(draft.row().is_empty(), "one city is no line")
	_check(draft.add_city(_city("Grenoble")), "Grenoble is taken")
	_check(draft.row().is_empty() and draft.tracing(), "no row while the stretch is traced")
	_trace(draft)
	var row: Dictionary = draft.row()
	_check(row.get("sections", []).size() == 1, "one section: %s" % row)
	if row.is_empty():
		return
	var section: Dictionary = row["sections"][0]
	_check(section["from"] == _city("Lyon") and section["to"] == _city("Grenoble"), "its ends are the cities")
	var km := 0.0
	for c in section["km"]:
		km += float(section["km"][c])
	_check(km > 80.0 and km < 200.0, "Lyon - Grenoble is %f km" % km)
	_check((row["path"] as Array).size() >= 4 and (row["path"] as Array).size() % 2 == 0, "the path is cell pairs")
	_check(Lines.refusal(draft.ns(), row) == "", "Lines takes the row: %s" % Lines.refusal(draft.ns(), row))
	var q := UnitPrice.quote(draft.state(), draft.ns(), _loader, row)
	_check(bool(q.get("ok", false)) and int(q.get("estimate_eur", 0)) > 0, "the row is priced: %s" % q.get("ok"))


func _test_a_dragged_pass_stays_a_pass() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	draft.add_city(_city("Grenoble"))
	draft.set_stop(1, false)
	_check(draft.move(1, Vector2.ZERO, _city("Grenoble")) and not draft.points[1]["stop"], "a drag keeps a pass")
	_check(draft.move(1, Vector2.ZERO, _city("Nice")) and not draft.points[1]["stop"], "on another city too")


## A drag that moves on before its stretch is traced: the old search is dropped, not finished.
func _test_the_latest_drag_wins() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	var old: Array = draft.points + [draft.point_at(Vector2.ZERO, _city("Nice"))]
	var new: Array = draft.points + [draft.point_at(Vector2.ZERO, _city("Grenoble"))]
	draft.look(old)
	_check(not draft.step(200), "premise: the first drag is still being traced")
	draft.look(new)
	_trace(draft)
	_check(not draft.row_of(new).is_empty(), "the last drag is priced")
	_check(draft.result_between(old[0], old[1]).is_empty(), "the one it replaced is never traced")
	var path: Array = draft.result_between(new[0], new[1]).get("cells", [])
	_check(not path.is_empty() and path[-1] == draft.cell(new[1]), "the path traced is the new drag's own")


## A city whose own cell is not home land drafts from its home cell (RouteSearch.city_cell):
## Le Havre's cell is coastal land the region raster leaves bare (its blob is over the fringe
## cut), so a line from it would be refused as crossing land no nation holds.
func _test_a_city_drafts_from_home_land() -> void:
	var draft = _draft()
	var p: Dictionary = draft.point_at(Vector2.ZERO, _city("Le Havre"))
	var at: Vector2 = p["lonlat"]
	var raw: Vector2i = draft._search.cell_of(at.x, at.y)
	var c: Vector2i = draft.cell(p)
	_check(_home_region_at(raw) == "", "premise: Le Havre's own cell is no French region's")
	_check(c != raw and _home_region_at(c) != "", "Le Havre drafts from %s, its home land, not its own cell %s" % [c, raw])


## The French region the raster gives a cell, "" for none (or another nation's).
func _home_region_at(c: Vector2i) -> String:
	var k: int = (_grid["region"] as PackedByteArray).decode_u16((c.y * int(_grid["w"]) + c.x) * 2)
	if k == 0:
		return ""
	var id := String(_grid["region_ids"][k - 1])
	for region in _loader.regions["FRA"]:
		if String(region.id) == id:
			return id
	return ""


func _test_no_route_to_corsica() -> void:
	var shut := _grid.duplicate()
	shut_corsica(shut)
	var draft = LineDraft.new(_loader, GameState.new_game(_loader, "FRA"), shut)
	draft.add_city(_city("Nice"))
	draft.add_city(_city("Ajaccio"))
	_trace(draft)
	_check(draft.failed_stretch() == 0, "no route from Nice to Ajaccio: %d" % draft.failed_stretch())
	_check(draft.row().is_empty() and draft.partial_row().is_empty(), "and no row")


## Corsica made land of no region in `grid` (pass 2 on #557). The raster's fringe fill gave
## Ajaccio its region, and every French city is now reachable, by sea at x 10 a km (the route
## spec, "Water"), so a home line has no natural dead end left. The no-route case needs ground
## no line may cross: Corsica's cells (8.5-9.65 E, 41.33-43.05 N, clear of Sardinia and the
## Ligurian coast) stand in for it, in this test's grid only.
static func shut_corsica(grid: Dictionary) -> void:
	var rg: PackedByteArray = grid["region"]
	var w := int(grid["w"])
	var step := float(grid["step"])
	for j in range(roundi((41.33 - float(grid["lat0"])) / step), roundi((43.05 - float(grid["lat0"])) / step) + 1):
		for i in range(roundi((8.5 - float(grid["lon0"])) / step), roundi((9.65 - float(grid["lon0"])) / step) + 1):
			rg.encode_u16((j * w + i) * 2, 0)
	grid["region"] = rg


func _test_departed_paths_are_dropped() -> void:
	var draft = _draft()
	for name in ["Lyon", "Chambéry", "Grenoble"]:
		draft.add_city(_city(name))
	_trace(draft)
	draft.set_mode("rail")
	_trace(draft)
	_check(draft._cache.size() == 2, "the other mode's paths are dropped: %d" % draft._cache.size())
	draft.remove(2)
	_check(draft._cache.size() == 1, "and a removed point's: %d" % draft._cache.size())
	for i in 60:
		draft.set_stop(1, i % 2 == 0)
	_check(draft._undo.size() == draft.UNDO_MAX, "undo is capped: %d" % draft._undo.size())


## The search never runs whole inside a frame: a short budget leaves a long stretch unfinished.
func _test_a_slice_stops_at_its_budget() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	draft.add_city(_city("Nice"))
	_check(not draft.step(0), "no budget runs nothing")
	var t0 := Time.get_ticks_usec()
	_check(not draft.step(500), "Lyon - Nice is not traced in half a millisecond")
	_check(Time.get_ticks_usec() - t0 < 100000, "and the slice returns")
	_trace(draft)
	_check(draft.row().get("sections", []).size() == 1, "it finishes over later slices")


func _test_a_stop_splits_and_a_pass_does_not() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	draft.add_city(_city("Chambéry"))
	draft.add_city(_city("Grenoble"))
	_trace(draft)
	var two: Dictionary = draft.row()
	_check(two.get("sections", []).size() == 2, "a stop splits: %d" % two.get("sections", []).size())
	draft.set_stop(1, false)
	_trace(draft)
	var one: Dictionary = draft.row()
	_check(one.get("sections", []).size() == 1, "a pass does not split")
	_check(one.get("path", []) == two.get("path", []), "the line goes the same way")
	_check(Lines.refusal(draft.ns(), one) == "" and Lines.refusal(draft.ns(), two) == "", "both rows are legal")


func _test_a_line_must_end_in_a_city() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	_check(draft.add_point(Vector2(5.3, 45.5)), "a free point in France is taken")
	_trace(draft)
	_check(draft.row().is_empty(), "a free end is no line")
	draft.add_city(_city("Grenoble"))
	draft.set_stop(2, false)
	_trace(draft)
	_check(draft.row().is_empty(), "a passed city is no end")
	draft.set_stop(2, true)
	_trace(draft)
	_check(draft.row().get("sections", []).size() == 1, "the end city closes the line")


## Home nation only until card S6 asks the partner (the parent's ruling, 2026-12-09):
## LineDraft.allows() is the one place S6 lifts.
func _test_a_point_outside_the_nation_is_refused() -> void:
	var draft = _draft()
	_check(not draft.add_point(Vector2(7.68, 45.07)), "Turin's ground is refused")
	_check(draft.points.is_empty(), "nothing was added")
	_check(not draft.allows(Vector2(7.68, 45.07)) and draft.allows(Vector2(4.83, 45.76)), "France only")


func _test_undo_puts_a_move_back() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	draft.add_city(_city("Grenoble"))
	var before: Dictionary = draft.points[1].duplicate()
	_check(draft.move(1, Vector2(5.92, 45.57), _city("Chambéry")), "the end moves")
	_check(draft.points[1]["city"] == _city("Chambéry"), "to Chambéry")
	draft.undo()
	_check(draft.points[1] == before, "undo puts it back")
	draft.remove(1)
	_check(draft.points.size() == 1, "a point is removed")


func _test_the_row_is_tabled() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	draft.add_city(_city("Grenoble"))
	_trace(draft)
	var answer: Dictionary = FinanceBill.table(draft.state(), _loader, {FinanceRows.UNITS: [draft.row()]})
	_check(bool(answer.get("tabled", false)), "the finance bill takes the line: %s" % answer)
	_check((draft.ns().tabled_bill["finance"][FinanceRows.UNITS] as Array).size() == 1, "one row")


## Lyon - Grenoble, then Grenoble - Lyon: the search traces the same cells, so the bill holds
## one row.
func _test_the_way_back_is_the_same_line() -> void:
	var draft = _draft()
	draft.add_city(_city("Lyon"))
	draft.add_city(_city("Grenoble"))
	_trace(draft)
	var back = LineDraft.new(_loader, draft.state(), _grid)
	back.add_city(_city("Grenoble"))
	back.add_city(_city("Lyon"))
	_trace(back)
	_check(draft.row()["path"] != back.row()["path"], "premise: the two paths run opposite ways")
	for d in [draft, back]:
		FinanceBill.table(draft.state(), _loader, {FinanceRows.UNITS: [d.row()]})
	_check((draft.ns().tabled_bill["finance"][FinanceRows.UNITS] as Array).size() == 1, "the way back is the same line")


## Warsaw and Srodmiescie share a cell of the grid: no track between them, no line.
func _test_two_cities_in_one_cell_are_no_line() -> void:
	var state = GameState.new_game(_loader, "POL")
	var draft = LineDraft.new(_loader, state, _grid)
	draft.add_city("PL91_warsaw")
	draft.add_city("PL91_srodmiescie")
	_trace(draft)
	_check((draft.row().get("path", []) as Array).size() == 2, "premise: the two cities share a cell")
	var answer: Dictionary = FinanceBill.table(state, _loader, {FinanceRows.UNITS: [draft.row()]})
	_check(String(answer.get("reason", "")) == Lines.NO_LENGTH, "a line of no length is refused, and says why: %s" % answer)


func _finish() -> void:
	for f in _failures:
		print("FAIL: ", f)
	print("test_line_draft: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)
