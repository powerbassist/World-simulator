extends SceneTree

## Headless test: godot --headless --script res://tests/test_approval_record.gd
## Non-zero exit on any failure.
##
## V5.3, approval causes option C "The record": the Society screen's month records
## (the poll, where the causes pulled, the five families), the picked month driving
## the list, the bloc tiles' neutral band, the months with no causes, the doors and
## the family colours.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const K = preload("res://src/sim/opinion_constants.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const ChartStyle = preload("res://src/ui/chart_style.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ApprovalRecord = preload("res://src/ui/approval_record.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")

const MONTHS := 8

var _failures: Array[String] = []
var _loader
var _state
var _panel
var _asked: Array = []
var _frame := 0


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_state = GameState.new_game(_loader, "FRA")
	_state.year = 2026
	_state.month = 1
	if not _loader.errors.is_empty() or not _state.errors.is_empty():
		_fail("premise: data or new game reported errors")
		_finish()
		return
	var themed := Control.new()
	UiTheme.apply_for(themed, _loader.nations["FRA"])  # France's accent, as the game sets it
	themed.free()
	_check_opening()
	for _i in MONTHS:
		_state.month += 1
		WorldMonth.tick_month(_state, _loader)
	_check_months()
	_check_families_sum_to_the_pull()
	_check_every_source_has_words()
	_check_list_blocks()
	_check_a_month_without_causes()
	_check_bloc_band()
	_panel = PollingPanel.new()
	root.add_child(_panel)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_panel.size = Vector2(1191, 800)
			_panel.setup(_state, _loader)
			_panel.calm_requested.connect(func(tab: String, bloc: String) -> void: _asked.append([tab, bloc]))
			_panel._refresh()
		3:
			_check_today_is_picked()
			_check_pick_drives_the_list()
			_check_keys_and_click()
		5:
			_check_doors()
			_check_colours()
			_check_old_save_screen()
		7:
			_check_old_save_words()
			_finish()
	return false


# --- The records -------------------------------------------------------------

func _families() -> Dictionary:
	return _loader.cause_families


func _check_opening() -> void:
	var months: Array = ApprovalRecord.months(_state, _families())
	_equal("a new game's months", months.size(), 1)
	if months.size() != 1:
		return
	var m: Dictionary = months[0]
	_check(bool(m["opening"]) and not bool(m["recorded"]), "a new game's month is the opening one, with no causes")
	var want := PollNoise.displayed(PollNoise.poll_id(2026, 1), "overall", _state.player().overall_approval_pct)
	_near("the opening month's poll today", float(m["poll"]), want)


func _check_months() -> void:
	var months: Array = ApprovalRecord.months(_state, _families())
	_equal("months of the term, the opening one included", months.size(), MONTHS + 1)
	if months.size() != MONTHS + 1:
		return
	_check(bool(months[0]["opening"]) and not bool(months[0]["recorded"]) and is_nan(float(months[0]["poll"])),
		"after the first close the opening month has no poll and no causes")
	var last: Dictionary = months[-1]
	_equal("the last month is today", [last["year"], last["month"]], [_state.year, _state.month])
	for i in range(1, months.size()):
		var entry: Dictionary = _state.history[i - 1]
		var id := PollNoise.poll_id(int(entry["year"]), int(entry["month"]))
		_near("month %d poll" % i, float(months[i]["poll"]), PollNoise.displayed(id, "overall", float(entry["overall_approval_pct"])))
		_near("month %d pull" % i, float(months[i]["pull"]), float(Opinion.causes_of(entry)["target"]))


func _check_families_sum_to_the_pull() -> void:
	for m in ApprovalRecord.months(_state, _families()):
		if not bool(m["recorded"]):
			continue
		var sum := K.APPROVAL_NEUTRAL
		for id in m["families"]:
			sum += float(m["families"][id])
		_near("families of %d/%d sum to the pull" % [m["year"], m["month"]], sum, float(m["pull"]))
		_check(not (m["rows"] as Dictionary).has("neutral"), "the baseline is no cause")


