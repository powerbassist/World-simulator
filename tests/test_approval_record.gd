extends SceneTree

## Headless test: godot --headless --script res://tests/test_approval_record.gd
## Non-zero exit on any failure.
##
## V5.3, approval causes option C "The record": the Society screen's month records
## (the poll, where the causes pulled, the five families, the votes, never more than
## 24 months), the picked month driving the list, the legend's cause words, the bloc
## tiles' neutral band, the months with no causes, the doors, the street and the
## family colours.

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
	_check_legend_words()
	_check_list_blocks()
	_check_window_and_votes()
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
			_check_tiles_name_their_rows()
			_check_list_tip_holds_booked_causes()
			_check_a_refused_street_is_dropped()
			_check_no_loader_keeps_the_tiles()
		5:
			_check_doors()
			_check_colours()
			_check_a_vote_has_its_row()
			_books_lose_focus_to_a_street_door()
		9:
			_check_landed_on_the_street()
			_check_old_save_screen()
		11:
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
	_check(not bool(m["vote"]) and ApprovalRecord.vote_ids(_state).is_empty(), "a new game has counted no vote")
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


## A family's legend tip is its causes' own words, the card's: nothing the table does
## not give it, no id, and the causes this game booked.
func _check_legend_words() -> void:
	var booked := [{"rows": {"issue:tax_vat": 0.2, "direct:diplomacy": 0.1}}]
	var looks: Dictionary = ApprovalRecord.family_looks(_families(), booked)
	for pair in [["time_in_office", "New mandate"], ["time_in_office", "Wear of office"], ["economy", "Unemployment"],
			["budget", "VAT"], ["decisions", "Diplomacy"], ["decisions", "Your record"], ["street", "The street"]]:
		_check(String(looks[pair[0]]["holds"]).contains(pair[1]), "%s holds %s: %s" % [pair[0], pair[1], looks[pair[0]]["holds"]])
	for id in looks:
		var holds := String(looks[id]["holds"])
		_check(holds != "" and not holds.contains("_") and not holds.contains("Other causes"), "%s reads '%s'" % [id, holds])
	_check(not String(looks["budget"]["holds"]).contains("Unemployment"), "a row stands in one family")


func _check_list_blocks() -> void:
	var record := {"rows": {"time_in_office": 2.4, "issue:growth": 0.8, "issue:inflation": 0.4, "issue:jobs": -0.2,
		"issue:health": 0.3, "issue:defence": -0.25, "issue:pensions": 0.2, "issue:education": 0.1, "issue:europe": 0.06,
		"issue:public_finances": 0.01, "direct:events": -0.5, "unrest": -0.1, "clamp": 0.0}}
	var blocks: Array = ApprovalRecord.blocks(record, _families())
	var order: Array = blocks.map(func(b: Dictionary) -> String: return String(b["family"]))
	_equal("families by the size of their pull", order, ["time_in_office", "economy", "decisions", "budget", "street"])
	if order.size() != 5:
		return
	var budget: Dictionary = blocks[3]
	_equal("three causes shown", (budget["causes"] as Array).size(), 3)
	_equal("the biggest first", (budget["causes"] as Array).map(func(c: Dictionary) -> String: return String(c["key"])),
		["issue:health", "issue:defence", "issue:pensions"])
	_equal("the rest are counted, the one too small to print included", int(budget["rest"]), 3)
	_near("and summed", float(budget["rest_pts"]), 0.17)
	_check(bool(blocks[0]["single"]) and bool(blocks[4]["single"]) and not bool(blocks[1]["single"]), "a one-member family is one line")
	var crumbs: Array = ApprovalRecord.blocks({"rows": {"issue:health": 0.3, "issue:europe": 0.01}}, _families())
	_check(crumbs.size() == 1 and bool(crumbs[0]["single"]) and int(crumbs[0]["rest"]) == 0, "crumbs that add to nothing are no row: %s" % [crumbs])
	# One printable cause among small ones: the family's sum never stands under its name.
	var mixed: Array = ApprovalRecord.blocks({"rows": {"issue:health": 0.06, "issue:defence": -0.04,
		"issue:pensions": -0.04, "issue:education": -0.04, "issue:europe": -0.04}}, _families())
	_equal("one family", mixed.size(), 1)
	if mixed.size() == 1:
		_check(not bool(mixed[0]["single"]), "a cause beside smaller ones is not the family's one line")
		_equal("the small ones are the rest", int(mixed[0]["rest"]), 4)
		_near("with their sum", float(mixed[0]["rest_pts"]), -0.16)


