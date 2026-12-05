extends SceneTree

## Headless test: godot --headless --script res://tests/test_approval_card.gd
## Non-zero exit on any failure.
##
## Approval causes, option A: the card pinned to the approval figure by the portrait. The pure
## reading (what pulls approval, the fold, the doors, the headline), the lane's neutral band
## (R2), and the card in the running shell: it opens from the figure and from its key, closes
## on x, Escape, the figure and a scene, and gives the keyboard back.

const ApprovalCard = preload("res://src/ui/approval_card.gd")
## Every source the sim may book a bloc offset under, pinned there against src/.
const Offsets = preload("res://tests/test_offsets_by_source.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")
const ApprovalReading = preload("res://src/ui/approval_reading.gd")
const ApprovalDraw = preload("res://src/ui/approval_draw.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const RingScroll = preload("res://src/ui/ring_scroll.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const Trends = preload("res://src/ui/trends.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const DateText = preload("res://src/ui/date_text.gd")
const OverviewTerm = preload("res://src/ui/overview_term.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

var _main
var _frame := 0
var _paused_before := false
var _resizes := 0
var _resizes_midway := 0
var _failures: Array[String] = []


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	if _frame == 3:
		_check_the_lane_is_neutral_inside_two_margins()
		_check_the_quiet_chart_colour_holds_three_to_one()
		_check_the_track_holds_its_marks()
		_check_the_points_and_the_headline()
		_check_no_comparison_before_the_first_causes()
		_check_the_marker_and_the_door_at_any_size()
		_stage_causes()
		_check_the_drivers_the_fold_and_the_pull()
		_check_the_names_and_the_doors()
		_check_a_month_without_causes_is_no_trace()
		_check_the_card_with_no_comparison()
		_stage_causes()
		_check_the_card_from_the_figure()
		_check_escape_and_a_scene()
		_check_the_key_and_the_focus()
		_check_a_door()
		_stage_causes()
		_check_the_hovers()
		_stage_a_long_fold()
		return false
	# The scrolled fold, a resize and a refresh each take a layout pass or two.
	if _frame == 10:
		_check_a_long_fold_stays_on_screen()
		root.size = Vector2i(1920, 1400)
	if _frame == 16:
		_check_the_fold_follows_a_taller_window()
		root.size = Vector2i(1920, 1080)
	if _frame == 22:
		_check_a_long_fold_stays_on_screen()
		_scroll_and_refresh()
	if _frame == 28:
		_check_the_scroll_survives()
		_stage_causes()
		# A new game holds the clock for the programme; this is about the key.
		_main._holds._reasons.erase("programme")
	# A real click, then real keys, frames apart as a hand's are.
	if _frame == 32:
		_click(_main._hud.portrait_card.approval_button)
	if _frame == 36:
		if not _card().visible:
			_fail("a mouse click on the figure did not open the card")
		_tap(KEY_ESCAPE)
	if _frame == 40:
		if _card().visible:
			_fail("Escape left a clicked-open card open")
		_paused_before = _main._clock.paused
		_tap(KEY_SPACE)
	if _frame < 44:
		return false
	if _frame == 44:
		if _card().visible:
			_fail("Space after Escape reopened the card: the figure kept the keyboard")
		if _main._clock.paused == _paused_before:
			_fail("Space after Escape did not toggle the clock")
		_check_this_month_on_the_real_machine()
		_open_the_nine_causes_in_pseudo()
	if _frame == 48:
		_unfold_and_count_the_resizes()
	if _frame == 52:
		_resizes_midway = _resizes
	if _frame == 56:
		_check_the_unfold_settled()
		_card().close()
		_unfold_a_size_that_never_settles()
	if _frame == 64:
		_check_a_size_that_never_settles_is_survived()
		_card().close()
		_stage_causes()
		_card().show_card()
		_card().fold_button.pressed.emit()
	if _frame < 68:
		return false
	_check_the_list_holds_its_bar_width()
	_finish()
	return false


# -- Pure ---------------------------------------------------------------------

func _check_the_lane_is_neutral_inside_two_margins() -> void:
	var edge: float = 2.0 * PollNoise.NOISE_MAX_PCT
	for change in [0.0, 3.4, -3.4, edge - 0.1, -(edge - 0.1), edge, -edge, NAN]:
		if OverviewTerm.lane_tone(change) != PanelKit.Tone.DIM:
			_fail("a change of %s is inside two polls' margins and takes a tone" % change)
	if OverviewTerm.lane_tone(edge + 0.1) != PanelKit.Tone.GOOD:
		_fail("a rise past two margins is not good news")
	if OverviewTerm.lane_tone(-(edge + 0.1)) != PanelKit.Tone.BAD:
		_fail("a fall past two margins is not bad news")
	var tip: String = OverviewTerm.lane_tip(-3.4)
	if not (tip.contains("3.4") and tip.contains("6")):
		_fail("the neutral figure does not say why: '%s'" % tip)
	if not OverviewTerm.lane_tip(-6.1).is_empty() or not OverviewTerm.lane_tip(NAN).is_empty():
		_fail("a toned or missing figure carries the neutral tip")


func _check_the_quiet_chart_colour_holds_three_to_one() -> void:
	for ground in [UiTheme.SHEET, UiTheme.TILE, UiTheme.POPOVER]:
		var ratio := _contrast(UiTheme.CHART_QUIET, ground)
		if ratio < 3.0:
			_fail("CHART_QUIET is %.2f:1 on %s, under 3:1" % [ratio, ground.to_html(false)])


func _check_the_track_holds_its_marks() -> void:
	for case in [[48.0, 52.6], [48.0, NAN], [12.0, 71.0], [97.0, 96.0], [1.0, 0.0], [48.0, 99.0]]:
		var domain: Vector2 = ApprovalDraw.Track.domain_for(case[0], case[1], PollNoise.NOISE_MAX_PCT)
		var marks := [maxf(case[0] - PollNoise.NOISE_MAX_PCT, 0.0), minf(case[0] + PollNoise.NOISE_MAX_PCT, 100.0)]
		if not is_nan(case[1]):
			marks.append(case[1])
		for v in marks:
			if v < domain.x or v > domain.y:
				_fail("track %s for %s leaves %.1f outside" % [domain, case, v])
		if domain.y - domain.x < 20.0 or fmod(domain.x, 10.0) != 0.0 or domain.x < 0.0 or domain.y > 100.0:
			_fail("track %s is not 20 or more wide from a ten" % domain)
	if ApprovalDraw.Track.domain_for(48.0, 52.6, 3.0) != Vector2(40.0, 60.0):
		_fail("the pictured month's track is not 40 to 60")


func _check_the_points_and_the_headline() -> void:
	for case in [[2.44, "+2.4"], [-0.46, "−0.5"], [0.04, "0.0"], [-0.04, "0.0"], [0.0, "0.0"]]:
		if ApprovalReading.points_text(case[0]) != case[1]:
			_fail("%s points read '%s', not '%s'" % [case[0], ApprovalReading.points_text(case[0]), case[1]])
	var up: String = ApprovalReading.headline(48.0, 53.0)
	var down: String = ApprovalReading.headline(48.0, 41.0)
	if not (up.contains("higher") and up.contains("53")):
		_fail("a higher target reads '%s'" % up)
	if not (down.contains("lower") and down.contains("41")):
		_fail("a lower target reads '%s'" % down)
	for target in [48.0, 48.5, 47.5]:
		if not ApprovalReading.headline(48.0, target).contains("close"):
			_fail("a target half a point away or less (%.1f) does not read as holding" % target)
	if ApprovalReading.headline(48.0, 48.6).contains("close"):
		_fail("a target 0.6 away reads as holding")


func _check_no_comparison_before_the_first_causes() -> void:
	var state = _main._state
	state.history.clear()
	var read: Dictionary = ApprovalReading.read(state)
	if read["compared"] or not (read["top"] as Array).is_empty() or not (read["rest"] as Array).is_empty():
		_fail("month 0 compares: %s" % read)
	if not is_nan(float(read["target"])) or not String(read["headline"]).is_empty():
		_fail("month 0 has a pull or a headline: %s" % read)
	state.history.assign([{"year": state.year, "month": state.month, "overall_approval_pct": 48.0}])  # a save from before the split
	if ApprovalReading.read(state)["compared"]:
		_fail("an entry with no split compares")


## Three months of causes, the newest last; the first of them lacks the street.
func _stage_causes() -> void:
	var state = _main._state
	var base := {"neutral": 50.0, "time_in_office": 2.44, "issue:growth": 0.84, "direct:events": -0.52,
		"issue:health": -0.34, "competence": 0.26, "direct:laws": -0.14, "unrest": -0.07, "programme": 0.03, "clamp": 0.0}
	var history: Array = []
	for i in 3:
		var rows: Dictionary = base.duplicate()
		if i == 0:
			rows.erase("unrest")
		rows["time_in_office"] = 3.44 - 0.5 * i
		var total := 0.0
		for key in rows:
			total += float(rows[key])
		history.append({"year": 2027, "month": 4 + i, "overall_approval_pct": 48.0,
			"approval_causes": {"rows": rows, "target": total, "approval": 48.0, "lag": 48.0 - total}})
	state.history.assign(history)
	state.year = 2027
	state.month = 6


func _check_the_drivers_the_fold_and_the_pull() -> void:
	var read: Dictionary = ApprovalReading.read(_main._state)
	if not read["compared"]:
		_fail("three months of causes do not compare")
		return
	var top: Array = read["top"]
	var rest: Array = read["rest"]
	var names := top.map(func(r: Dictionary) -> String: return r["key"])
	if names != ["time_in_office", "issue:growth", "direct:events"]:
		_fail("the three largest are %s" % [names])
	# health, competence, laws, unrest: programme (0.03) and clamp (0) are under 0.05.
	if rest.size() != 4:
		_fail("the fold holds %d rows, not 4: %s" % [rest.size(), rest.map(func(r: Dictionary) -> String: return r["key"])])
	var rows: Dictionary = _main._state.history[-1]["approval_causes"]["rows"]
	var pull := float(read["target"]) - float(rows["neutral"])
	var shown := snappedf(float(read["fold"]), 0.1)
	for row in top:
		shown += snappedf(float(row["value"]), 0.1)
	if not is_equal_approx(shown, snappedf(pull, 0.1)):
		_fail("the three and the fold show %.2f, the pull is %.2f" % [shown, pull])
	var first: Dictionary = top[0]
	if (first["trace"] as PackedFloat64Array).size() != 3 or (read["months"] as Array).size() != 3:
		_fail("three months give a trace of %d over %d months" % [(first["trace"] as PackedFloat64Array).size(), (read["months"] as Array).size()])
	elif not is_equal_approx((first["trace"] as PackedFloat64Array)[0], 3.44):
		_fail("the trace does not start at the oldest month: %s" % first["trace"])
	for row in rest:
		if row["key"] == "unrest" and not is_equal_approx((row["trace"] as PackedFloat64Array)[0], 0.0):
			_fail("a row absent in a month is not 0 there: %s" % row["trace"])
	# Three drivers or fewer: no fold at all.
	_main._state.history.assign([{"year": 2027, "month": 6, "overall_approval_pct": 48.0, "approval_causes":
		{"rows": {"neutral": 50.0, "competence": 1.0, "unrest": -0.5}, "target": 50.5, "approval": 48.0, "lag": -2.5}}])
	var small: Dictionary = ApprovalReading.read(_main._state)
	if (small["top"] as Array).size() != 2 or not (small["rest"] as Array).is_empty():
		_fail("two drivers give %d shown and %d folded" % [(small["top"] as Array).size(), (small["rest"] as Array).size()])
	_stage_causes()


func _check_the_names_and_the_doors() -> void:
	var names := {"time_in_office": "New mandate", "competence": "Your record", "programme": "Programme results",
		"unrest": "The street", "clamp": "Swing limit", "direct:start": "Where you started", "direct:acts": "Others' actions",
		"direct:addresses": "Your addresses", "direct:laws": "Laws passed", "direct:events": "Events",
		"direct:earlier": "Before records began", "direct:bound": "Limit on decisions", "direct:programme": "Programme choices",
		"direct:units": "New services", "direct:diplomacy": "Diplomacy", "direct:campaign": "Campaign actions",
		"direct:firms": "Companies", "direct:energy": "Energy", "direct:investment": "Investment", "direct:pledges": "Pledges",
		"direct:projects": "Public works", "direct:referendum": "Referendum", "direct:region_funds": "Regional funds",
		"direct:government": "Your government", "direct:unknown": "Other causes", "direct:never_heard_of": "Other causes",
		"issue:growth": "The economy", "issue:jobs": "Unemployment", "issue:tax_vat": "VAT"}
	for key in names:
		if ApprovalReading.row_name(key, 1.0) != names[key]:
			_fail("'%s' is named '%s', not '%s'" % [key, ApprovalReading.row_name(key, 1.0), names[key]])
	if ApprovalReading.row_name("time_in_office", -0.2) != "Wear of office":
		_fail("time in office against you is '%s'" % ApprovalReading.row_name("time_in_office", -0.2))
	var doors := {"issue:growth": "economy", "issue:jobs": "economy", "issue:inflation": "economy",
		"issue:health": "finances", "issue:tax_vat": "finances", "unrest": "street", "direct:laws": "legislature",
		"time_in_office": "", "direct:events": "", "direct:acts": "", "competence": "",
		"programme": "overview", "direct:programme": "overview", "direct:campaign": "campaign", "direct:pledges": "campaign",
		"direct:diplomacy": "diplomacy", "direct:energy": "energy", "direct:firms": "companies", "direct:projects": "projects",
		"direct:region_funds": "region"}
	for key in doors:
		var way: Dictionary = ApprovalReading.way(key, 1.0)
		if String(way["door"]) != doors[key]:
			_fail("'%s' leads to '%s', not '%s'" % [key, way["door"], doors[key]])
		if not String(way["door"]).is_empty() and (String(way["text"]).is_empty() or String(way["tip"]).is_empty()):
			_fail("the door of '%s' says nothing" % key)
		if not String(way["door"]) in ["", "street"] and _main._windows.content(way["door"]) == null:  # the street is a place on Society
			_fail("the door of '%s' names no window: %s" % [key, way["door"]])
	var notes := {["time_in_office", 1.0]: "passes by itself", ["time_in_office", -1.0]: "comes with time",
		["direct:events", -1.0]: "already happened", ["direct:acts", 1.0]: "already happened",
		["direct:addresses", 1.0]: "already happened", ["direct:government", -1.0]: "already happened",
		["direct:referendum", 1.0]: "already happened", ["direct:units", 1.0]: "already happened",
		["direct:investment", 1.0]: "already happened", ["direct:earlier", 1.0]: "already happened",
		["direct:never_heard_of", 1.0]: "already happened", ["direct", 1.0]: "already happened",
		["direct:start", 1.0]: "came with the office", ["competence", 1.0]: "since you took office",
		["clamp", -1.0]: "fixed rule", ["direct:bound", -1.0]: "fixed rule"}
	for case in notes:
		if String(ApprovalReading.way(case[0], case[1])["text"]) != notes[case]:
			_fail("%s says '%s', not '%s'" % [case, ApprovalReading.way(case[0], case[1])["text"], notes[case]])
	# No cause shows a blank end: every row the sim emits has a door or a note.
	var emitted: Array = ["time_in_office", "competence", "programme", "unrest", "clamp", "direct:earlier"]
	emitted.append_array(Offsets.SOURCES.map(func(source: String) -> String: return "direct:" + source))
	emitted.append_array(OpinionK.ISSUE_KEYS.map(func(issue: String) -> String: return "issue:" + issue))
	for key in emitted:
		for value in [1.0, -1.0]:
			if String(ApprovalReading.way(key, value)["text"]).is_empty():
				_fail("'%s' has neither a door nor a note" % key)


func _check_a_month_without_causes_is_no_trace() -> void:
	_main._state.history.push_front({"year": 2027, "month": 3, "overall_approval_pct": 48.0})
	var read: Dictionary = ApprovalReading.read(_main._state)
	if (read["months"] as Array).size() != 3 or ((read["top"] as Array)[0]["trace"] as PackedFloat64Array).size() != 3:
		_fail("a month saved before the split is drawn as a month of zeros: %d months" % (read["months"] as Array).size())
	_stage_causes()


## "This month": in the game's own month the figure is the newest entry's poll, so the move is the one the
## other surfaces print (Trends.approval_delta over a month), never the gap to the newest entry, which is 0.
func _check_this_month_on_the_real_machine() -> void:
	var state = _main._state
	state.history.clear()
	for i in 3:
		state.month += 1
		if state.month > 12:
			state.month = 1
			state.year += 1
		WorldMonth.tick_month(state, _main._loader)
	var read: Dictionary = ApprovalReading.read(state)
	var newest: float = TermReads.approval([state.history[-1]])[0]
	if not is_equal_approx(float(read["poll"]), newest):
		_fail("premise: after a month the figure %.3f is not the newest entry's poll %.3f" % [read["poll"], newest])
	var want: float = Trends.approval_delta(state, 1)
	if is_nan(want) or absf(want) < 0.001 or not is_equal_approx(float(read["change"]), want):
		_fail("a real month's move reads %s, the polls moved %s" % [read["change"], want])


## The marker's tip covers the marker as drawn at the largest text, and a door's hover ground stays
## inside the list's scroll area.
func _check_the_marker_and_the_door_at_any_size() -> void:
	UiTheme.set_text_scale(1.5)
	var track := ApprovalDraw.Track.new()
	root.add_child(track)
	track.setup(48.0, 56.0, PollNoise.NOISE_MAX_PCT)
	track.size = Vector2(630.0, ApprovalDraw.Track.HEIGHT * 1.5)
	if not is_equal_approx(track.x_of(track.domain.x), ApprovalDraw.Track.INSET * 1.5):
		_fail("the axis ignores the text size: it starts at %.1f" % track.x_of(track.domain.x))
	for side in [-1.0, 1.0]:
		var corner := Vector2(track.x_of(56.0) + side * (ApprovalDraw.Track.MARK_HALF * 1.5 - 0.5),
			ApprovalDraw.Track.MARK_TOP * 1.5 + 0.5)
		if not String(track._get_tooltip(corner)).contains("causes pull"):
			_fail("at 150 %% the marker's corner %s says '%s'" % [corner, track._get_tooltip(corner)])
	track.queue_free()
	UiTheme.set_text_scale(1.0)
	var ground := UiTheme.build().get_stylebox("hover", ControlStyle.DOOR) as StyleBoxFlat
	if ground.expand_margin_right > RingScroll.ROOM:
		_fail("a door's hover ground reaches %.0f px right, the scroll clips past %d" % [ground.expand_margin_right, RingScroll.ROOM])


# -- The card in the shell ----------------------------------------------------

func _check_the_card_with_no_comparison() -> void:
	_main._state.history.clear()
	var card = _card()
	card.show_card()
	if card.find_children("*", "Control", true, false).any(func(c: Control) -> bool: return c is ApprovalDraw.Trace):
		_fail("the card with no comparison draws a trace")
	if card.fold_button != null or card.all_button != null or not card.doors.is_empty():
		_fail("the card with no comparison has a fold or a door")
	var words := _words(card)
	if not words.contains("No comparison yet") or words.contains("The poll moved"):
		_fail("the card with no comparison reads: %s" % words)
	if card.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c is ApprovalDraw.Track).size() != 1:
		_fail("the card with no comparison has no poll track")
	card.close()


func _check_the_card_from_the_figure() -> void:
	var figure: Button = _main._hud.portrait_card.approval_button
	var card = _card()
	if card.visible:
		_fail("the card is open before anyone asked")
	figure.mouse_entered.emit()
	if not figure.tooltip_text.contains("Click"):
		_fail("the figure does not say it opens the card: '%s'" % figure.tooltip_text)
	figure.pressed.emit()
	if not card.visible or _main._stack.top() != ScreenStack.INBOX:
		_fail("the figure did not open the card on the inbox's rank (top %d)" % _main._stack.top())
	if card.get_parent() != _main._stack or card.get_index() != 0:
		_fail("the card is not the stack's first child, under the scenes")
	var words := _words(card)
	for want in ["APPROVAL", "a poll, 3 points either way", "What pulls it now", "New mandate", "passes by itself",
			"The poll moved", "4 smaller"]:
		if not words.contains(want):
			_fail("the open card lacks '%s': %s" % [want, words])
	var folded := _traces(card)
	card.fold_button.pressed.emit()
	_check_the_doors_share_a_class(card)
	if folded != 3 or _traces(card) != 7 or not _words(card).contains("Your record"):
		_fail("the fold shows %d traces, then %d" % [folded, _traces(card)])
	card.fold_button.pressed.emit()
	if _traces(card) != 3:
		_fail("the fold does not close again")
	if not card.visible:
		_fail("unfolding closed the card")
	card.close_button.pressed.emit()
	if card.visible or _main._stack.top() >= ScreenStack.INBOX:
		_fail("x left the card open")
	figure.pressed.emit()
	figure.pressed.emit()
	if card.visible:
		_fail("the figure does not close what it opened")
	# Every target is 24 px or more on each side.
	figure.pressed.emit()
	for b in card.find_children("*", "Button", true, false):
		var size: Vector2 = (b as Button).get_combined_minimum_size()
		if size.x < 24.0 or size.y < 24.0:
			_fail("a target of the card is %s: '%s'" % [size, (b as Button).text])
	card.close()


## AGENTS.md: a button's width is one of the kit's classes, a group sharing the one its longest needs.
func _check_the_doors_share_a_class(card) -> void:
	var widths := {}
	for door in card.doors + [card.all_button]:
		widths[(door as Button).custom_minimum_size.x] = true
	var classes := PanelKit.BTN_W.values().map(func(w: int) -> float: return roundf(w * UiTheme.text_scale()))
	if card.doors.size() < 2 or widths.size() != 1 or not classes.has(widths.keys()[0]):
		_fail("the doors are %s wide; the kit's classes are %s" % [widths.keys(), classes])


func _check_escape_and_a_scene() -> void:
	var card = _card()
	_main._windows.open("finances")
	card.show_card()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_main._unhandled_input(escape)
	if card.visible:
		_fail("Escape left the card open over a tab")
	if not _main._windows.content("finances").is_visible_in_tree():
		_fail("Escape over the card closed the tab too")
	card.show_card()
	_main._stack.hold(ScreenStack.SCENE, Callable())
	if card.visible:
		_fail("a scene arrived and the card stayed")
	card.show_card()
	if card.visible:
		_fail("the card opened under a scene")
	_press(KEY_H)
	if card.visible:
		_fail("the key opened the card under a scene")
	_main._stack.release(ScreenStack.SCENE)
	_main._windows.close_all()


func _check_the_key_and_the_focus() -> void:
	var card = _card()
	var figure: Button = _main._hud.portrait_card.approval_button
	var elsewhere: Control = _main._hud.find_children("*", "Button", true, false).filter(func(b: Control) -> bool:
		return b.focus_mode == Control.FOCUS_ALL and b.is_visible_in_tree() and b != figure)[0]
	elsewhere.grab_focus()
	if root.gui_get_focus_owner() != elsewhere:
		_fail("premise: the sidebar's button did not take the keyboard")
	_press(KEY_H)
	if not card.visible or root.gui_get_focus_owner() != card.close_button:
		_fail("the key did not open the card on its x (focus %s)" % root.gui_get_focus_owner())
	_press(KEY_H)
	if card.visible or root.gui_get_focus_owner() != elsewhere:
		_fail("closing by the key did not give the keyboard back (focus %s)" % root.gui_get_focus_owner())
	# Tab order: the figure, x, the doors from the top, the fold, All causes.
	figure.grab_focus()
	figure.pressed.emit()
	var chain: Array = [figure, card.close_button] + card.doors + [card.fold_button, card.all_button]
	for i in range(chain.size() - 1):
		var from: Control = chain[i]
		if from.get_node_or_null(from.focus_next) != chain[i + 1]:
			_fail("Tab from step %d does not reach step %d" % [i, i + 1])
	card.close_button.grab_focus()
	card.close_button.pressed.emit()
	if root.gui_get_focus_owner() != figure:
		_fail("a card opened from the focused figure did not give it the keyboard back (focus %s)" % root.gui_get_focus_owner())
	# A mouse close leaves nothing holding the keyboard: Space stays the clock's.
	figure.release_focus()
	card.show_card()
	card.close_button.grab_focus()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	card._input(click)
	card.close_button.pressed.emit()
	if root.gui_get_focus_owner() != null:
		_fail("a mouse close left the keyboard on %s" % root.gui_get_focus_owner())


func _check_a_door() -> void:
	var card = _card()
	card.show_card()
	if card.doors.size() != 1:
		_fail("premise: the staged month should show one door above the fold, not %d" % card.doors.size())
		return
	if not card.doors[0].tooltip_text.contains("Economy"):
		_fail("the Economy door's tip is '%s'" % card.doors[0].tooltip_text)
	card.doors[0].pressed.emit()
	if card.visible or not _main._windows.content("economy").is_visible_in_tree():
		_fail("the Economy door did not close the card and open Economy")
	card.show_card()
	if card.all_button.tooltip_text != "Opens Opinion › Society: every cause, month by month":
		_fail("the All causes door does not say what Society shows: '%s'" % card.all_button.tooltip_text)
	card.all_button.pressed.emit()
	if card.visible or not _main._windows.content("society").is_visible_in_tree():
		_fail("All causes did not open Opinion's Society page")
	card.show_card()
	card._go("street")  # the unrest row's door
	if card.visible or not _main._windows.content("society").is_visible_in_tree() or not _main._polling_panel._to_street:
		_fail("the Street door did not open Society on what calms the street")
	_main._windows.close_all()


## Every value is under the pointer: a month a slice on a trace, the band and the marker on the track.
func _check_the_hovers() -> void:
	var card = _card()
	card.show_card()
	var trace = card.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c is ApprovalDraw.Trace)[0]
	trace.size = ApprovalDraw.Trace.SIZE
	for case in [[1.0, 4, "+3.4"], [48.0, 5, "+2.9"], [95.0, 6, "+2.4"]]:
		var tip: String = trace._get_tooltip(Vector2(case[0], 10.0))
		if not (tip.contains(DateText.mon_year(case[1], 2027)) and tip.contains(case[2])):
			_fail("the trace at x %.0f says '%s', not month %d and %s" % [case[0], tip, case[1], case[2]])
	var track = card.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c is ApprovalDraw.Track)[0]
	track.size = Vector2(420.0, ApprovalDraw.Track.HEIGHT)
	var band: String = track._get_tooltip(Vector2(track.x_of(track.poll), ApprovalDraw.Track.AXIS_Y))
	if not band.contains("The poll says"):
		_fail("the band says '%s'" % band)
	var marker: String = track._get_tooltip(Vector2(track.x_of(track.pull), ApprovalDraw.Track.MARK_TOP + 1.0))
	if not marker.contains("causes pull"):
		_fail("the marker says '%s'" % marker)
	if not String(track._get_tooltip(Vector2(1.0, ApprovalDraw.Track.AXIS_Y))).is_empty():
		_fail("the bare axis has a tip")
	card.close()