## Every source the sim can book reads as words with a door or a note, never as its id.
func _check_every_source_has_words() -> void:
	var keys: Array = ["time_in_office", "competence", "programme", "unrest", "clamp", "direct"]
	for source in ["start", "bound", "earlier", "acts", "addresses", "government", "events", "referendum", "units",
			"investment", "laws", "campaign", "pledges", "programme", "diplomacy", "energy", "firms", "projects", "region_funds"]:
		keys.append("direct:%s" % source)
	for issue in K.ISSUE_KEYS:
		keys.append("issue:%s" % issue)
	for kind in _state.player().tax_library:
		keys.append("issue:tax_%s" % kind)
	for key in keys:
		var words: Dictionary = ApprovalRecord.words(key, 1.0, _state.player())
		var label := String(words["shown"])
		_check(label != "" and not label.contains("_") and not label.contains(":") and label != ApprovalRecord.OTHER, "%s reads '%s'" % [key, label])
	_equal("a source nobody named", String(ApprovalRecord.words("direct:xyz_new", 1.0, _state.player())["shown"]), ApprovalRecord.OTHER)
	_equal("a new mandate", String(ApprovalRecord.words("time_in_office", 2.0, _state.player())["note"]), "passes by itself")
	_equal("wear of office", String(ApprovalRecord.words("time_in_office", -2.0, _state.player())["note"]), "comes with time")


func _check_list_blocks() -> void:
	var record := {"rows": {"time_in_office": 2.4, "issue:growth": 0.8, "issue:inflation": 0.4, "issue:jobs": -0.2,
		"issue:health": 0.3, "issue:defence": -0.25, "issue:pensions": 0.2, "issue:education": 0.1, "issue:europe": 0.06,
		"issue:public_finances": 0.01, "direct:events": -0.5, "unrest": -0.1, "clamp": 0.0}}
	var blocks: Array = ApprovalRecord.blocks(record, _families(), _state.player())
	var order: Array = blocks.map(func(b: Dictionary) -> String: return String(b["family"]))
	_equal("families by the size of their pull", order, ["time_in_office", "economy", "decisions", "budget", "street"])
	if order.size() != 5:
		return
	var budget: Dictionary = blocks[3]
	_equal("three causes shown", (budget["causes"] as Array).size(), 3)
	_equal("the biggest first", (budget["causes"] as Array).map(func(c: Dictionary) -> String: return String(c["key"])),
		["issue:health", "issue:defence", "issue:pensions"])
	_equal("the rest are counted", int(budget["rest"]), 2)
	_near("and summed", float(budget["rest_pts"]), 0.16)
	_check(bool(blocks[0]["single"]) and bool(blocks[4]["single"]) and not bool(blocks[1]["single"]), "a one-member family is one line")


func _check_a_month_without_causes() -> void:
	var entry: Dictionary = _state.history[2]
	var kept = entry["approval_causes_by_bloc"]
	entry.erase("approval_causes_by_bloc")
	var m: Dictionary = ApprovalRecord.months(_state, _families())[3]
	_check(not bool(m["recorded"]) and not bool(m["opening"]) and is_nan(float(m["pull"])), "a month saved without causes says so")
	_check(not is_nan(float(m["poll"])), "and keeps its poll")
	entry["approval_causes_by_bloc"] = kept