## Both charts show the last 24 months whatever the term, the opening month only while
## the game is younger, and mark the votes the state still remembers.
func _check_window_and_votes() -> void:
	var game = GameState.new_game(_loader, "FRA")
	game.year = 2026
	game.month = 1
	for size in [23, 24, 30]:
		game.history.clear()
		game.year = 2026
		game.month = 1
		for _i in size:
			game.month += 1
			if game.month > 12:
				game.month = 1
				game.year += 1
			game.append_history({"overall_approval_pct": 50.0})
		game.player().months_in_term = 2  # re-elected two months ago
		game.player().terms_served = 1
		var months: Array = ApprovalRecord.months(game, _families())
		_equal("months shown after %d" % size, months.size(), mini(size + 1, 24))
		_equal("the opening month after %d" % size, bool(months[0]["opening"]), size < 24)
		_equal("the last is today after %d" % size, months[-1]["id"], PollNoise.poll_id(game.year, game.month))
		_equal("the months run on after %d" % size, months[-1]["id"] - months[0]["id"], months.size() - 1)
		var voted: Array = months.filter(func(m: Dictionary) -> bool: return m["vote"])
		_equal("one vote marked", voted.map(func(m: Dictionary) -> int: return m["id"]), [months[-1]["id"] - 2])
	game.player().last_election = {"year": game.year, "month": game.month}
	_equal("the assembly's vote too", ApprovalRecord.vote_ids(game).size(), 2)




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
	for block in ApprovalRecord.blocks(months[3], _families()):
		_check(text.contains(ApprovalRecord.figure(float(block["pts"]))), "April's %s figure %s is listed" % [block["family"], ApprovalRecord.figure(float(block["pts"]))])
	_check(text.contains("Poll %.0f%%" % float(months[3]["poll"])), "the list carries the poll the hover gives")
	_equal("both charts mark it", [_panel._polls_chart.picked_index(), _panel._causes_chart.picked_index()], [3, 3])
	_panel.mark_dirty()
	_panel._refresh()
	_equal("a repaint keeps the picked month", _panel.picked(), 3)
	_panel.pick_month(0)
	_check(_list_text().contains("the term opens here"), "the opening month says so")
	_check(not _list_text().contains("POINTS"), "with no head over no figures")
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