## A late game books many sources: thirty causes, unfolded, in the reference window.
func _stage_a_long_fold() -> void:
	root.size = Vector2i(1920, 1080)
	var rows := {"neutral": 50.0}
	for i in 30:
		rows["direct:source_%02d" % i] = 0.2 + i * 0.01
	_main._state.history.assign([{"year": 2027, "month": 6, "overall_approval_pct": 48.0,
		"approval_causes": {"rows": rows, "target": 60.0, "approval": 48.0, "lag": -12.0}}])
	var card = _card()
	card.show_card()
	card.fold_button.pressed.emit()


func _check_a_long_fold_stays_on_screen() -> void:
	var card = _card()
	var view: Rect2 = card.get_viewport_rect()
	var rect: Rect2 = card.get_global_rect()
	if rect.position.y < 0.0 or rect.end.y > view.end.y:
		_fail("thirty causes unfolded run off the screen: the card %s in %s" % [rect, view])
	if rect.end.y > _main._hud.sidebar.get_global_rect().end.y + 0.5:
		_fail("the long card covers the time bar under the sidebar: %s" % rect)
	if rect.position.y < _main._hud.portrait_card.get_global_rect().end.y:
		_fail("the long card slid up over the figure: %s" % rect)
	if _traces(card) != 30:
		_fail("premise: the long fold lists %d rows, not 30" % _traces(card))
	var scroll := _scroll(card)
	if scroll == null or scroll.get_v_scroll_bar().max_value <= scroll.size.y or scroll.size.y < 100.0:
		_fail("the long fold cannot be scrolled")
	elif scroll.get_v_scroll_bar().get_global_rect().end.x > rect.end.x:
		_fail("the list's bar is drawn past the card: %s in %s" % [scroll.get_v_scroll_bar().get_global_rect(), rect])