## R2: a bloc's change takes a tone only past two polls' margins (6 points).
func _check_bloc_band() -> void:
	var ns = _state.player()
	var now := PollNoise.poll_id(_state.year, _state.month)
	var then := now - ApprovalRecord.BLOC_MONTHS
	var index: int = _state.history.size() - 1 - ApprovalRecord.BLOC_MONTHS
	var keep_then: Dictionary = (_state.history[index]["bloc_approval"] as Dictionary).duplicate()
	var keep_now: Dictionary = ns.bloc_approval.duplicate()
	for case in [[5.9, 0], [6.0, 0], [6.1, 1], [-6.0, 0], [-6.1, -1]]:
		for bloc in K.BLOC_KEYS:
			_state.history[index]["bloc_approval"][bloc] = 50.0 - PollNoise.offset(then, bloc)
			ns.bloc_approval[bloc] = 50.0 + float(case[0]) - PollNoise.offset(now, bloc)
		for tile in ApprovalRecord.blocs(_state, _families()):
			_near("%s change" % tile["id"], float(tile["change"]), float(case[0]))
			_equal("%s tone at %s" % [tile["id"], case[0]], int(tile["tone"]), int(case[1]))
	_state.history[index]["bloc_approval"] = keep_then
	ns.bloc_approval = keep_now
	var tiles: Array = ApprovalRecord.blocs(_state, _families())
	_equal("six tiles", tiles.size(), K.BLOC_KEYS.size())
	var split: Dictionary = Opinion.bloc_causes_of(_state.history[-1])
	var workers: Dictionary = split["workers"]
	var sum := K.APPROVAL_NEUTRAL
	for family in tiles[0]["families"]:
		sum += float(family[1])
	_check(absf(sum - float(workers["target"])) < 0.3, "a tile's families are that bloc's own causes (%.2f against %.2f)" % [sum, workers["target"]])
	var young = GameState.new_game(_loader, "FRA")
	young.year = 2026
	young.month = 1
	for tile in ApprovalRecord.blocs(young, _families()):
		_check(is_nan(float(tile["change"])) and (tile["families"] as Array).is_empty(), "a new game compares nothing")


# --- The screen --------------------------------------------------------------

func _list_text() -> String:
	return _text(_panel._list)


func _check_today_is_picked() -> void:
	_equal("today is picked", _panel.picked(), MONTHS)
	_check(_list_text().containsn("September 2026"), "the list is today's: %s" % _list_text().left(80))
	_check(_list_text().contains("The causes pull toward"), "today pulls, present tense")


func _check_pick_drives_the_list() -> void:
	var months: Array = ApprovalRecord.months(_state, _families())
	_panel.pick_month(3)
	var text := _list_text()
	_check(text.containsn("April 2026"), "the picked month heads the list: %s" % text.left(80))
	_check(text.contains("The causes pulled toward") and text.contains("%.0f%%" % float(months[3]["pull"])), "its pull is printed")
	for block in ApprovalRecord.blocks(months[3], _families(), _state.player()):
		_check(text.contains(ApprovalRecord.figure(float(block["pts"]))), "April's %s figure %s is listed" % [block["family"], ApprovalRecord.figure(float(block["pts"]))])
	_check(text.contains("Poll %.0f%%" % float(months[3]["poll"])), "the list carries the poll the hover gives")
	_equal("both charts mark it", [_panel._polls_chart.picked_index(), _panel._causes_chart.picked_index()], [3, 3])
	_panel.mark_dirty()
	_panel._refresh()
	_equal("a repaint keeps the picked month", _panel.picked(), 3)
	_panel.pick_month(0)
	_check(_list_text().contains("The term opens here"), "the opening month says so")
	_check(not _list_text().contains("pulled toward"), "with no total")


