extends SceneTree

## Headless test: godot --headless --script res://tests/test_programme_ruler.gd
## Non-zero exit on any failure.
##
## The programme figure as a start-to-goal ruler (the author's pick A, 2026-11-28): the read behind it
## (done, wrong way, at goal, past goal, no start), the Presidency lane and the top strip that draw it,
## no percentage of the way done on either, and the surplus worded by its size (the author's rule of the same day).
## Entries are picked off the loader by property, never by id.

const ProgrammeDistance = preload("res://src/ui/programme_distance.gd")
const ProgrammeRuler = preload("res://src/ui/programme_ruler.gd")
const ProgrammeK = preload("res://src/sim/programme_constants.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const StripChildren = preload("res://src/ui/strip_children.gd")
const PriorityWords = preload("res://src/ui/priority_words.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const TopBar = preload("res://src/ui/top_bar.gd")

const DOWN := {"goal_value": 7.0, "progressbar": "down", "unit": "%", "current_value": "unemployment_pct"}
const UP := {"goal_value": 53.0, "progressbar": "up", "unit": "%", "current_value": "growth_annual_pct"}
const DEFICIT := {"goal_value": 3.0, "progressbar": "down", "unit": "pct_gdp", "current_value": "deficit_pct_gdp"}

var _failures: Array[String] = []
var _main
var _frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false  # let the scene's _ready() run
	_check_the_states()
	_check_the_surplus_words()
	_check_a_share_names_gdp_once()
	if _main._state == null:
		_fail("main scene did not build a GameState")
	else:
		_check_the_lane()
		_check_the_end_labels()
		_check_the_strip()
		_check_the_pick()
	_finish()
	return false


## [name, terms, start, now, kind, done, wrong, the words in order]
func _check_the_states() -> void:
	var K := ProgrammeDistance.Kind
	var cases := [
		["nothing moved", DOWN, 7.4, 7.4001, K.IDLE, 0.0, 0.0, ["0.00 of 0.40 pt done"]],
		["part done", DOWN, 7.4, 7.2, K.DONE, 0.2, 0.0, ["▼ 0.20 of 0.40 pt done"]],
		["part done upward", UP, 50.0, 51.0, K.DONE, 1.0, 0.0, ["▲ 1.00 of 3.00 pt done"]],
		["wrong way, the figure rose", DOWN, 7.4, 7.45, K.WRONG, 0.0, 0.05, ["0.00 of 0.40 pt done", "▲ 0.05 pt wrong way"]],
		["wrong way, the figure fell", UP, 50.0, 49.0, K.WRONG, 0.0, 1.0, ["0.00 of 3.00 pt done", "▼ 1.00 pt wrong way"]],
		["at the goal", DOWN, 7.4, 7.0, K.MET, 0.4, 0.0, ["0.40 of 0.40 pt done", "✓ at the goal"]],
		["past the goal", DOWN, 7.4, 6.9, K.PAST, 0.4, 0.0, ["0.40 of 0.40 pt done", "▼ 0.10 pt past the goal"]],
		["past the goal upward", UP, 50.0, 54.0, K.PAST, 3.0, 0.0, ["3.00 of 3.00 pt done", "▲ 1.00 pt past the goal"]],
		["no start kept", DOWN, NAN, 7.45, K.NONE, 0.0, 0.0, ["now 7.45% · goal 7.00%"]],
		["met at the start", DOWN, 6.8, 6.9, K.NONE, 0.0, 0.0, ["now 6.90% · goal 7.00%"]],
		["a surplus, no start", DEFICIT, NAN, -0.5, K.NONE, 0.0, 0.0, ["now surplus 0.50% of GDP · goal 3.00% of GDP"]],
	]
	for case in cases:
		var read: Dictionary = ProgrammeDistance.split(case[1], case[2], case[3])
		if read["kind"] != case[4]:
			_fail("%s: kind %s, expected %s" % [case[0], read["kind"], case[4]])
		if absf(float(read["done"]) - float(case[5])) > 0.001 or absf(float(read["wrong"]) - float(case[6])) > 0.001:
			_fail("%s: done %s wrong %s, expected %s and %s" % [case[0], read["done"], read["wrong"], case[5], case[6]])
		var said: Array = ProgrammeDistance.parts(read).map(func(p): return String(p["text"]))
		if said != case[7]:
			_fail("%s: says %s, expected %s" % [case[0], said, case[7]])
	# The sentence the other surfaces print keeps the surplus worded too.
	var sentence := ProgrammeDistance.words(DEFICIT, NAN, -0.5)
	if sentence != "Deficit now surplus 0.50% of GDP · goal 3.00% of GDP":
		_fail("the distance sentence reads a surplus as '%s'" % sentence)


## A share of GDP's ruler ends say "of GDP" once, at the goal, so the two never run together.
func _check_a_share_names_gdp_once() -> void:
	var seen := ProgrammeDistance.split(DEFICIT, 4.84, 4.0)
	var start := ProgrammeDistance.figure(seen, seen["start"], true)
	var goal := ProgrammeDistance.figure(seen, seen["goal"])
	if start != "4.84%" or goal != "3.00% of GDP":
		_fail("the ends of a share's ruler read '%s' and '%s'" % [start, goal])


## Two places printed a surplus as a negative deficit: the briefing's budget line and the strip's issue line.
func _check_the_surplus_words() -> void:
	var state := {"history": [{"deficit_pct_gdp": -1.2}]}
	var ns := Node.new()
	var holder := _Holder.new()
	holder.history = state["history"]
	holder.ns = ns
	var standing := PriorityWords.title({"kind": "budget", "subject": "balance", "standing": true}, holder, null)
	if standing != "Surplus: 1.20% of GDP":
		_fail("the briefing's standing line reads a surplus as '%s'" % standing)
	var shrinking := PriorityWords.title({"kind": "budget", "subject": "deficit", "standing": false}, holder, null)
	if shrinking != "The surplus is shrinking":
		_fail("a shrinking surplus reads '%s'" % shrinking)
	holder.history = [{"deficit_pct_gdp": 2.5}]
	standing = PriorityWords.title({"kind": "budget", "subject": "balance", "standing": true}, holder, null)
	if standing != "Deficit: 2.50% of GDP":
		_fail("the briefing's standing line reads a deficit as '%s'" % standing)
	shrinking = PriorityWords.title({"kind": "budget", "subject": "deficit", "standing": false}, holder, null)
	if shrinking != "The deficit is widening":
		_fail("a widening deficit reads '%s'" % shrinking)
	# One threshold for every surface, at the printed precision (#473 pass 2): a surplus of 0.03 is one everywhere,
	# one under half the last printed digit is nowhere.
	for edge in [[-0.03, "Surplus: 0.03% of GDP", "Surplus 0.03% of GDP now", "surplus 0.03% of GDP"],
			[-0.003, "Deficit: 0.00% of GDP", "Deficit 0.00% of GDP now", "0.00% of GDP"]]:
		holder.history = [{"deficit_pct_gdp": edge[0]}]
		standing = PriorityWords.title({"kind": "budget", "subject": "balance", "standing": true}, holder, null)
		if standing != edge[1]:
			_fail("at %s the briefing reads '%s', expected '%s'" % [edge[0], standing, edge[1]])
		var figured: String = ProgrammeDistance.figure(ProgrammeDistance.split(DEFICIT, NAN, edge[0]), edge[0])
		if figured != edge[3]:
			_fail("at %s the programme figure reads '%s', expected '%s'" % [edge[0], figured, edge[3]])
		if _main._state != null:
			var own = _main._state.player()
			var held: Array = [own.deficit_pct_gdp, own.start_deficit_pct_gdp]
			own.deficit_pct_gdp = edge[0]
			own.start_deficit_pct_gdp = 5.2
			var said := StripChildren._issue_operands(own, "public_finances")
			if not said.begins_with(edge[2]):
				_fail("at %s the strip's line reads '%s', expected '%s…'" % [edge[0], said, edge[2]])
			own.deficit_pct_gdp = held[0]
			own.start_deficit_pct_gdp = held[1]
	ns.free()
	if _main._state == null:
		return
	var player = _main._state.player()
	var kept: Array = [player.deficit_pct_gdp, player.start_deficit_pct_gdp]
	var cases := [
		[5.4, 5.2, "Deficit 5.40% of GDP now, 5.20% of GDP at the start."],
		[-0.5, 5.2, "Surplus 0.50% of GDP now, a deficit of 5.20% of GDP at the start."],
		[1.0, -0.3, "Deficit 1.00% of GDP now, a surplus of 0.30% of GDP at the start."],
		[-0.5, -0.3, "Surplus 0.50% of GDP now, 0.30% of GDP at the start."],
	]
	for case in cases:
		player.deficit_pct_gdp = case[0]
		player.start_deficit_pct_gdp = case[1]
		var line := StripChildren._issue_operands(player, "public_finances")
		if line != case[2]:
			_fail("the strip's public finances line reads '%s', expected '%s'" % [line, case[2]])
	player.deficit_pct_gdp = kept[0]
	player.start_deficit_pct_gdp = kept[1]


## PriorityWords.title reads state.player() and state.history only.
class _Holder:
	var history: Array = []
	var ns
	func player():
		return ns


func _entry(field: String) -> Dictionary:
	for e in _main._loader.programme:
		if String(e["current_value"]) == field:
			return e
	_fail("no programme entry is judged on %s" % field)
	return {}


func _row(terms: Dictionary, start := NAN, status := ProgrammeK.STATUS_ACTIVE) -> Dictionary:
	var ns = _main._state.player()
	var row := {"entry_id": String(terms["id"]), "chosen_term": int(ns.terms_served), "months_live": 0,
		"status": status, "concluded_term": -1, "concluded_term_month": -1}
	if status != ProgrammeK.STATUS_ACTIVE:
		row["concluded_term"] = int(ns.terms_served)
		row["concluded_term_month"] = int(ns.months_in_term)
	if not is_nan(start):
		row["start"] = start
	return row


func _draw_page() -> void:
	var page = _main._overview_panel
	_main._windows.open("overview")
	page.mark_dirty()
	page._process(0.0)


func _live(under: Node, script: Script) -> Array:
	var out: Array = []
	for node in under.find_children("*", "", true, false):
		if node.get_script() == script and not node.is_queued_for_deletion() and node.is_visible_in_tree():
			out.append(node)
	return out


func _text(node: Node) -> String:
	if node.is_queued_for_deletion():
		return ""
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _check_the_lane() -> void:
	var ns = _main._state.player()
	var jobs := _entry("unemployment_pct")
	if jobs.is_empty():
		return
	var goal := float(jobs["goal_value"])
	var kept: Array = ns.programme
	var truth: float = ns.unemployment_pct
	ns.programme = [_row(jobs, goal + 0.4)]
	ns.unemployment_pct = goal + 0.45
	_draw_page()
	var box = _main._overview_panel._term_box
	var said := _text(box)
	for want in ["start %.2f%%" % (goal + 0.4), "goal %.2f%%" % goal, "▲ 0.05 pt wrong way"]:
		if not said.contains(want):
			_fail("the lane does not say '%s': %s" % [want, said])
	# The wrong way says only itself (C3's cut list): the ruler already shows that nothing is done.
	if said.contains("0.00 of 0.40 pt done"):
		_fail("a goal going the wrong way still says what is done: %s" % said)
	if _live(box, ProgrammeRuler).size() != 1:
		_fail("a running goal with a start draws %d rulers, expected 1" % _live(box, ProgrammeRuler).size())
	for bar in box.find_children("*", "ProgressBar", true, false):
		if not bar.is_queued_for_deletion():
			_fail("the lane still draws a progress bar")
	_no_percent(box, "the lane", jobs)
	for drawn in _live(box, ProgrammeRuler):
		if str(drawn.get("halo")) != str(UiTheme.SHEET):
			_fail("the lane's dot has no sheet halo: %s" % drawn.get("halo"))
	var lane: Dictionary = TermReads.goal_lanes(_main._state, _main._loader)[0]
	if String(lane.get("start_text", "")) != "start %.2f%%" % (goal + 0.4) or String(lane.get("goal_text", "")) != "goal %.2f%%" % goal:
		_fail("the chart's labels read '%s' and '%s'" % [lane.get("start_text"), lane.get("goal_text")])

	# Two running goals stack one lane each.
	var growth := _entry("growth_annual_pct")
	ns.programme = [_row(jobs, goal + 0.4), _row(growth, ns.growth_annual_pct)]
	_draw_page()
	if _live(box, ProgrammeRuler).size() != 2:
		_fail("two running goals draw %d rulers" % _live(box, ProgrammeRuler).size())

	# A share of GDP's longer ends do not make its ruler longer than the next row's (frames, 2026-12-04).
	var debt := _entry("debt_to_gdp_pct")
	ns.programme = [_row(debt, float(debt["goal_value"]) + 9.0), _row(jobs, goal + 0.4)]
	_draw_page()
	var columns: Array = _live(box, ProgrammeRuler).map(func(r): return r.get_parent())
	var ends := 0.0
	for label: Label in columns[0].find_children("*", "Label", true, false):
		ends += label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label.get_theme_font_size("font_size")).x
	if columns.size() != 2 or ends <= 150.0 or columns[0].custom_minimum_size.x < ends \
			or not is_equal_approx(columns[0].custom_minimum_size.x, columns[1].custom_minimum_size.x):
		_fail("the two rulers' columns do not share a width that holds %.0f px of ends: %s" % [ends,
			columns.map(func(c): return c.custom_minimum_size.x)])
	# "start" stays on its tick in every row, a clear gap before "goal" (Design's gate on #501): the column makes the room.
	for column: Control in columns:
		var labels: Array = column.find_children("*", "Label", true, false)
		for label: Label in labels:
			label.update_minimum_size()  # still the stale 1 px of the frame that built it
		column.size = Vector2(column.custom_minimum_size.x, 120.0)
		_sort(column)
		var drawn = _live(column, ProgrammeRuler)[0]
		var tick: float = drawn.global_position.x + drawn.start_x()
		var from: Rect2 = labels[0].get_global_rect()
		if absf(from.position.x - tick) > 2.0 or labels[1].global_position.x - from.end.x < 11.0:
			_fail("'%s' begins at x %.0f, its tick at %.0f, %.0f px before '%s'" % [labels[0].text, from.position.x,
				tick, labels[1].global_position.x - from.end.x, labels[1].text])

	# No start kept: the sentence, no ruler, no start label.
	ns.programme = [_row(jobs)]
	_draw_page()
	said = _text(box)
	if _live(box, ProgrammeRuler).size() != 0:
		_fail("a goal with no start figure draws a ruler")
	if not said.contains("Unemployment now %.2f%% · goal %.2f%%" % [goal + 0.45, goal]):
		_fail("a goal with no start figure does not say where it stands: %s" % said)
	lane = TermReads.goal_lanes(_main._state, _main._loader)[0]
	if String(lane.get("start_text", "")) != "":
		_fail("a goal with no start figure labels a start: '%s'" % lane.get("start_text"))

	# Concluded: the verdict's glyph and word, no ruler.
	for verdict in [[ProgrammeK.STATUS_COMPLETE, "✓ Delivered"], [ProgrammeK.STATUS_FAIL, "✗ Missed"],
			[ProgrammeK.STATUS_INVALID, "— Overtaken"]]:
		ns.programme = [_row(jobs, goal + 0.4, verdict[0])]
		_draw_page()
		said = _text(box)
		if _live(box, ProgrammeRuler).size() != 0 or not said.contains(verdict[1]):
			_fail("a concluded goal reads with a ruler or without '%s': %s" % [verdict[1], said])
	ns.programme = kept
	ns.unemployment_pct = truth


## Each end's words stand at its tick (#473 pass 2): "start" begins at the start tick, clear of the wrong-way zone, and
## "goal" ends at the goal's.
func _check_the_end_labels() -> void:
	# [start, goal, whether the start still has room to begin at its tick]; the last is the widest a lane can print (the
	# debt goal's -- a surplus start never has a distance on a goal of 0 or more).
	for pair in [["start 7.40%", "goal 7.00%", true], ["start 8.68%", "goal 0.00% of GDP", false],
			["start 116.67%", "goal 115.00% of GDP", false]]:
		var start_text: String = pair[0]
		var goal_text: String = pair[1]
		var gutter := VBoxContainer.new()
		root.add_child(gutter)
		ProgrammeRuler.picture(gutter, {"status": ProgrammeK.STATUS_ACTIVE, "start_text": start_text, "goal_text": goal_text,
			"read": ProgrammeDistance.split(DOWN, 7.4, 7.45)})
		gutter.size = Vector2(224.0, 120.0)
		_sort(gutter)
		var ruler = _live(gutter, ProgrammeRuler)[0]
		var from := _label(gutter, start_text)
		var to := _label(gutter, goal_text)
		var tick: float = ruler.global_position.x + ruler.start_x()
		if pair[2] and absf(from.global_position.x - tick) > 2.0:
			_fail("'%s' begins at x %.0f, its tick at %.0f" % [start_text, from.global_position.x, tick])
		if absf(to.get_global_rect().end.x - ruler.get_global_rect().end.x) > 2.0 or from.get_global_rect().intersects(to.get_global_rect()):
			_fail("'%s' is not at the goal's end, clear of '%s': %s and %s" % [goal_text, start_text, to.get_global_rect(), from.get_global_rect()])
		if gutter.get_combined_minimum_size().x > 224.0:
			_fail("'%s' and '%s' widen the lane's gutter to %.0f px" % [start_text, goal_text, gutter.get_combined_minimum_size().x])
		gutter.free()


## Containers sort a frame later; a check reads positions now.
func _sort(node: Node) -> void:
	if node is Container:
		node.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children():
		_sort(child)


func _label(under: Node, text: String) -> Label:
	for node in under.find_children("*", "Label", true, false):
		if (node as Label).text == text:
			return node
	_fail("no label reads '%s'" % text)
	return Label.new()


## No progress percentage: nothing in the programme rows ends a figure with "%".
func _no_percent(box: Node, where: String, terms: Dictionary) -> void:
	for ruler in _live(box, ProgrammeRuler):
		var gutter: String = _text(ruler.get_parent())
		# A goal's own figures carry their unit ("7.40%", two places); a share of the way done would be a whole number.
		if RegEx.create_from_string("(?<![0-9.,])[0-9]+ ?%").search(gutter) != null:
			_fail("%s prints a percentage beside '%s': %s" % [where, terms["id"], gutter])


func _check_the_strip() -> void:
	var state = _main._state
	var ns = state.player()
	var jobs := _entry("unemployment_pct")
	var goal := float(jobs["goal_value"])
	var kept: Array = ns.programme
	var truth: float = ns.unemployment_pct
	var approval_truth: float = ns.overall_approval_pct
	ns.programme = [_row(jobs, goal + 0.4)]
	ns.unemployment_pct = goal + 0.45
	var reading := StripReadings.read("programme", state, _main._loader)
	if String(reading["text"]) != "▲ 0.05 pt wrong way":
		_fail("the strip's programme reads '%s'" % reading["text"])
	_main._update_top_bar()
	var bar = _main._top_bar
	var box: Control = bar.figure_box("programme")
	var change: Label = bar._changes["programme"]
	if change.text != "▲ 0.05 pt wrong way" or change.theme_type_variation != UiTheme.BAD_TEXT:
		_fail("the strip's cell says '%s' in %s" % [change.text, change.theme_type_variation])
	if _live(box, ProgrammeRuler).size() != 1:
		_fail("the strip's cell draws %d rulers" % _live(box, ProgrammeRuler).size())
	if bar._figure_values["programme"].text.contains("%"):
		_fail("the strip's cell still prints '%s'" % bar._figure_values["programme"].text)
	for drawn in _live(box, ProgrammeRuler):
		if drawn.get("halo") == null or (drawn.get("halo") as Color).a > 0.0:
			_fail("the strip's dot paints a disc on the glass (halo %s)" % drawn.get("halo"))
	_check_the_tile(bar, "with a ruler")
	ns.programme = [_row(jobs)]
	_main._update_top_bar()
	_check_the_tile(bar, "with no ruler")
	_sort(box)
	var caption: Label = bar._figure_captions["programme"]
	# The words' ROW starts one row gap under the caption; a blank row between them is 13 px and more. Measured at the row,
	# not the words: the row is held at the arrows' line height, which differs by platform, and the words centre in it.
	var gap: float = (change.get_parent() as Control).global_position.y - caption.get_global_rect().end.y
	if gap > TopBar.FIGURE_LINE_GAP + 2.0:
		_fail("with no start a blank line of %.0f px stands between the caption and the words" % gap)
	if _live(box, ProgrammeRuler).size() != 0 or change.text != "now %.2f%% · goal %.2f%%" % [goal + 0.45, goal]:
		_fail("with no start the cell says '%s' with %d rulers" % [change.text, _live(box, ProgrammeRuler).size()])

	# Approval is the poll at both ends, never the truth.
	var polled := {}
	for e in _main._loader.programme:
		if String(e["current_value"]) == TermReads.APPROVAL_FIELD and String(e["progressbar"]) == "up":
			polled = e
			break
	if polled.is_empty():
		_fail("no approval goal rises, so the strip's poll check has nothing to read")
		ns.programme = kept
		ns.unemployment_pct = truth
		return
	var start := float(polled["goal_value"]) - 10.0
	ns.overall_approval_pct = start + 4.0
	ns.programme = [_row(polled, start)]
	var id := PollNoise.poll_id(state.year, state.month)
	var want: String = ProgrammeDistance.parts(ProgrammeDistance.split(polled,
		PollNoise.displayed(id, PollingPanel.HEADLINE_KEY, start),
		PollNoise.displayed(id, PollingPanel.HEADLINE_KEY, ns.overall_approval_pct)))[-1]["text"]
	var true_words: String = ProgrammeDistance.parts(ProgrammeDistance.split(polled, start, ns.overall_approval_pct))[-1]["text"]
	if want == true_words:
		_fail("premise: the poll reads as the truth, so nothing below proves anything: '%s'" % want)
	reading = StripReadings.read("programme", state, _main._loader)
	if String(reading["text"]) != want:
		_fail("an approval goal's cell reads '%s', the polls say '%s'" % [reading["text"], want])
	# A start again, after the cell with none: the words go back under the ruler.
	_main._update_top_bar()
	_sort(box)
	var drawn: Array = _live(box, ProgrammeRuler)
	if drawn.size() != 1 or drawn[0].global_position.y >= change.global_position.y:
		_fail("after a cell with no start the words do not return under the ruler")
	ns.programme = kept
	ns.unemployment_pct = truth
	ns.overall_approval_pct = approval_truth


## With several goals running, one going the wrong way takes the tile before the nearest deadline (Design T1 on #473:
## a green tile while another goal went backwards); otherwise the nearest deadline keeps it.
func _check_the_pick() -> void:
	var state = _main._state
	var ns = state.player()
	var open := _entry("unemployment_pct")
	var timed := _entry("deficit_pct_gdp")
	if open.is_empty() or timed.is_empty():
		return
	if int(open.get("timeout_months", 0)) != 0 or int(timed.get("timeout_months", 0)) <= 0:
		_fail("premise: one goal needs a deadline and the other none")
		return
	var kept: Array = ns.programme
	var truth: Array = [ns.unemployment_pct, ns.deficit_pct_gdp]
	var open_goal := float(open["goal_value"])
	var timed_goal := float(timed["goal_value"])
	ns.deficit_pct_gdp = timed_goal + 2.0
	ns.unemployment_pct = open_goal + 0.45
	# [name, the timed goal's start, the open goal's start, the entry the tile must price]
	for case in [["only the later goal goes the wrong way", timed_goal + 3.0, open_goal + 0.4, open],
			["neither goes the wrong way", timed_goal + 3.0, open_goal + 0.9, timed],
			["both go the wrong way", timed_goal + 1.0, open_goal + 0.4, timed],
			["only the nearer goal goes the wrong way", timed_goal + 1.0, open_goal + 0.9, timed]]:
		for rows in [[_row(timed, case[1]), _row(open, case[2])], [_row(open, case[2]), _row(timed, case[1])]]:
			ns.programme = rows
			var reading := StripReadings.read("programme", state, _main._loader)
			var want: String = ProgrammeDistance.parts(ProgrammeDistance.read(state, case[3]))[-1]["text"]
			if String(reading["text"]) != want:
				_fail("%s (%s first): the tile reads '%s', expected '%s' of %s"
					% [case[0], rows[0]["entry_id"], reading["text"], want, case[3]["id"]])
	ns.programme = kept
	ns.unemployment_pct = truth[0]
	ns.deficit_pct_gdp = truth[1]


## The cell draws no blank figure beside its picture, and stands level with the money's tile (#473 pass 2).
func _check_the_tile(bar, label: String) -> void:
	if bar._figure_values["programme"].visible:
		_fail("%s the cell keeps its empty figure" % label)
	var mine: float = bar.figure_box("programme").get_combined_minimum_size().y
	var money: float = bar.figure_box("deficit").get_combined_minimum_size().y
	if not is_equal_approx(mine, money):
		_fail("%s the cell stands %.0f px tall, the money's tile %.0f" % [label, mine, money])


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_programme_ruler: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