func _check_the_fold_follows_a_taller_window() -> void:
	var card = _card()
	var foot: float = _main._hud.sidebar.get_global_rect().end.y
	if foot < 1200.0:
		_fail("premise: the taller window did not lengthen the sidebar (%.0f)" % foot)
	var end: float = card.get_global_rect().end.y
	if end < foot - 60.0:
		_fail("the open list did not grow into a taller window: card ends %.0f, pane %.0f" % [end, foot])


## The month turns while the player reads down the list.
func _scroll_and_refresh() -> void:
	var card = _card()
	_scroll(card).scroll_vertical = 200
	_main._state.history[-1]["approval_causes"]["rows"]["direct:source_00"] = 0.9
	card.refresh()


func _check_the_scroll_survives() -> void:
	var card = _card()
	var scroll := _scroll(card)
	if scroll == null or scroll.scroll_vertical != 200:
		_fail("a refresh threw the list back to %d" % (-1 if scroll == null else scroll.scroll_vertical))
	card.close()


func _scroll(card) -> ScrollContainer:
	for found in card.find_children("*", "ScrollContainer", true, false):
		if not found.is_queued_for_deletion():
			return found
	return null


## +35 % pseudolocalisation, a month whose list is about as tall as the room under the pin: when the list's
## bar widened the card, the text above re-wrapped, the room moved, the bar went again, until a crash.
func _open_the_nine_causes_in_pseudo() -> void:
	ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", 0.35)
	TranslationServer.pseudolocalization_enabled = true
	TranslationServer.reload_pseudolocalization()
	var history: Array = []
	for i in 12:
		var rows := {"neutral": 50.0, "time_in_office": 3.44 - 0.1 * i, "issue:growth": 0.84, "direct:events": -0.52,
			"issue:health": -0.34, "competence": 0.26, "direct:laws": -0.14, "unrest": -0.07, "programme": 0.03,
			"clamp": 0.0, "issue:inflation": -0.21, "direct:pledges": 0.12}
		var total := 0.0
		for key in rows:
			total += float(rows[key])
		history.append({"year": 2027, "month": 1 + i, "overall_approval_pct": 48.0 + 0.2 * i,
			"approval_causes": {"rows": rows, "target": total, "approval": 48.0, "lag": 48.0 - total}})
	_main._state.history.assign(history)
	_main._state.year = 2027
	_main._state.month = 12
	_card().show_card()