func _check_keys_and_click() -> void:
	for chart in [_panel._polls_chart, _panel._causes_chart]:
		_equal("one tab stop", chart.focus_mode, Control.FOCUS_ALL)
		_equal("with no child to stop on", chart.get_child_count(), 0)
		_panel.pick_month(4)
		_press(chart, "ui_left")
		_equal("left goes a month back", _panel.picked(), 3)
		_press(chart, "ui_right")
		_press(chart, "ui_right")
		_equal("right goes forward", _panel.picked(), 5)
		_press(chart, "ui_home")
		_equal("Home is the first month", _panel.picked(), 0)
		_press(chart, "ui_left")
		_equal("and stays there", _panel.picked(), 0)
		_press(chart, "ui_end")
		_equal("End is today", _panel.picked(), MONTHS)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = Vector2(chart.column_x(2), 40)
		chart._gui_input(click)
		_equal("a click picks the month under it", _panel.picked(), 2)
		var tip: String = chart._get_tooltip(Vector2(chart.column_x(2), 40))
		_check(tip.contains("March 2026"), "the mouse is told the month: %s" % tip)
	var m: Dictionary = ApprovalRecord.months(_state, _families())[2]
	var polls: String = _panel._polls_chart._get_tooltip(Vector2(_panel._polls_chart.column_x(2), 40))
	_check(polls.contains("%.0f%%" % float(m["poll"])) and polls.contains("%.0f" % (float(m["poll"]) - 3.0)), "the poll and its range: %s" % polls)
	var causes: String = _panel._causes_chart._get_tooltip(Vector2(_panel._causes_chart.column_x(2), 40))
	_check(causes.contains("Growth, prices, jobs"), "the families' points: %s" % causes)


func _press(chart: Control, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	chart._gui_input(event)


func _check_doors() -> void:
	_panel.pick_month(MONTHS)
	var doors := _doors(_panel._list)
	_check(not doors.is_empty(), "premise: today's list has a door")
	for door in doors:
		_check(door.custom_minimum_size.x >= 44.0 and door.custom_minimum_size.y >= 24.0, "a door is at least 44 by 24: %s" % door.custom_minimum_size)
		_check(door.tooltip_text.begins_with("Opens") or door.tooltip_text.begins_with("Goes"), "a door says where it leads: '%s'" % door.tooltip_text)
		if door.text.begins_with("Economy"):
			_asked.clear()
			door.pressed.emit()
			_equal("the Economy door", _asked, [["economy", ""]])


func _doors(node: Node) -> Array:
	var out: Array = []
	if node is Button:
		out.append(node)
	for child in node.get_children():
		out.append_array(_doors(child))
	return out


func _check_colours() -> void:
	var want := ChartStyle.series_for(UiTheme.accent())
	want.reverse()
	var got: Array = ApprovalRecord.family_colors()
	_equal("the families wear the chart tokens under the accent", got, want)
	_equal("France's are the picked picture's five", got.map(func(c: Color) -> String: return c.to_html(false)),
		["9085e9", "d55181", "c98500", "199e70", "d95926"])
	_equal("the stacked chart draws them", _panel._causes_chart.colors(), got)


func _check_old_save_screen() -> void:
	for entry in _state.history:
		entry.erase("approval_causes_by_bloc")
	_panel.mark_dirty()
	_panel._refresh()


func _check_old_save_words() -> void:
	_panel.pick_month(MONTHS)
	_check(_list_text().contains("No causes were recorded for this month"), "an old save's month says so: %s" % _list_text())
	_check(_text(_panel).contains("No causes recorded yet"), "and so does the chart's place")


func _text(node: Node) -> String:
	var out := ""
	if node is Label or node is Button:
		if (node as Control).visible:
			out += String(node.get("text")) + "\n"
	elif node is RichTextLabel:
		out += (node as RichTextLabel).get_parsed_text() + "\n"
	for child in node.get_children():
		if not child.is_queued_for_deletion():
			out += _text(child)
	return out


# --- Harness -----------------------------------------------------------------

func _check(ok: bool, message: String) -> void:
	if not ok:
		_fail(message)


func _equal(what: String, got, want) -> void:
	if got != want:
		_fail("%s: got %s, wanted %s" % [what, got, want])


func _near(what: String, got: float, want: float) -> void:
	if is_nan(got) or absf(got - want) > 1.0e-6:
		_fail("%s: got %f, wanted %f" % [what, got, want])


func _fail(message: String) -> void:
	if _failures.size() < 30:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_approval_record: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
