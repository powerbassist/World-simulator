extends SceneTree

## V5.4d card I2: drawing a line in the real game screen -- from a region's sheet, clicks on
## the map through the line's layer, the search in its frame budget, the sheet's figures and
## the finance bill. Driven a frame at a time; every click is a pushed press and release.

const ScreenStack = preload("res://src/ui/screen_stack.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const Region = preload("res://src/core/region.gd")
const LineWhatIf = preload("res://src/sim/line_whatif.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")
const FinanceAtVote = preload("res://src/ui/finance_at_vote.gd")
const LineDraft = preload("res://src/ui/line_draft.gd")
const LineDraftTest = preload("res://tests/test_line_draft.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")

## Frames a stretch may take before the test gives up.
const PATIENCE := 600

var _failures: Array[String] = []
var _main
var _frame := 0
var _step := 0
var _waited := 0
var _lines: Node
var _add: Button
var _held := 0
var _origin := Vector2.ZERO
var _hint_path := ""


func _init() -> void:
	# The no-route phase (Nice to Ajaccio) needs Corsica shut: test_line_draft.shut_corsica says
	# why. The draft's grid is LineDraft's one cache, so this test's whole run sees it shut.
	# A profile that has been told nothing: the sheet's how-tos are said once (HintOnce).
	_hint_path = HintOnce.config_path
	HintOnce.config_path = "user://test_line_mode_hints.cfg"
	DirAccess.remove_absolute(HintOnce.config_path)
	HintOnce.forget()
	var errors: Array[String] = []
	LineDraftTest.shut_corsica(LineDraft.load_grid(errors))
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	# A stretch still being traced: the next step waits for it.
	if _lines != null and _lines.is_open() and _lines.draft.tracing():
		_waited += 1
		if _waited < PATIENCE:
			return false
		_fail("the search never finished at step %d" % _step)
		_finish()
		return false
	_step += 1
	match _step:
		1:
			var programmes: Array = _main._state.player().unit_programmes
			_held = programmes.size()
			for i in UK.UNIT_PROGRAMMES_MAX_OPEN:
				programmes.append({"state": UK.STATE_BUILDING})
			_main._windows.open("region")
			_main._windows.content("region").open_region(_region_of("Lyon"))
		2:
			var full := _button("new_line", _main._windows.content("region"))
			_check(full != null and full.disabled and full.tooltip_text.begins_with("%d programmes" % UK.UNIT_PROGRAMMES_MAX_OPEN),
				"New line is shut at the most programmes at once")
			_main._state.player().unit_programmes.resize(_held)
			_main._windows.close_all()
			_main._windows.open("region")
			_main._windows.content("region").open_region(_region_of("Lyon"))
		3:
			var button := _button("new_line", _main._windows.content("region"))
			if button == null:
				_fail("premise: a region's sheet offers New line")
				_finish()
				return false
			button.pressed.emit()
		5:
			for node in _main.get_children():
				if node.has_method("is_open") and node.has_method("commit"):
					_lines = node
			_check(_lines != null and _lines.is_open(), "New line opens the mode")
			_check(_main._stack.top() == ScreenStack.PLACEMENT, "on the placement rank")
			_check(not _main._windows.is_open("region") and not _main._hud.inbox.visible, "the map is clear, the sheet in the inbox's place")
			_check(_sheet_says("Click a city to start. Click along the way to steer."), "the first line a profile draws says how to start")
			_frame_on("Lyon")
			_main._map_view.set_zoom_for_test(1.0)
			_click_city("FRA", "Lyon")
			_check(_lines.draft.points.is_empty() and _lines.layer.tag_text() == ["Zoom in to pick a city."],
				"too far out to pick a city, and says so: %s" % [_lines.layer.tag_text()])
			_frame_on("Lyon")
		7:
			_click_city("ITA", "Turin")
			_check(_lines.draft.points.is_empty(), "a foreign city is refused (the home-only ruling)")
			_check(_lines.layer.tag_text() == ["Start in a city of France."], "and says why: %s" % [_lines.layer.tag_text()])
			_click_city("FRA", "Lyon")
			_click_city("FRA", "Grenoble")
			_check(_lines.draft.points.size() == 2, "two cities taken: %d" % _lines.draft.points.size())
		9:
			var add := _button("add_to_bill", _lines.sheet)
			_check(add != null and not add.disabled, "a whole line can be added")
			_check(not _sheet_says("Click a city to start. Click along the way to steer.") and HintOnce.seen("line_first_point"),
				"the first point ended the how-to for good")
			var items := 0
			for node in _lines.sheet.find_children("*", "HBoxContainer", true, false):
				items += int(node.get_meta("cost_item", 0))
			var quote: Dictionary = _lines.sheet.quote(_lines.draft.row())
			_check(items > 0 and items == int(quote["estimate_eur"]), "the items sum to the figure: %d, %s" % [items, quote.get("estimate_eur")])
			_check(_labels("opening") == ["Lyon – Grenoble"], "the one section has its row: %s" % [_labels("opening")])
			# Opens in 2028, after the run-off the time bar shows (not the Assembly's later date).
			_check(String(_labels("when")[0]).ends_with(", after the election"),
				"judged against the player's own vote: %s" % [_labels("when")])
			_check(_labels("warning").is_empty(), "no warning before the answer: %s" % [_labels("warning")])
			_add = add
			_hover("FRA", "Marseille")
		10:
			# The what-if runs a unit a frame: every unit here, the frames are test_line_sheet's to stage.
			_lines.sheet.finish_changes()
			_check(_labels("warning").size() == 1 and String(_labels("warning")[0]).begins_with("Every stop of this line is in "),
				"a line wholly in one region says why it changes no trip: %s" % [_labels("warning")])
			_check(_button("add_to_bill", _lines.sheet) == _add, "the answer lands without rebuilding the sheet")
			_check(_lines.layer.tag_text().size() > 1, "and says what the click would add: %s" % [_lines.layer.tag_text()])
			_main._windows.open("region")
		11:
			_check(not _lines.sheet.visible and not _lines.layer.visible, "a tab covers the draft")
			_main._stack.cancel()
			_check(_main._windows.open_ids().is_empty() and _lines.is_open(), "Escape closes the tab, not the draft")
		13:
			_check(_lines.sheet.visible and _lines.draft.points.size() == 2, "which waits behind it")
			var key := InputEventKey.new()
			key.keycode = KEY_BACKSPACE
			key.pressed = true
			root.push_input(key)
		15:
			_check(_lines.draft.points.size() == 1, "Backspace removes the last point: %d" % _lines.draft.points.size())
			_check(_button("add_to_bill", _lines.sheet).disabled, "one city is no line")
			_check(_labels("warning") == ["The line must end in a city. Click a ringed city."], "and says so: %s" % [_labels("warning")])
			_click_city("FRA", "Grenoble")
		17:
			_main._stack.cancel()
			_check(_lines.is_open(), "Escape asks before dropping two points")
		18:
			var key := InputEventKey.new()
			key.keycode = KEY_BACKSPACE
			key.pressed = true
			root.push_input(key)
		19:
			_check(_lines.draft.points.size() == 2, "Backspace leaves the line under the question: %d" % _lines.draft.points.size())
			_main._stack.cancel()  # closes the question
		20:
			var at := _screen_of("FRA", "Grenoble")
			_mouse(at, true)
			var move := InputEventMouseMotion.new()
			move.position = _screen_of("FRA", "Marseille")
			_lines.layer._gui_input(move)
			var prompt := "Escape puts the point back."
			_check(_sheet_says(prompt), "a drag says how to put the point back")
			_main._stack.cancel()
			_mouse(move.position, false)
			_check(_lines.is_open() and not _sheet_says(prompt), "Escape mid-drag keeps the draft and ends the drag")
			_check(_lines.draft.points[1]["city"] == _city("FRA", "Grenoble").id, "and the point is back")
			_check(HintOnce.seen("line_drag"), "Escape mid-drag is the gesture the drag hint teaches: it is spent")
			_mouse(at, true)
			_lines.layer._gui_input(move)
			_check(_lines.sheet.dragging and not _sheet_says(prompt), "a second drag says nothing: the hint is told once")
			_main._stack.cancel()
			_mouse(move.position, false)
		21:
			var add := _button("add_to_bill", _lines.sheet)
			add.pressed.emit()
		23:
			var bill: Dictionary = _main._state.player().tabled_bill
			var rows: Array = bill.get("finance", {}).get(FinanceRows.UNITS, [])
			_check(rows.size() == 1 and String(rows[0].get("kind", "")) == LK.KIND_LINE, "the line is in the finance bill: %s" % [rows.size()])
			_check(not _lines.is_open() and _main._stack.top() < ScreenStack.PLACEMENT, "and the mode closes")
			_check(_main._hud.inbox.visible, "the inbox is back")
			var cards: Array = _main._hud.inbox._notes.values().map(func(c): return String(c["body"]))
			_check(cards.any(func(b: String) -> bool: return b.contains("Grenoble") and b.contains(": it divides on ")),
				"the mode closed without a word on what went into the bill: %s" % [cards])
			_lines.open()
		25:
			_frame_on("Nice")
			_click_city("FRA", "Nice")
			_click_city("FRA", "Ajaccio")
		27:
			var out := _button("remove_last", _lines.sheet)
			_check(_labels("no_route").size() == 1 and out != null, "no route says so, with its way out")
			_check(_button("add_to_bill", _lines.sheet).disabled, "and nothing to add")
			if out != null:
				out.pressed.emit()
		29:
			_check(_lines.draft.points.size() == 1, "the last point is gone: %d" % _lines.draft.points.size())
			_main._stack.cancel()
			_check(not _lines.is_open(), "Escape with one point closes without asking")
			_lines.open()
		31:
			# Both cities and the point between them are in one region; the path is not.
			_lines.draft.add_city(_city("FRA", "Grenoble").id)
			_lines.draft.add_point(Vector2(6.26, 45.0))
			_lines.draft.add_city(_city("FRA", "Chambéry").id)
		33:
			# A month turning under a running job keeps it; under a landed one, another starts.
			var running: Dictionary = _lines.sheet._job
			_main._state.month += 1
			_lines.sheet.refresh()
			_check(is_same(_lines.sheet._job, running), "a month does not restart a job still running")
			_lines.sheet.finish_changes()
			var shown := _block()
			_lines.sheet.refresh()
			_check(not is_same(_lines.sheet._job, running), "a landed answer is asked again for another month")
			_check(_block() == shown, "and stays shown meanwhile: %s, then %s" % [shown, _block()])
			_lines.sheet.finish_changes()
			_main._state.month -= 1
			_lines.sheet.refresh()
			_lines.sheet.finish_changes()
			var quote: Dictionary = _lines.sheet.quote(_lines.draft.row())
			_check(_lines.draft.points.all(func(p): return p["region"] == _lines.draft.points[0]["region"])
				and quote["sections"][0]["km_region"].size() == 2, "premise: one region's points, a path in two")
			# The stops are what decide it, never the path: both are in one region.
			_check(_labels("warning").size() == 1 and String(_labels("warning")[0]).begins_with("Every stop of this line is in "),
				"a track that swings out still stops in one region: %s" % [_labels("warning")])
			# Anything that feeds the answer asks for another; a warning already there is left alone.
			var held: Dictionary = _lines.sheet._job
			_lines.sheet.refresh()
			_check(is_same(_lines.sheet._job, held), "nothing moved: the answer is kept")
			_main._state.player().line_worth_pct += 0.01
			_lines.sheet.refresh()
			_check(not is_same(_lines.sheet._job, held), "the nation's line worth asks again")
			held = _lines.sheet._job
			_main._state.player().projects["high_speed_rail"] = {"months_left": 0, "done": true}
			_lines.sheet.refresh()
			_check(not is_same(_lines.sheet._job, held), "a rail work finishing asks again")
			held = _lines.sheet._job
			_main._state.player().unit_programmes.append({"id": "t", "kind": LK.KIND_LINE, "type": "rail", "sections": []})
			_lines.sheet.refresh()
			_check(not is_same(_lines.sheet._job, held), "another line in the register asks again")
			_main._state.player().unit_programmes.pop_back()
			_main._state.player().projects.erase("high_speed_rail")
			_main._state.player().line_worth_pct -= 0.01
			_lines.sheet.refresh()
			_lines.sheet._warning.text = "held"
			_lines.sheet.finish_changes()
			_check(_lines.sheet._warning.text == "held", "the what-if does not write over a warning")
			_lines.draft.remove(_lines.draft.points.size() - 1)
			_lines.sheet.refresh()
			_check(_lines.sheet._job.is_empty(), "a line no longer ending in a city drops its job")
			_lines.close()
			_lines.open()
			_figures_stay_and_go()
			_lines.close()
			_lines.open()
		35:
			_lines.draft.add_city(_city("FRA", "Lyon").id)
			_lines.draft.add_city(_city("FRA", "Chambéry").id)
			for k in 11:
				_lines.draft.add_point(Vector2(4.5 + 0.18 * k, 45.0 + 0.12 * (k % 2)))
			_lines.draft.add_city(_city("FRA", "Grenoble").id)
		37:
			_check_tunnel_rows()
			_lines.close()
			_lines.open()
		39:
			_frame_on("Lyon")
			_lines.draft.add_city(_city("FRA", "Lyon").id)
			_lines.draft.add_city(_city("FRA", "Grenoble").id)
		# A tab over the map takes the release: a point dragged, a point only pressed, the map panned.
		41:
			_push(_screen_of("FRA", "Grenoble"), true)
			_push_move(_screen_of("FRA", "Marseille"), MOUSE_BUTTON_MASK_LEFT)
			_check(_lines.layer._pressed and _lines.sheet.dragging, "premise: a pushed drag holds a point")
			_main._windows.open("region")
		43:
			_push(_screen_of("FRA", "Marseille"), false)
			_main._windows.close_all()
		45:
			_check(not _lines.sheet.dragging and not _sheet_says("Escape puts the point back.")
				and _lines.draft.preview.is_empty(), "a covered drag is let go")
			var key := InputEventKey.new()
			key.keycode = KEY_BACKSPACE
			key.pressed = true
			root.push_input(key)
		47:
			_check(_lines.draft.points.size() == 1, "and Backspace works again: %d" % _lines.draft.points.size())
			_push(_screen_of("FRA", "Lyon"), true)
			_check(_lines.layer._pressed and _lines.layer._grabbed == 0, "premise: a pushed press holds the point")
			_main._windows.open("region")
		49:
			_main._windows.close_all()
		51:
			_check(not _lines.layer._pressed and _lines.layer._grabbed < 0, "a covered press is let go")
			_push(_screen_of("FRA", "Lyon") + Vector2(60, 60), true)
			_check(_lines.layer._pressed and _lines.layer._grabbed < 0, "premise: a pushed press pans")
			_main._windows.open("region")
		53:
			_main._windows.close_all()
		55:
			_origin = _main._map_view.lonlat_to_screen(0.0, 0.0)
			_push_move(_screen_of("FRA", "Lyon") + Vector2(160, 120), 0)
			_check(_main._map_view.lonlat_to_screen(0.0, 0.0) == _origin, "a covered pan is let go")
			_lines.close()
			_lines.open()
		# The hunt's four: a draft behind a tab comes back, an edit redraws the pointer's line, a held line and the
		# most programmes are said before the press.
		57:
			_lines.draft.add_city(_city("FRA", "Lyon").id)
			_lines.draft.add_city(_city("FRA", "Grenoble").id)
		58:
			# Covered, the draft is not stepped: the line is traced first.
			_main._windows.open("region")
			_main._windows.content("region").open_region(_region_of("Lyon"))
		59:
			_check(not _lines.sheet.visible, "premise: a tab covers the draft")
			var button := _button("new_line", _main._windows.content("region"))
			_check(button != null and not button.disabled, "premise: the region's sheet offers New line")
			if button != null:
				button.pressed.emit()
		61:
			_check(_main._windows.open_ids().is_empty() and _lines.sheet.visible and _lines.draft.points.size() == 2,
				"New line over a waiting draft brings it back, its points kept: %s, %d" % [_main._windows.open_ids(), _lines.draft.points.size()])
			_frame_on("Lyon")
			_hover("FRA", "Marseille")
		63:
			_check(_lines.draft.preview.size() == 3, "premise: the pointer's line runs on to Marseille: %d" % _lines.draft.preview.size())
			_push_key(KEY_BACKSPACE, false)
		65:
			_check(_lines.draft.points.size() == 1, "Backspace took the last point: %d" % _lines.draft.points.size())
			_check(_lines.draft.preview.size() == 2 and _lines.draft.preview[1]["city"] == _city("FRA", "Marseille").id,
				"the pointer's line is drawn again from the one point left: %d" % _lines.draft.preview.size())
			_check(_lines.layer.tag_text()[0] == "Stop at Marseille", "and its tag too: %s" % [_lines.layer.tag_text()])
			_push_key(KEY_Z, true)
		67:
			_check(_lines.draft.points.size() == 2 and _lines.draft.preview.size() == 3,
				"Ctrl+Z gives the point back and the pointer's line with it: %d, %d" % [_lines.draft.points.size(), _lines.draft.preview.size()])
			_lines.close()
			_lines.open()
		69:
			_frame_on("Lyon")
			_lines.draft.add_city(_city("FRA", "Lyon").id)
			_lines.draft.add_city(_city("FRA", "Grenoble").id)
		71:
			var held: int = _bill_rows()
			_check(held == 1, "premise: the first line is in the bill: %d" % held)
			# The bill's own document names the line with its money (the play's path: draw, then "Open the bill").
			var at_vote := FinanceAtVote.new()
			at_vote.setup(_main._state, _main._loader)
			var drawn: Array = at_vote.rows()
			_check(drawn.size() == 1 and String(drawn[0]["name"]) != "" and float(drawn[0]["bn"]) < -0.0005, "the bill reads the line as %s" % [drawn])
			var same := "This line is already in the finance bill."
			_check(_lines.sheet.gate() == same and _button("add_to_bill", _lines.sheet).disabled,
				"the same line again is said before the press, Add shut: %s" % _lines.sheet.gate())
			_lines.commit()
			_check(_lines.is_open() and _bill_rows() == held and _labels("refusal") == [same],
				"pressing it anyway keeps the sheet open and says so: %s" % [_labels("refusal")])
			_lines.close()
			var programmes: Array = _main._state.player().unit_programmes
			_held = programmes.size()
			for i in UK.UNIT_PROGRAMMES_MAX_OPEN - 1:
				programmes.append({"state": UK.STATE_BUILDING})
			_main._windows.open("region")
			_main._windows.content("region").open_region(_region_of("Lyon"))
		73:
			var full := _button("new_line", _main._windows.content("region"))
			_check(full != null and full.disabled and full.tooltip_text.begins_with("%d programmes" % UK.UNIT_PROGRAMMES_MAX_OPEN),
				"New line counts the bill's row with the builds: the most at once")
			_main._windows.close_all()
			_lines.open()
			_frame_on("Lyon")
			_lines.draft.add_city(_city("FRA", "Lyon").id)
			_lines.draft.add_city(_city("FRA", "Marseille").id)
		75:
			var why := "Too many programmes would be under way at once."
			_check(_lines.sheet.gate() == why and _button("add_to_bill", _lines.sheet).disabled and _labels("refusal") == [why],
				"a line past the most is refused on the sheet as soon as it is drawn: %s, %s" % [_lines.sheet.gate(), _labels("refusal")])
			_main._state.player().unit_programmes.resize(_held)
			_check_a_cluster_takes_its_capital()
			_finish()
	return false


## The mouse play of gate 1: a click on Paris began the line at Argenteuil, a suburb whose ring is drawn into Paris's
## own. Rings that touch on screen are one place, its largest city, for the pointer's tag and the click alike; zoomed in
## until they part, the suburb answers for itself.
func _check_a_cluster_takes_its_capital() -> void:
	_lines.close()
	_lines.open()
	_frame_on("Paris")
	_check(_screen_of("FRA", "Argenteuil").distance_to(_screen_of("FRA", "Paris")) > 8.0,
		"premise: the suburb's ring stands clear of the pointer aimed at Paris")
	_click_city("FRA", "Argenteuil")
	_check(_lines.draft.points.size() == 1 and String(_lines.draft.points[0].get("city", "")) == String(_city("FRA", "Paris").id),
		"a click in the cluster begins the line at its largest city: %s" % [_lines.draft.points])
	_lines.close()
	_lines.open()
	_hover("FRA", "Argenteuil")
	_check(_lines.layer.tag_text() == ["Start at Paris"], "and the tag says it before the click: %s" % [_lines.layer.tag_text()])
	_main._map_view.set_zoom_for_test(24.0)
	_hover("FRA", "Argenteuil")
	_check(_lines.layer.tag_text() == ["Start at Argenteuil"], "zoomed in, the suburb is its own: %s" % [_lines.layer.tag_text()])
	# A click on an own ring's edge is that city's, though a foreign mark beside it, which wears no ring, is nearer.
	var map = _main._map_view
	var kept: Array = map._cities
	var at := Vector2(600, 400)
	map._cities = [{"city_id": "own", "lonlat": map._screen_to_lonlat(at), "population": 100000, "own": true},
		{"city_id": "abroad", "lonlat": map._screen_to_lonlat(at + Vector2(12.0, 0.0)), "population": 100000, "own": false}]
	_check(_lines.layer.city_under(at + Vector2(6.5, 0.0)) == "own", "an own ring's edge beside a foreign city reads '%s'" % _lines.layer.city_under(at + Vector2(6.5, 0.0)))
	_check(_lines.layer.city_under(at + Vector2(11.0, 0.0)) == "abroad", "the foreign mark itself still answers: '%s'" % _lines.layer.city_under(at + Vector2(11.0, 0.0)))
	map._cities = kept
	_lines.close()


## A region's tunnels are one row; the rows still sum to the cost, and their km to the bar's.
func _check_tunnel_rows() -> void:
	var row: Dictionary = _lines.draft.row()
	var quote: Dictionary = _lines.sheet.quote(row)
	var regions := {}
	var count := 0
	var item_km := 0.0
	for section in quote["sections"]:
		for item in section["items"]:
			if item["kind"] == "tunnel":
				regions[item["at"]] = true
				count += 1
				item_km += float(item["km"])
	var bar_km := 0.0
	for section in row["sections"]:
		bar_km += float(section["km"].get("tunnel", 0.0))
	var rows := 0
	var sum := 0
	for node in _lines.sheet.find_children("*", "HBoxContainer", true, false):
		if node.is_queued_for_deletion() or not node.has_meta("cost_item"):
			continue
		sum += int(node.get_meta("cost_item"))
		if "unnel" in (node.get_child(0) as Label).text:
			rows += 1
	_check(count > regions.size(), "premise: several tunnels in a region: %d in %d" % [count, regions.size()])
	_check(rows == regions.size(), "one tunnel row a region: %d for %d" % [rows, regions.size()])
	_check(sum == int(quote["estimate_eur"]), "the rows sum to the cost: %d, %s" % [sum, quote["estimate_eur"]])
	_check(absf(item_km - bar_km) < 0.5, "the tunnels' km are the bar's: %f, %f" % [item_km, bar_km])


func _push_key(code: Key, ctrl: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.ctrl_pressed = ctrl
	key.pressed = true
	root.push_input(key)


func _bill_rows() -> int:
	return ((_main._state.player().tabled_bill.get("finance", {}) as Dictionary).get(FinanceRows.UNITS, []) as Array).size()


func _region_of(city_name: String) -> String:
	for region in _main._loader.regions["FRA"]:
		for city in region.cities:
			if String(city.city_name) == city_name:
				return String(region.id)
	return ""


func _city(nation: String, city_name: String):
	for region in _main._loader.regions[nation]:
		for city in region.cities:
			if String(city.city_name) == city_name:
				return city
	_fail("no city %s" % city_name)
	return null


## The map zoomed on the pictures' country, so cities answer a click.
func _frame_on(city_name: String) -> void:
	var map = _main._map_view
	var at: Vector2 = map.lonlat_to_screen(_city("FRA", city_name).lonlat.x, _city("FRA", city_name).lonlat.y)
	map.zoom_by(8.0 / map._zoom, at)
	map.pan_by(Vector2(map.size.x * 0.35, map.size.y * 0.5)
		- map.lonlat_to_screen(_city("FRA", city_name).lonlat.x, _city("FRA", city_name).lonlat.y))


func _hover(nation: String, city_name: String) -> Vector2:
	var lonlat: Vector2 = _city(nation, city_name).lonlat
	var at: Vector2 = _main._map_view.lonlat_to_screen(lonlat.x, lonlat.y)
	var move := InputEventMouseMotion.new()
	move.position = at
	_lines.layer._gui_input(move)
	return at


func _click_city(nation: String, city_name: String) -> void:
	var at := _hover(nation, city_name)
	for pressed in [true, false]:
		_mouse(at, pressed)
	# A refusal is the tag's to show; the pointer's next move would clear it.


func _mouse(at: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = at
	_lines.layer._gui_input(click)


## Through the real routing, which a call to _gui_input skips: it is where a release is lost.
func _push(at: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = at
	root.push_input(click, true)


func _push_move(at: Vector2, held: int) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.button_mask = held
	root.push_input(move, true)


func _screen_of(nation: String, city_name: String) -> Vector2:
	var lonlat: Vector2 = _city(nation, city_name).lonlat
	return _main._map_view.lonlat_to_screen(lonlat.x, lonlat.y)


## Two regions, so the block has figures. They land through the frames' own units, stay over a month turn and go when
## what they answer moves.
func _figures_stay_and_go() -> void:
	_lines.draft.add_city(_city("FRA", "Lyon").id)
	_lines.draft.add_city(_city("FRA", "Marseille").id)
	while not _lines.draft.step(1000000):
		pass
	_lines.sheet.refresh()
	# Bounded: a sheet with no job or out of view would otherwise spin for ever.
	for unit in 2000:
		if _lines.sheet._job.is_empty() or LineWhatIf.done(_lines.sheet._job):
			break
		_lines.sheet._process(0.0)
	var shown := _block()
	_check(shown.has("GROWTH FROM YOUR LINES, A YEAR") and not shown.has("Working out…"),
		"the figures land a unit a frame: %s" % [shown])
	_main._state.month += 1
	_lines.sheet.refresh()
	_check(not LineWhatIf.done(_lines.sheet._job) and _block() == shown,
		"a month turn on an unchanged line keeps the figures: %s" % [_block()])
	_main._state.month -= 1
	_main._state.player().line_worth_pct += 0.01
	_lines.sheet.refresh()
	_check(_block().has("Working out…"), "what the answer reads moving takes the figures down: %s" % [_block()])
	_main._state.player().line_worth_pct -= 0.01
	_lines.sheet.refresh()
	_lines.sheet.finish_changes()
	_lines.sheet._job["result"] = {"ok": false, "refusal": "x"}
	_lines.sheet._fill_changes()
	_check(_block().has("What the line changes could not be worked out."), "a refused answer is said: %s" % [_block()])
	var held: Dictionary = _lines.sheet._job
	_lines.draft.add_city(_city("FRA", "Paris").id)
	while not _lines.draft.step(1000000):
		pass
	_lines.sheet.refresh()
	_check(not is_same(_lines.sheet._job, held) and _block().has("Working out…"),
		"another stop asks again, with nothing of the old line shown: %s" % [_block()])
	var line := {"id": "t", "kind": LK.KIND_LINE, "type": "rail", "sections": [{"state": "building"}]}
	_main._state.player().unit_programmes.append(line)
	var feeds: Array = _lines.sheet._feeds()
	line["sections"][0]["state"] = "done"
	_check(_lines.sheet._feeds() != feeds, "a section of another line opening asks again")
	_main._state.player().unit_programmes.pop_back()


## The what-if block's texts, in order.
func _block() -> Array:
	return _lines.sheet._changes.find_children("*", "Control", true, false).filter(
		func(n): return not n.is_queued_for_deletion() and (n is Label or n is RichTextLabel or n.has_meta("shown"))).map(
		func(n): return n.get_meta("shown") if n.has_meta("shown") else n.get_parsed_text() if n is RichTextLabel else n.text)


func _sheet_says(text: String) -> bool:
	return _lines.sheet.find_children("*", "Label", true, false).any(
		func(n): return n.text == text and not n.is_queued_for_deletion())


func _button(meta: String, under: Node) -> Button:
	for node in under.find_children("*", "Button", true, false):
		if node.has_meta(meta) and not node.is_queued_for_deletion():
			return node
	return null


func _labels(meta: String) -> Array:
	return _lines.sheet.find_children("*", "Label", true, false).filter(
		func(n): return n.has_meta(meta) and n.visible and not n.is_queued_for_deletion()).map(func(n): return n.text)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fail(what)


func _fail(what: String) -> void:
	_failures.append(what)


func _finish() -> void:
	DirAccess.remove_absolute(HintOnce.config_path)
	HintOnce.forget()
	HintOnce.config_path = _hint_path
	for f in _failures:
		print("FAIL: ", f)
	print("test_line_mode: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)