func _unfold_and_count_the_resizes() -> void:
	var card = _card()
	if card.fold_button == null:
		_fail("premise: the nine-cause month has no fold")
		return
	_resizes = 0
	if not card.minimum_size_changed.is_connected(_count_a_resize):
		card.minimum_size_changed.connect(_count_a_resize)
	card.fold_button.pressed.emit()


## A loop inside one frame never comes back to this test: shutting the card breaks it, so it fails
## here and not in a crash.
func _count_a_resize() -> void:
	_resizes += 1
	if _resizes == 150:
		_card().close()


## Settled is a count that stopped: the per-frame bound alone would keep a card flipping under 150.
func _check_the_unfold_settled() -> void:
	if _resizes >= 150 or _resizes != _resizes_midway:
		_fail("unfolding under pseudolocalisation never settled: %d size changes, %d four frames ago" % [_resizes, _resizes_midway])
	elif _traces(_card()) != 9:
		_fail("premise: the nine-cause month unfolds %d rows" % _traces(_card()))


## A long list, and a card where every height _place gives it moves the room that height came from.
func _unfold_a_size_that_never_settles() -> void:
	_stage_a_long_fold()
	var card = _card()
	var spacer := Control.new()
	card._body.add_child(spacer)
	card._rest.minimum_size_changed.connect(func() -> void:
		spacer.custom_minimum_size.y = 40.0 - spacer.custom_minimum_size.y)
	_resizes = 0