## A tile's row is a swatch and a figure: the family's name is on its hover and its
## accessible name, and every tile lists the families in the legend's order.
func _check_tiles_name_their_rows() -> void:
	var names: Array = ApprovalRecord.family_looks(_families()).values().map(
		func(look: Dictionary) -> String: return look["shown"])
	var rows: Array = _panel._below.find_children("*", "HBoxContainer", true, false).filter(
		func(row: Control) -> bool: return not row.is_queued_for_deletion() and row.tooltip_text != "")
	_equal("five rows on each of six tiles", rows.size(), names.size() * K.BLOC_KEYS.size())
	for i in rows.size():
		var row: Control = rows[i]
		var name: String = names[i % names.size()]
		_equal("row %d names its family on hover" % i, row.tooltip_text, name)
		_check(row.accessibility_name.begins_with(name + " "), "row %d reads aloud: '%s'" % [i, row.accessibility_name])
		_check(row.mouse_filter == Control.MOUSE_FILTER_STOP and (row.get_child(0) as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"row %d takes the hover over its swatch" % i)
	for name in names:
		_check(not _text(_panel._below).contains(name), "no tile prints '%s'" % name)


## The list's family hover is the legend's: the causes this game booked included.
func _check_list_tip_holds_booked_causes() -> void:
	var splits: Dictionary = _state.history[-1]["approval_causes_by_bloc"]
	var keep := splits.duplicate(true)
	for bloc in splits:
		splits[bloc]["rows"]["direct:diplomacy"] = 0.6
		splits[bloc]["rows"]["direct:events"] = -0.4
	_panel._refresh()
	_panel.pick_month(MONTHS)
	var tips: Array = _panel._list.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return not label.is_queued_for_deletion() and label.tooltip_text.contains("Your record"))
	_check(tips.size() == 1 and tips[0].tooltip_text.contains("Diplomacy"),
		"the list's family hover holds a booked cause: %s" % [tips.map(func(l: Label) -> String: return l.tooltip_text)])
	_state.history[-1]["approval_causes_by_bloc"] = keep
	_panel._refresh()


## A door whose tab never opened (a scene up) leaves nothing waiting for the next visit.
func _check_a_refused_street_is_dropped() -> void:
	_panel.hide()
	_panel.show_street()
	_check(not _panel._to_street, "a street door on a page that did not open is dropped")
	_panel.show()
	_panel.show_street()
	_panel.setup(_state, _loader)
	_check(not _panel._to_street, "another game owes no jump to the street")
	_panel._refresh()


func _check_no_loader_keeps_the_tiles() -> void:
	var bare = PollingPanel.new()
	root.add_child(bare)
	bare.setup(_state)
	bare._refresh()
	var words := _text(bare._below)
	_check(bare._books != null and words.containsn("Approval by bloc") and words.containsn("What calms the street"),
		"with no loader the tiles and the street's verbs still stand: %s" % words.left(80))
	root.remove_child(bare)
	bare.free()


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


## A vote in view adds the label's own row under the causes.
func _check_a_vote_has_its_row() -> void:
	var before: float = _panel._causes_chart.custom_minimum_size.y
	var served = _state.player().terms_served
	_state.player().terms_served = 1
	var keep = _state.player().months_in_term
	_state.player().months_in_term = 2
	_panel._refresh()
	_check(_panel._causes_chart.custom_minimum_size.y > before, "the chart makes room for the vote's label")
	_state.player().terms_served = served
	_state.player().months_in_term = keep
	_panel._refresh()
	_check(is_equal_approx(_panel._causes_chart.custom_minimum_size.y, before), "and gives it back")


## The street's door stays on this screen: it lands on Books, and asks for no tab.
func _books_lose_focus_to_a_street_door() -> void:
	var doors := _doors(_panel._list)
	if doors.is_empty():
		return
	doors[0].grab_focus()
	var cause := String(doors[0].get_meta("cause"))
	_panel.mark_dirty()
	_panel._refresh()
	var focus: Control = root.gui_get_focus_owner()
	_check(focus != null and String(focus.get_meta("cause", "")) == cause, "a repaint gives the door its focus back")
	_panel._books.grab_focus()
	var old = _panel._books
	_panel._refresh()
	_check(root.gui_get_focus_owner() == _panel._books and _panel._books != old, "and the new Books button")
	_panel._causes_chart.grab_focus()
	_asked.clear()
	_panel._list.door_pressed.emit("street")


func _check_landed_on_the_street() -> void:
	_check(root.gui_get_focus_owner() == _panel._books, "the street's door lands on Books: %s" % root.gui_get_focus_owner())
	_equal("and asks for no tab", _asked, [])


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
	for part in [_panel._causes_chart, _panel._legend] + _panel._pull_legend:
		_check(not part.visible, "no axis and no legend over nothing: %s" % part)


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
