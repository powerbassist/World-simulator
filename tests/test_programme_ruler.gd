extends SceneTree

## Headless test: godot --headless --script res://tests/test_programme_ruler.gd
## Non-zero exit on any failure.
##
## The programme figure as a start-to-goal ruler (the author's pick A, 2026-11-28): the read behind it
## (done, wrong way, at goal, past goal, no start), the Presidency lane and the top strip that draw it,
## no percentage on either, and the surplus worded by its size (the author's rule of the same day).
## Entries are picked off the loader by property, never by id.

const ProgrammeDistance = preload("res://src/ui/programme_distance.gd")
const ProgrammeRuler = preload("res://src/ui/programme_ruler.gd")
const ProgrammeK = preload("res://src/sim/programme_constants.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const StripChildren = preload("res://src/ui/strip_children.gd")
const PriorityWords = preload("res://src/ui/priority_words.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const TermLane = preload("res://src/ui/term_lane.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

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
	if _main._state == null:
		_fail("main scene did not build a GameState")
	else:
		_check_the_lane()
		_check_the_start_label()
		_check_the_strip()
	_finish()
	return false


## [name, terms, start, now, kind, done, wrong, the words in order]
func _check_the_states() -> void:
	var K := ProgrammeDistance.Kind
	var cases := [
		["nothing moved", DOWN, 7.4, 7.4001, K.IDLE, 0.0, 0.0, ["0.00 of 0.40 done"]],
		["part done", DOWN, 7.4, 7.2, K.DONE, 0.2, 0.0, ["▼ 0.20 of 0.40 done"]],
		["part done upward", UP, 50.0, 51.0, K.DONE, 1.0, 0.0, ["▲ 1.00 of 3.00 done"]],
		["wrong way, the figure rose", DOWN, 7.4, 7.45, K.WRONG, 0.0, 0.05, ["0.00 of 0.40 done", "▲ 0.05 wrong way"]],
		["wrong way, the figure fell", UP, 50.0, 49.0, K.WRONG, 0.0, 1.0, ["0.00 of 3.00 done", "▼ 1.00 wrong way"]],
		["at the goal", DOWN, 7.4, 7.0, K.MET, 0.4, 0.0, ["0.40 of 0.40 done", "✓ at the goal"]],
		["past the goal", DOWN, 7.4, 6.9, K.PAST, 0.4, 0.0, ["0.40 of 0.40 done", "▼ 0.10 past the goal"]],
		["past the goal upward", UP, 50.0, 54.0, K.PAST, 3.0, 0.0, ["3.00 of 3.00 done", "▲ 1.00 past the goal"]],
		["no start kept", DOWN, NAN, 7.45, K.NONE, 0.0, 0.0, ["now 7.45 · goal 7.00"]],
		["met at the start", DOWN, 6.8, 6.9, K.NONE, 0.0, 0.0, ["now 6.90 · goal 7.00"]],
		["a surplus, no start", DEFICIT, NAN, -0.5, K.NONE, 0.0, 0.0, ["now surplus 0.50 · goal 3.00"]],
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
	if sentence != "now surplus 0.50 · goal 3.00":
		_fail("the distance sentence reads a surplus as '%s'" % sentence)


## Two places printed a surplus as a negative deficit: the briefing's budget line and the strip's issue line.
func _check_the_surplus_words() -> void:
	var state := {"history": [{"deficit_pct_gdp": -1.2}]}
	var ns := Node.new()
	var holder := _Holder.new()
	holder.history = state["history"]
	holder.ns = ns
	var standing := PriorityWords.title({"kind": "budget", "subject": "balance", "standing": true}, holder, null)
	if standing != "Surplus: 1.2% of GDP":
		_fail("the briefing's standing line reads a surplus as '%s'" % standing)
	var shrinking := PriorityWords.title({"kind": "budget", "subject": "deficit", "standing": false}, holder, null)
	if shrinking != "The surplus is shrinking":
		_fail("a shrinking surplus reads '%s'" % shrinking)
	holder.history = [{"deficit_pct_gdp": 2.5}]
	standing = PriorityWords.title({"kind": "budget", "subject": "balance", "standing": true}, holder, null)
	if standing != "Deficit: 2.5% of GDP":
		_fail("the briefing's standing line reads a deficit as '%s'" % standing)
	shrinking = PriorityWords.title({"kind": "budget", "subject": "deficit", "standing": false}, holder, null)
	if shrinking != "The deficit is widening":
		_fail("a widening deficit reads '%s'" % shrinking)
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
	for want in ["start %.2f" % (goal + 0.4), "goal %.2f" % goal, "0.00 of 0.40 done", "▲ 0.05 wrong way"]:
		if not said.contains(want):
			_fail("the lane does not say '%s': %s" % [want, said])
	if _live(box, ProgrammeRuler).size() != 1:
		_fail("a running goal with a start draws %d rulers, expected 1" % _live(box, ProgrammeRuler).size())
	for bar in box.find_children("*", "ProgressBar", true, false):
		if not bar.is_queued_for_deletion():
			_fail("the lane still draws a progress bar")
	_no_percent(box.get_child(0).get_parent(), "the lane", jobs)
	var lane: Dictionary = TermReads.goal_lanes(_main._state, _main._loader)[0]
	if String(lane.get("start_text", "")) != "start %.2f" % (goal + 0.4) or String(lane.get("goal_text", "")) != "goal %.2f" % goal:
		_fail("the chart's labels read '%s' and '%s'" % [lane.get("start_text"), lane.get("goal_text")])

	# Two running goals stack one lane each.
	var growth := _entry("growth_annual_pct")
	ns.programme = [_row(jobs, goal + 0.4), _row(growth, ns.growth_annual_pct)]
	_draw_page()
	if _live(box, ProgrammeRuler).size() != 2:
		_fail("two running goals draw %d rulers" % _live(box, ProgrammeRuler).size())

	# No start kept: the sentence, no ruler, no start label.
	ns.programme = [_row(jobs)]
	_draw_page()
	said = _text(box)
	if _live(box, ProgrammeRuler).size() != 0:
		_fail("a goal with no start figure draws a ruler")
	if not said.contains("now %.2f · goal %.2f" % [goal + 0.45, goal]):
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


## The start's words stand clear of the past line and of the due words.
func _check_the_start_label() -> void:
	var lane := TermLane.new()
	root.add_child(lane)
	var year := PackedFloat64Array()
	for i in 12:
		year.append(7.2 + 0.03 * i)
	var data := {"values": year, "goal": 7.0, "start": 7.4, "chosen": 8, "due": 12}
	lane.setup(TermLane.Kind.GOAL, 12, 12, data)
	lane.size = Vector2(900.0, 84.0)
	var line_y: float = lane._y(7.4, 19.0, lane.size.y - 19.0)
	var at: Vector2 = lane.start_label_at(60.0, 11, 850.0)
	if not is_equal_approx(at.x, lane.seam_x() + 6.0) or at.y >= line_y:
		_fail("with the past line left of the start the words stand at %s (seam %s, line %s)" % [at, lane.seam_x(), line_y])
	at = lane.start_label_at(60.0, 11, lane.seam_x() + 20.0)
	if at.y <= line_y:
		_fail("with the due words in the way the start's words stay above their line: %s" % at)
	data["goal"] = 8.0
	lane.setup(TermLane.Kind.GOAL, 12, 12, data)
	line_y = lane._y(7.4, 19.0, lane.size.y - 19.0)
	at = lane.start_label_at(60.0, 11, 850.0)
	if at.y <= line_y:
		_fail("a rising goal's start words stand between the start and the goal: %s" % at)
	# A short history: nothing runs left of the start, so the words stand there (the picture).
	data = {"values": PackedFloat64Array([7.4, 7.42, 7.45]), "goal": 7.0, "start": 7.4, "chosen": -1, "due": 12}
	lane.setup(TermLane.Kind.GOAL, 3, 12, data)
	at = lane.start_label_at(60.0, 11, 850.0)
	if not is_equal_approx(at.x, lane.past_x(9) - 66.0):
		_fail("with nothing left of the start the words stand at x %.1f, not %.1f" % [at.x, lane.past_x(9) - 66.0])
	lane.queue_free()


## No progress percentage: nothing in the programme rows ends a figure with "%".
func _no_percent(box: Node, where: String, terms: Dictionary) -> void:
	for ruler in _live(box, ProgrammeRuler):
		var gutter: String = _text(ruler.get_parent())
		if gutter.contains("%"):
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
	if String(reading["text"]) != "▲ 0.05 wrong way":
		_fail("the strip's programme reads '%s'" % reading["text"])
	_main._update_top_bar()
	var bar = _main._top_bar
	var box: Control = bar.figure_box("programme")
	var change: Label = bar._changes["programme"]
	if change.text != "▲ 0.05 wrong way" or change.theme_type_variation != UiTheme.BAD_TEXT:
		_fail("the strip's cell says '%s' in %s" % [change.text, change.theme_type_variation])
	if _live(box, ProgrammeRuler).size() != 1:
		_fail("the strip's cell draws %d rulers" % _live(box, ProgrammeRuler).size())
	if bar._figure_values["programme"].text.contains("%"):
		_fail("the strip's cell still prints '%s'" % bar._figure_values["programme"].text)
	# Folded behind "+N" the figure has no picture: its words go with it.
	var folded: String = bar.fold_line("programme")
	if not folded.ends_with(" ▲ 0.05 wrong way"):
		_fail("folded, the programme reads '%s'" % folded)

	ns.programme = [_row(jobs)]
	_main._update_top_bar()
	if _live(box, ProgrammeRuler).size() != 0 or change.text != "now %.2f · goal %.2f" % [goal + 0.45, goal]:
		_fail("with no start the cell says '%s' with %d rulers" % [change.text, _live(box, ProgrammeRuler).size()])

	# Approval is the poll at both ends, never the truth.
	var polled := {}
	for e in _main._loader.programme:
		if String(e["current_value"]) == TermReads.APPROVAL_FIELD and String(e["progressbar"]) == "up":
			polled = e
			break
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
	ns.programme = kept
	ns.unemployment_pct = truth
	ns.overall_approval_pct = approval_truth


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