func _check_a_size_that_never_settles_is_survived() -> void:
	if _resizes >= 150:
		_fail("a size that never settles ran inside one frame: %d size changes" % _resizes)
	elif _resizes < 8:
		_fail("premise: the unsettled card changed size only %d times" % _resizes)
	_card().minimum_size_changed.disconnect(_count_a_resize)
	TranslationServer.pseudolocalization_enabled = false
	TranslationServer.reload_pseudolocalization()


## A card width that follows the list's bar is what fed the loop: the bar's width is held while it is hidden.
func _check_the_list_holds_its_bar_width() -> void:
	var list: ScrollContainer = _card()._rest
	if list == null or list.get_v_scroll_bar().visible:
		_fail("premise: the short list should be open with its bar hidden")
		return
	var rows := (list.get_child(0) as Control).get_combined_minimum_size().x
	var bar := list.get_v_scroll_bar().get_combined_minimum_size().x
	if list.get_combined_minimum_size().x < rows + bar:
		_fail("the list is %.0f wide for rows of %.0f and a bar of %.0f" % [list.get_combined_minimum_size().x, rows, bar])
	# That held width sits in the card's right padding: unfolding moves nothing.
	var card = _card()
	if not is_equal_approx(card.size.x, ApprovalCard.WIDTH * UiTheme.text_scale()):
		_fail("unfolding widens the card to %.0f" % card.size.x)
	var rows_end := (list.get_child(0) as Control).get_global_rect().end.x
	var door_end: float = card.all_button.get_global_rect().end.x
	if absf(door_end - rows_end) > RingScroll.ROOM:
		_fail("the unfolded rows end at %.0f, the door above them at %.0f" % [rows_end, door_end])


# -- Helpers ------------------------------------------------------------------

func _card():
	return _main._hud.portrait_card.card


## A press and release where the control is, through the viewport: what a mouse does.
func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = at
		button.global_position = at
		button.pressed = down
		root.push_input(button, true)


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)  # the real route: the card's key handler before main's


func _traces(card) -> int:
	return card.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
		return c is ApprovalDraw.Trace and not c.is_queued_for_deletion()).size()


func _words(node: Node) -> String:
	if node.is_queued_for_deletion():
		return ""
	var out := ""
	if node is Label or node is Button:
		out += String(node.text) + "\n"
	for child in node.get_children():
		out += _words(child)
	return out


static func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _luminance(c: Color) -> float:
	var linear := c.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b


func _fail(message: String) -> void:
	if _failures.size() < 30:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_approval_card: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
