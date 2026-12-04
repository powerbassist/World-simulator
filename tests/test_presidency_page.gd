extends SceneTree

## Headless test: godot --headless --script res://tests/test_presidency_page.gd
## Non-zero exit on any failure.
##
## Rework 2, slice 1 (presidency-page-brief.md, direction A, the author's "A, le
## mandat"): ONE Presidency page replaces the Overview and the Outliner. What it pins,
## each of which fails silently on screen:
##
## 1. One ranking: the lead's rows are the month's STORED lines, the same ones the
##    chief's mark in the title bar names -- never a second ranking that can disagree.
## 2. Every lead row has its own Go, and a Go opens that line's target.
## 3. The middle (the author's C3): the vote first, then one row per programme entry with
##    its own date as a tag, beside the POLLED approval, all on one marked month axis.
## 4. The first bottom tile is the outliner's register (outliner_readings.gd) less the
##    programme pins the middle already draws: four rows, the worst first, each a door.
## 5. The files to answer are one tile of the lead; the requests are the title bar's mark.
## 6. The decisions tile shows the two latest and unfolds the rest on a click.
## 7. The Outliner retired: no "outliner" window, O opens the page (one key a window), the Presidency
##    domain holds the page and Dispatches.
##
## (3) below: a second window taking Q must be refused, and says so.
## expects-error: window 'probe' takes key Q, which 'overview' already has
##
## Driven a frame at a time via extends SceneTree (a Control outside the tree has
## not run _ready()).

const PollNoise = preload("res://src/ui/poll_noise.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")
const Trends = preload("res://src/ui/trends.gd")
const Campaign = preload("res://src/sim/campaign.gd")
const Programme = preload("res://src/sim/programme.gd")
const Audiences = preload("res://src/sim/audiences.gd")
const OutlinerReadings = preload("res://src/ui/outliner_readings.gd")
const BriefingDriver = preload("res://src/ui/briefing_driver.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const Domains = preload("res://src/ui/domains.gd")
const TermLane = preload("res://src/ui/term_lane.gd")
const OverviewTerm = preload("res://src/ui/overview_term.gd")
const Strings = preload("res://src/ui/strings.gd")
const Government = preload("res://src/sim/government.gd")
const Defence = preload("res://src/sim/defence.gd")
const Society = preload("res://src/sim/society.gd")
const SocietyK = preload("res://src/sim/society_constants.gd")
const Num = preload("res://src/ui/num.gd")
const PresidencyRows = preload("res://src/ui/presidency_rows.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const DateText = preload("res://src/ui/date_text.gd")
const SeatStrip = preload("res://src/ui/seat_strip.gd")
const ProgrammeK = preload("res://src/sim/programme_constants.gd")
const PriorityWords = preload("res://src/ui/priority_words.gd")
const ChiefMarkView = preload("res://src/ui/chief_mark_view.gd")
const SaveManager = preload("res://src/core/save_manager.gd")
const Companies = preload("res://src/sim/companies.gd")
const Priorities = preload("res://src/ui/priorities.gd")
const Staff = preload("res://src/sim/staff.gd")
const SLOT := "__test_presidency_page__"

const DAYS_PER_MONTH := 31
## The re-declared ceilings (card G; the parent accepted 170 / 60, 2026-11-16): the
## whole page and, inside it, the chief's read.
const PAGE_WORDS := 170
const LEAD_WORDS := 60

var _failures: Array[String] = []
var _main
var _page
var _frame := 0
var _orphans_before := -1


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false
	if _leak_frame > 0:
		# Two frames on: the rebuilt rows' queue_free has run; what is left orphaned leaked.
		if _orphans_before >= 0 and _frame >= _leak_frame + 2:
			if _wide_frame == 0:
				_check_no_leak()
				_stage_three_held_lines()
			elif _away_frame == 0 and _frame >= _wide_frame + 6:  # containers sort over a few frames
				_check_three_held_lines_fit()
				_put_the_inbox_away()
			elif _back_frame == 0 and _away_frame > 0 and _frame >= _away_frame + 6:
				_bring_the_inbox_back()
			elif _usual_frame == 0 and _back_frame > 0 and _frame >= _back_frame + 6:
				_check_the_lead_gave_the_width_back()
				_stage_a_usual_month()
			elif _usual_frame > 0 and _frame >= _usual_frame + 6:
				_check_the_feet_share_a_line()
				_finish()
		return false
	_page = _main._overview_panel
	if _page == null or String(_page.get_script().resource_path) != "res://src/ui/presidency_page.gd":
		_fail("main's overview window is not the Presidency page")
		_finish()
		return false

	_check_the_outliner_retired()
	_check_the_axis()
	_check_majority_tones()
	_check_nothing_moved_one_line()
	_draw()
	_check_the_fresh_term()
	_check_the_removed_labels()
	_check_the_vote_is_named()
	_check_the_programme_lanes()
	_check_the_middle_order()
	_check_concluded_goals()
	_check_approval_goal_is_polled()
	_advance_months(2)
	_check_one_ranking()
	_check_the_chiefs_line_is_the_spoken_one()
	_check_the_counts()
	_check_open_now()
	_check_the_people_tile()
	_check_the_fold()
	_check_approval_is_polled()
	_check_the_government_reads()
	_check_the_words()
	_check_go()
	_check_also_due_and_the_effects()
	_check_one_build_per_command()
	_check_the_fold_counts_what_it_holds()
	_check_one_files_count()
	# After the word ceilings: these run months on, past the state the ceilings are read at.
	_check_concluded_chosen_mark()
	_check_the_spoken_line_month()
	_check_a_clashing_key_is_refused()
	_check_open_now_clicks_and_redraws()
	_check_the_line_survives_a_load()
	_start_leak_check()
	return false


func _check_the_outliner_retired() -> void:
	if _main._windows.panel_ids().has("outliner"):
		_fail("an 'outliner' window is still registered")
	var src := FileAccess.get_file_as_string("res://src/ui/main.gd")
	if src.contains("_windows.register(\"outliner\""):
		_fail("main.gd still registers the outliner")
	if not src.contains("_windows.register(\"overview\", tr(\"Overview\"), _overview_panel, KEY_O"):
		_fail("O does not open the Presidency page")
	# T10 (#401 pass 2): Q, the Outliner's key, opens the page too (plan S1).
	if _main._windows.id_for_key(KEY_Q) != "overview":
		_fail("Q opens '%s', not the Presidency page" % _main._windows.id_for_key(KEY_Q))
	var tabs: Array = []
	for row in Domains.TABLE:
		if String(row["id"]) == "presidency":
			tabs = row["tabs"]
	if tabs != ["overview", "events"]:
		_fail("the Presidency domain holds %s, expected the page and Dispatches" % [tabs])


## Day 1: no history, no programme. The page says so and pads nothing.
func _check_the_fresh_term() -> void:
	var ns = _main._state.player()
	var past: Array = TermReads.past(_main._state)
	if past.size() > 1:
		_fail("a fresh game has %d months of history, so this check proves nothing" % past.size())
	if not _text(_page._approval_lane).contains(tr("Fills in as the months pass.")):
		_fail("the approval column on day 1 does not say it fills in: %s" % _text(_page._approval_lane))
	if not _text(_page._lead_box).contains(tr("The chief reports at the month's end.")):
		_fail("before the first month end the lead does not say when the chief reports: %s" % _text(_page._lead_box))
	if Programme.this_term(ns).is_empty() and not _text(_page._term_box).contains(tr("Programme to choose")):
		_fail("with no programme chosen the middle does not say one is to choose: %s" % _text(_page._term_box))


## G25, G47 and G48 (the author, 2026-11-29): the page names neither itself, its middle nor the past year.
func _check_the_removed_labels() -> void:
	for line in _text(_page).split("\n", false):
		for gone in ["OVERVIEW", "THE TERM", "Past year"]:
			if line.begins_with(gone):
				_fail("a removed label is back on the page: '%s'" % line)


## One lane per entry of this term's programme, naming it, with its own door; the
## past half reads the figure the entry is judged on, the future half its window.
func _check_the_programme_lanes() -> void:
	var state = _main._state
	var ns = state.player()
	var offer: Array = Programme.available(state, ns, _main._loader)
	if offer.is_empty():
		_fail("no programme entry is on offer at the start, so the lanes cannot be checked")
		return
	var entry_id := String(offer[0]["id"])
	var result: Dictionary = Programme.choose(state, ns, entry_id, _main._loader)
	if not bool(result.get("applied", false)):
		_fail("could not choose '%s': %s" % [entry_id, result])
		return
	_draw()
	var lanes: Array = TermReads.goal_lanes(state, _main._loader)
	if lanes.size() != Programme.this_term(ns).size():
		_fail("TermReads gives %d lanes for %d entries" % [lanes.size(), Programme.this_term(ns).size()])
	if _page._goal_doors.size() != lanes.size():
		_fail("the page draws %d programme lanes for %d entries" % [_page._goal_doors.size(), lanes.size()])
		return
	var terms: Dictionary = Programme.terms_of(_main._loader, entry_id)
	if not _text(_page._term_box).contains(Strings.row("programme", entry_id, "name", String(terms["name"]))):
		_fail("the programme lane does not name the entry: %s" % _text(_page._term_box))
	var lane: Dictionary = lanes[0]
	var timeout := int(terms.get("timeout_months", 0))
	var ahead: int = Trends.months_to_vote(state, ns)
	var due_expected := ahead if timeout <= 0 else mini(timeout, ahead)
	if int(lane["due"]) != due_expected:
		_fail("the lane's deadline is %d months ahead, expected %d (timeout %d)" % [lane["due"], due_expected, timeout])
	if timeout <= 0 and String(lane["due_text"]) != Strings.t("judged at the vote"):
		_fail("a goal without a clock says '%s' at its deadline, not 'judged at the vote'" % lane["due_text"])
	elif timeout > 0 and String(lane["due_text"]).is_empty():
		_fail("a goal with a clock names no deadline month")
	_check_the_goal_tip(lane)
	var asked: Array = []
	var cb := func(id: String) -> void: asked.append(id)
	_page.window_requested.connect(cb)
	(_page._goal_doors[0] as Button).pressed.emit()
	_page.window_requested.disconnect(cb)
	if asked.size() != 1 or String(asked[0]) == "":
		_fail("a programme lane's door asked for %s" % [asked])


## C3: the vote first, then one row per goal in the register's order. Each carries its date as a tag: a count
## for a goal on its own clock, "at the vote" for the rest, none once concluded.
func _check_the_middle_order() -> void:
	var state = _main._state
	var ns = state.player()
	var ahead: int = TermReads.ahead(state)
	var own := ""
	var clockless := ""
	for e in _main._loader.programme:
		var timeout := int(e.get("timeout_months", 0))
		if own == "" and timeout > 0 and timeout < ahead:
			own = String(e["id"])
		elif clockless == "" and timeout <= 0:
			clockless = String(e["id"])
	if own == "" or clockless == "":
		_fail("the programme content holds no goal with its own date and one without, so the tags cannot be checked")
		return
	var kept: Array = ns.programme.duplicate(true)
	ns.programme.clear()
	for id in [own, clockless]:
		ns.programme.append({"entry_id": id, "chosen_term": int(ns.terms_served), "months_live": 0,
			"status": ProgrammeK.STATUS_ACTIVE, "concluded_term": -1, "concluded_term_month": -1})
	_draw()
	var lanes: Array = TermReads.goal_lanes(state, _main._loader)
	var rows: Array = _goal_rows()
	if rows.size() != 2:
		_fail("two goals draw %d rows" % rows.size())
		ns.programme.assign(kept)
		return
	if _page._vote_row.get_parent() != rows[0].get_parent() or not _page._vote_row.get_index() < rows[0].get_index() \
			or not rows[0].get_index() < rows[1].get_index():
		_fail("the middle's order is not the vote, then the goals in the register's order")
	var vote_said := _text(_page._vote_row)
	if not vote_said.contains(Trends.months_text(ahead)):
		_fail("the vote's row does not count to it: '%s'" % vote_said)
	if _text(rows[0].get_child(1)).strip_edges() != Trends.months_text(int(lanes[0]["due"])):
		_fail("a goal on its own clock is tagged '%s', expected '%s'" % [_text(rows[0].get_child(1)), Trends.months_text(int(lanes[0]["due"]))])
	if _text(rows[1].get_child(1)).strip_edges() != tr("at the vote"):
		_fail("a goal judged at the vote is tagged '%s'" % _text(rows[1].get_child(1)))
	if _page._axis.dues() != [int(lanes[0]["due"])]:
		_fail("the axis marks %s, expected the one goal with its own date (%d)" % [_page._axis.dues(), lanes[0]["due"]])
	ns.programme[0]["status"] = ProgrammeK.STATUS_FAIL
	ns.programme[0]["concluded_term"] = int(ns.terms_served)
	ns.programme[0]["concluded_term_month"] = int(ns.months_in_term)
	_draw()
	rows = _goal_rows()
	if _text(rows[0].get_child(1)).strip_edges() != "" or not _page._axis.dues().is_empty():
		_fail("a concluded goal keeps a date: tag '%s', axis %s" % [_text(rows[0].get_child(1)), _page._axis.dues()])
	ns.programme.assign(kept)
	_draw()


func _goal_rows() -> Array:
	return _page._goal_doors.map(func(door: Control) -> Control: return door.get_parent())


## The lead is the chief's read: the month's stored lines, in order, and its first row
## is what the mark in the title bar says.
func _check_one_ranking() -> void:
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	var lines: Array = game.get("lines", [])
	_draw()
	if _page._lead_rows.size() != lines.size():
		_fail("the lead draws %d rows, the month has %d lines" % [_page._lead_rows.size(), lines.size()])
		return
	if lines.is_empty():
		if not _text(_page._lead_box).contains(tr("Nothing presses this month.")):
			_fail("a quiet month's lead does not say so: %s" % _text(_page._lead_box))
		return
	var mark: String = _main._hud.title_bar.chief_mark.title_text()
	if not _text(_page._lead_rows[0]).contains(mark):
		_fail("the lead's first row '%s' is not the mark's '%s'" % [_text(_page._lead_rows[0]), mark])
	for row in _page._lead_rows:
		if _buttons(row).size() != 1:
			_fail("a lead tile carries %d buttons, expected one Open" % _buttons(row).size())
		elif (_buttons(row)[0] as Button).text != tr("Open"):
			_fail("a lead tile's button reads '%s'" % (_buttons(row)[0] as Button).text)


func _check_the_counts() -> void:
	var to_answer: int = (load("res://src/ui/events_panel.gd").answer_keys(_main) as Array).size()
	var tile: Control = _page._files_tile
	if (tile != null) != (to_answer > 0):
		_fail("the files tile is %s with %d to answer" % ["drawn" if tile != null else "missing", to_answer])
	var asked: Array = []
	var cb := func(id: String) -> void: asked.append(id)
	_page.window_requested.connect(cb)
	if tile != null:
		if not _text(tile).begins_with(str(to_answer)):
			_fail("the files tile reads '%s', the Folder lists %d to answer" % [_text(tile), to_answer])
		(_buttons(tile)[0] as Button).pressed.emit()
		if asked != ["events"]:
			_fail("the files tile asked for %s, expected Dispatches" % [asked])
	# The requests are the title bar's mark (PR A); the page holds no second count of them.
	if _text(_page).contains("request waiting") or _text(_page).contains("requests waiting") or _page.has_signal("requests_requested"):
		_fail("the page still counts the requests: %s" % _text(_page._lead_box))
	asked.clear()
	if _page._want_doors.is_empty():
		_fail("what the country wants draws no issue")
	else:
		(_page._want_doors[0] as Button).pressed.emit()
		if asked != ["society"]:
			_fail("a want's name asked for %s, expected Opinion" % [asked])
	asked.clear()
	_page._majority_door.pressed.emit()
	if asked != ["majority"]:
		_fail("the majority's door asked for %s, expected the Majority tab" % [asked])
	_page.window_requested.disconnect(cb)


## The outliner's register, less the programme pins the middle draws: four rows, the worst first, each a door.
func _check_open_now() -> void:
	var expected: Array = []
	for section in OutlinerReadings.SECTIONS:
		if section == "agenda":
			continue
		var r: Dictionary = OutlinerReadings.read(section, _main._state, _main._loader)
		expected.append_array(r["all"])
	var shown: Array = _page._open_rows
	if shown.size() != mini(4, expected.size()):
		_fail("the first tile draws %d rows, the register has %d (four at rest)" % [shown.size(), expected.size()])
		return
	if expected.is_empty() and not _text(_page._open_box).contains(tr("Nothing pinned.")):
		_fail("an empty register does not say so: %s" % _text(_page._open_box))
	for i in shown.size():
		var asked: Array = []
		var cb := func(id: String) -> void: asked.append(id)
		_page.window_requested.connect(cb)
		(shown[i] as Button).pressed.emit()
		_page.window_requested.disconnect(cb)
		if asked.size() != 1 or not expected.any(func(r) -> bool: return String(r["window"]) == String(asked[0])):
			_fail("row %d of the first tile asked for %s" % [i, asked])


## Bottom A with a staged state: six moved people show four, the strongest feeling first, each with its word,
## and "All 6" opens People. With a failing firm too the tile spans two tabs, so "All 7" unfolds in place.
func _check_the_people_tile() -> void:
	var ns = _main._state.player()
	var grudges: Dictionary = ns.person_grudges.duplicate()
	var loyalty: Dictionary = ns.person_loyalty.duplicate()
	var companies: Dictionary = ns.companies.duplicate(true)
	ns.person_grudges.clear()
	ns.person_loyalty.clear()
	var ids: Array = _main._loader.person_by_id.keys().slice(0, 6)
	var weights := [0.15, 0.15, 0.15, 0.15, 0.15, 0.5]
	for i in ids.size():
		ns.person_grudges[ids[i]] = weights[i]
	_draw()
	var rows: Array = OutlinerReadings.read("people", _main._state, _main._loader)["all"]
	if rows.size() != 6 or int(rows[0]["grade"]) <= int(rows[1]["grade"]):
		_fail("six staged grudges read as %s" % [rows])
	elif _page._open_rows.size() != 4 or (_page._open_rows[0] as Button).text != String(rows[0]["who"]):
		_fail("the people tile's first of %d rows is not the strongest grudge" % _page._open_rows.size())
	else:
		var said := _text(_page._open_box)
		if not said.contains(String(rows[0]["word"])) or not said.contains(String(rows[1]["word"])):
			_fail("the people tile does not name the feelings: %s" % said)
		var door: Button = _page._open_door
		if door == null or not door.text.contains("6"):
			_fail("no 'All 6' door on six people")
		else:
			var asked: Array = []
			var cb := func(id: String) -> void: asked.append(id)
			_page.window_requested.connect(cb)
			door.pressed.emit()
			_page.window_requested.disconnect(cb)
			if asked != ["people"]:
				_fail("'All 6' on people alone asked for %s" % [asked])
			_stage_failing_firm(ns)
			_draw()
			if _page._open_rows.size() != 4:
				_fail("two sections show %d rows at rest" % _page._open_rows.size())
			if not _page._open_door.text.ends_with("▸"):
				_fail("a door that unfolds in place reads '%s', not a fold glyph" % _page._open_door.text)
			_page._open_door.pressed.emit()
			_page._process(0.0)
			if _page._open_rows.size() != 7 or not _page._open_door.text.ends_with("▾"):
				_fail("'All 7' over two sections shows %d rows under '%s'" % [_page._open_rows.size(), _page._open_door.text])
			_page._open_door.pressed.emit()
			_page._process(0.0)
			if _page._open_rows.size() != 4:
				_fail("a second click leaves %d rows" % _page._open_rows.size())
	ns.person_grudges.assign(grudges)
	ns.person_loyalty.assign(loyalty)
	ns.companies = companies
	_draw()


func _stage_failing_firm(ns) -> void:
	var major = Companies.majors_of(_main._loader, ns.id)[0]
	var live: Dictionary = (ns.companies.get(major.id, {}) as Dictionary).duplicate()
	live["failed"] = true
	live["rescue_months_left"] = 3
	ns.companies[major.id] = live


## The two latest decisions stand in the tile; the rest wait behind "All N".
func _check_the_fold() -> void:
	var recent: Array = _main._state.recent_effects
	var saved: Array = recent.duplicate(true)
	recent.clear()
	for i in 4:
		recent.append({"label": "Decision %d" % i, "month": 1, "year": 2026, "movements": []})
	_page.set_read({"lines": []})
	_draw()
	var tile: Control = _page._decided_box.get_parent()
	if _page._decided_box.visible:
		_fail("the older decisions are unfolded at rest")
	var shown := _text(tile)
	if not shown.contains("Decision 0") or not shown.contains("Decision 1") or shown.contains("Decision 2"):
		_fail("the decisions tile does not show the two latest at rest: %s" % shown)
	if not _page._decided_toggle.visible or not _page._decided_toggle.text.contains("4") \
			or not _page._decided_toggle.text.ends_with("▸"):
		_fail("four decisions and no folded 'All 4' door: '%s'" % _page._decided_toggle.text)
	_page._decided_toggle.pressed.emit()
	if not _page._decided_box.visible or not _text(tile).contains("Decision 3"):
		_fail("'All 4' does not unfold the rest in place")
	_draw()  # a month, a new read or the first tile's "All N" rebuilds the page
	if not _page._decided_box.visible or not _page._decided_toggle.text.contains("▾"):
		_fail("a rebuild folds the decisions shut: '%s'" % _page._decided_toggle.text)
	_page._decided_toggle.pressed.emit()
	if _page._decided_box.visible:
		_fail("a second click does not fold the rest away")
	_draw()
	if _page._decided_box.visible:
		_fail("a rebuild unfolds the decisions the player folded away")
	recent.assign(saved)
	ChiefMarkView.refresh(_main)


## Every read the Overview's Government column showed still renders on the page (the parent's
## ruling on S1, option (a)): the margin over a majority and its line, the censure, 49.3, and
## the state's reads -- the three silent-at-zero ones staged non-zero, then put back.
func _check_the_government_reads() -> void:
	var ns = _main._state.player()
	var key: String = SocietyK.QUALITY_KEYS[0]
	var quality: float = ns.service_quality[key]
	var corruption: float = ns.corruption
	var press: float = ns.press_freedom
	ns.service_quality[key] = float(ns.start_service_quality.get(key, 0.0)) - 0.2
	ns.corruption = 0.3
	ns.press_freedom = -0.4
	_draw()
	var text := _text(_page)
	var need: int = Government.majority_seats(ns) + 1
	var margin := int(ns.coalition_seats) - need
	var expected: Array = [
		"%+d" % margin,
		tr_n("seat over the majority", "seats over the majority", margin) if margin >= 0 \
			else tr_n("seat short of the majority", "seats short of the majority", -margin),
		Strings.t("Military capability %s") % Num.f(ns.military_capability, 2),
		Strings.t("a deployment costs %s%% of GDP") % Num.f(Defence.deployment_cost_pct_gdp(ns), 2),
		Strings.t("%s delivery %s on baseline") % [preload("res://src/sim/opinion_constants.gd").ISSUE_LABEL.get(key, key),
			Num.fs(Society.quality_deviation(ns, key), 2)],
		Strings.t("Administration delivers %.0f%% of funding") % (Society.delivery_factor(ns) * 100.0),
		Strings.t("Press under state oversight (%s)") % Num.fs(ns.press_freedom, 2),
	]
	if ns.censure_rule != "none":
		var censure: Dictionary = Government.resolve_censure(ns, _main._loader.parties.get(ns.id, []), false)
		expected.append("%d of %d" % [int(censure["for_seats"]), int(censure["threshold"])])
	if ns.formation_method == "presidential_appointment":
		expected.append("49.3")
	if not Defence.allies(_main._state, ns.id).is_empty():
		expected.append(", ".join(Defence.allies(_main._state, ns.id)))
	for want in expected:
		if not text.contains(String(want)):
			_fail("the page no longer shows the Overview's government read '%s'" % want)
	var strips: Array = _page.find_children("*", "Control", true, false).filter(func(c) -> bool:
		return c.get_script() == SeatStrip and not c.is_queued_for_deletion())
	if strips.size() != 1 or strips[0].line_label != str(need) or strips[0].line_at() != need:
		_fail("the majority's strip does not mark the %d seats of a majority" % need)
	var held: int = ns.coalition_seats
	for one in [[1, "seat over the majority"], [-1, "seat short of the majority"]]:
		ns.coalition_seats = need + int(one[0])
		_draw()
		var words := _text(_page._under_box).split("\n")
		if not words.has(String(one[1])):
			_fail("one seat from the line does not read '%s': %s" % [one[1], words])
	ns.coalition_seats = held
	var cohabiting: bool = ns.is_cohabitation
	for on in [true, false]:
		ns.is_cohabitation = on
		_draw()
		if _text(_page._under_box).split("\n").has("Cohabitation") != on:
			_fail("with cohabitation %s the majority tile reads: %s" % [on, _text(_page._under_box)])
	ns.is_cohabitation = cohabiting
	ns.service_quality[key] = quality
	ns.corruption = corruption
	ns.press_freedom = press


## The approval figure is the poll, never the truth: months advance until the two round apart.
func _check_approval_is_polled() -> void:
	var ns = _main._state.player()
	for _i in range(24):
		if _rounded_polled() != int(round(ns.overall_approval_pct)):
			break
		_advance_months(1)
	if _rounded_polled() == int(round(ns.overall_approval_pct)):
		_fail("poll noise never separated the rounded approval in 24 months")
		return
	var figure: String = _page._approval_figure.text
	if not figure.begins_with(str(_rounded_polled())):
		_fail("the approval figure reads '%s', the poll says %d" % [figure, _rounded_polled()])


func _check_the_words() -> void:
	_draw()
	# G18's file title counts too, whether or not this month named one: the first line's, as in a tense month.
	var lines: Array = BriefingDriver._games.get(_main.get_instance_id(), {}).get("lines", [])
	if not lines.is_empty():
		_page._about.text = PriorityWords.title(lines[0], _main._state, _main._loader)
		_page._about.show()
	var page_words := _words(_text(_page))
	var lead_words := _words(_text(_page._lead_box))
	if page_words > PAGE_WORDS:
		_fail("the page shows %d words, over its ceiling %d" % [page_words, PAGE_WORDS])
	if lead_words > LEAD_WORDS:
		_fail("the chief's read shows %d words, over its ceiling %d" % [lead_words, LEAD_WORDS])


## A Go opens its line's target (the briefing's own Go table), the page does not open.
func _check_go() -> void:
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	var lines: Array = game.get("lines", [])
	_draw()
	if lines.is_empty() or _page._lead_rows.is_empty():
		return
	# Each row's Go names its own index (the briefing's Go table is indexed by it).
	var last: int = _page._lead_rows.size() - 1
	var said: Array = []
	var spy := func(i: int) -> void: said.append(i)
	_page.go_requested.connect(spy)
	_buttons(_page._lead_rows[last])[0].pressed.emit()
	_page.go_requested.disconnect(spy)
	if said != [last]:
		_fail("row %d's Go asked for %s" % [last, said])
	_draw()
	var file := BriefingDriver.file_of(_main, lines[0])
	var target := String(BriefingDriver.target_of(lines[0])["tab"])
	_buttons(_page._lead_rows[0])[0].pressed.emit()
	if file != "":
		# G2: a desk file is answered on the Folder tab, the Go shows that file there, never nothing.
		_main._events_panel._refresh()
		if not _main._windows.is_open("events") or _main._events_panel.selected() != "file:" + file:
			_fail("the first Go (a desk file) did not show its file '%s' on the Folder" % file)
	elif not _main._windows.is_open(target) and target != "overview":
		_fail("the first Go did not open '%s'" % target)
	_main._windows.open("overview")


## #401 pass 2, RECORD 11: a command sweeps every panel and queues the chief's re-rank for the frame's
## end. The page builds ONCE, on the re-ranked read: a build in the sweep's frame drew the lead the command
## had just made stale, then built again when the read landed.
func _check_one_build_per_command() -> void:
	_draw()
	var before: int = _page.builds
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	var stale := [Priorities._standing("budget", "balance"), Priorities._standing("budget", "balance")]
	game["lines"] = stale  # what the command made stale; the re-rank replaces it
	ChiefMarkView.refresh(_main)  # the page holds that read when the command lands
	_main._windows.mark_all_dirty()  # a command's sweep: dirtied queues the re-rank
	_page._process(0.0)  # the sweep's own frame
	if _page._read.get("lines", []) == stale:
		_fail("the page built on the read the command made stale, before the chief's re-rank")
	_flush_rerank()  # the frame's end
	_page._process(0.0)
	if _page.builds != before + 1:
		_fail("one command built the page %d times, not once" % (_page.builds - before))


## #403 pass 2 T8: the decisions head counts what the tile holds (the month's booked effects and the past
## decisions), and "Nothing committed yet" only when it holds neither.
func _check_the_fold_counts_what_it_holds() -> void:
	var recent: Array = _main._state.recent_effects
	var saved: Array = recent.duplicate(true)
	recent.clear()
	_page.set_read({"lines": [], "effects": [{"text": "A booked line.", "tone": "good"}]})
	_draw()
	var said := _text(_page._decided_box.get_parent())
	if not said.contains("· 1") or said.contains("Nothing committed yet") or _page._decided_toggle.visible:
		_fail("a tile holding one booked line reads '%s'" % said)
	_page.set_read({"lines": []})
	_draw()
	said = _text(_page._decided_box.get_parent())
	if not said.contains("· 0") or not said.contains("Nothing committed yet"):
		_fail("an empty decisions tile does not say so: '%s'" % said)
	recent.assign(saved)
	ChiefMarkView.refresh(_main)


## #403 pass 2 T11: one count -- the files door counts what the Folder's "To answer" lists.
func _check_one_files_count() -> void:
	var ns = _main._state.player()
	var queue: Array = ns.event_queue.duplicate(true)
	var ev = _main._loader.events[0]
	ns.event_queue.append({"event_id": String(ev.id), "event_name": ev.event_name, "months_left": 3, "severity": 1,
		"category": ev.category})  # a desk entry with no card
	_main._hud.inbox.push("A fund", "Hauts-de-France asks.", [{"label": "Open"}])  # a file that is no event
	ChiefMarkView.refresh(_main)
	_draw()
	var want: int = (load("res://src/ui/events_panel.gd").answer_keys(_main) as Array).size()
	if _page._files_tile == null or not _text(_page._files_tile).begins_with(str(want)):
		_fail("the files tile does not count the %d the Folder lists to answer" % want)
	ns.event_queue = queue


## The plate's two other jobs, carried by the page (G2): an item in its last month the lines crowded
## out is shown under the lead with its Go (the parent's rule on #217), and the month's booked effects
## open part 5 (the plate's "What your choices did").
func _check_also_due_and_the_effects() -> void:
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	var saved_also: Array = game.get("also", [])
	var saved_report: Dictionary = game.get("report", {})
	game["also"] = [{"kind": "commitment", "subject": "x|y|meter:balance", "deadline_month": 0, "standing": false,
		"held": false, "go": {"tab": "calendar"}}]
	game["report"] = {"history_entry": {}}
	ChiefMarkView.refresh(_main)
	_draw()
	var lead := _text(_page._lead_box)
	if not lead.contains("Also due this month:"):
		_fail("an item the lines crowded out is not under the lead ('Also due this month:' missing)")
	var said: Array = []
	var spy := func(i: int) -> void: said.append(i)
	_page.go_requested.connect(spy)
	for b in _buttons(_page._lead_box):
		if not _page._lead_rows.any(func(row): return row.is_ancestor_of(b)) \
				and not (_page._files_tile != null and _page._files_tile.is_ancestor_of(b)):
			b.pressed.emit()
	_page.go_requested.disconnect(spy)
	if said != [(game.get("lines", []) as Array).size()]:
		_fail("the footer's Go did not ask for its item's index past the lines: %s" % [said])
	game["also"] = saved_also
	game["report"] = saved_report
	ChiefMarkView.refresh(_main)
	if not FileAccess.get_file_as_string("res://src/ui/chief_mark_view.gd").contains("BriefingEffects.lines("):
		_fail("the page's read no longer carries the month's booked effects (BriefingEffects.lines)")


## The one axis (C3): the past year ends at the seam the polls end at, the future ends at the vote, the months
## are named, and no future name crowds TODAY. A term years ahead marks its years.
func _check_the_axis() -> void:
	var axis := TermLane.new()
	root.add_child(axis)
	var months: Array = []
	for i in 12:
		months.append([2026 if i < 11 else 2027, i + 2 if i < 11 else 1])
	axis.setup(TermLane.Kind.AXIS, 12, 4, {"months": months, "today": [2027, 1], "vote": "MAY 2027"})
	axis.size = Vector2(1000.0, 24.0)
	axis.set_seam(400.0)
	var scale: float = preload("res://src/ui/ui_theme.gd").text_scale()
	var polls := TermLane.new()  # the polls' lane, as wide as the axis' seam less its 1 px
	polls.setup(TermLane.Kind.APPROVAL, 12, 4)
	polls.size = Vector2(399.0, 68.0)
	var today_x: float = polls.past_x(11)
	if today_x > 399.0 - TermLane.DOT_R - 2.0 or not is_equal_approx(axis.past_x(11), today_x) \
			or not is_equal_approx(axis.past_x(0), TermLane.LEFT * scale):
		_fail("today's poll is cut at the seam or off its axis tick: %s, %s .. %s" % [today_x, axis.past_x(0), axis.past_x(11)])
	polls.free()
	if not is_equal_approx(axis.future_x(0), 400.0) or not is_equal_approx(axis.future_x(4), 1000.0 - TermLane.PAD):
		_fail("the future half does not run from the seam to the vote: %s .. %s" % [axis.future_x(0), axis.future_x(4)])
	var said: Array = axis.labels().map(func(l) -> String: return String(l["text"]))
	for want in [DateText.month_year(4, 2026), DateText.month(7), DateText.month(10), tr("TODAY"), DateText.month(2),
			DateText.month(3), DateText.month(4), "MAY 2027"]:
		if not said.has(want):
			_fail("the four-month axis lacks '%s': %s" % [want, said])
	axis.setup(TermLane.Kind.AXIS, 12, 58, {"months": months, "today": [2027, 1], "vote": "NOV 2031"})
	axis.set_seam(400.0)
	said = axis.labels().map(func(l) -> String: return String(l["text"]))
	if not said.has("2028") or said.has(DateText.month(2)):
		_fail("a term 58 months ahead does not mark its years: %s" % [said])
	for label in axis.labels():
		if float(label["x"]) > 400.0 and String(label["text"]) != "NOV 2031" and float(label["x"]) - 400.0 < 40.0 * scale:
			_fail("'%s' crowds TODAY" % label["text"])
	# T3: wide enough for quarters, no two names from TODAY on come closer than the gap, and every year is named.
	for width in [760.0, 1000.0, 1220.0, 1500.0, 2000.0]:
		axis.size = Vector2(width, 24.0)
		var spans: Array = axis.labels().filter(func(l) -> bool: return float(l["x"]) >= 400.0).map(func(l) -> Vector2:
			var half: float = axis._width(String(l["text"])) / 2.0
			return Vector2(float(l["x"]) - half, float(l["x"]) + half))
		spans.sort()
		for i in range(1, spans.size()):
			if spans[i].x - spans[i - 1].y < TermLane.NAME_GAP * scale - 0.01:
				_fail("at %.0f px two axis names stand %.1f px apart" % [width, spans[i].x - spans[i - 1].y])
		said = axis.labels().map(func(l) -> String: return String(l["text"]))
		for year in ["2028", "2029", "2030"]:  # 2031 may give way to the vote's date, which says it
			if not said.any(func(s: String) -> bool: return s.ends_with(year)):
				_fail("at %.0f px the axis does not name %s: %s" % [width, year, said])
	axis.queue_free()


## Pass 1 (#401): every refresh rebuilds the lanes; nothing it replaces may stay orphaned.
var _leak_frame := 0
var _wide_frame := 0
var _usual_frame := 0
var _away_frame := 0
var _back_frame := 0
var _narrow_dock := 0.0


func _start_leak_check() -> void:
	_draw()
	_leak_frame = _frame
	await process_frame
	await process_frame
	_orphans_before = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for _i in 3:
		_page.mark_dirty()
		_page._process(0.0)
	_leak_frame = _frame


func _check_no_leak() -> void:
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if after > _orphans_before:
		_fail("three refreshes left %d orphan nodes behind (%d -> %d)" % [after - _orphans_before, _orphans_before, after])


## The goal lane's figures are on the page as words, the chart kit's table rule: now, the goal, the clock.
func _check_the_goal_tip(lane: Dictionary) -> void:
	var tip := String(lane.get("tip", ""))
	if not tip.contains(Num.f(float(lane["goal"]), 2)):
		_fail("the goal lane's words do not name its goal %s: '%s'" % [Num.f(float(lane["goal"]), 2), tip])
	var door: Button = _page._goal_doors[0]
	var name: Control = door.get_parent().get_child(0)
	if name.tooltip_text != tip:
		_fail("the goal row's name does not carry its now / goal / clock words")


## The middle names which vote it counts to (Society counts the assembly's). A government that answers to no
## president says "assembly vote", and one without the appointment says nothing of 49.3.
func _check_the_vote_is_named() -> void:
	var ns = _main._state.player()
	var executive: bool = ns.has_executive
	var method: String = ns.formation_method
	for staged in [[false, "investiture"], [executive, method]]:
		ns.has_executive = staged[0]
		ns.formation_method = staged[1]
		_draw()
		var want := tr("Presidential vote") if staged[0] else tr("Assembly vote")
		if not _text(_page._vote_row).contains(want):
			_fail("the vote's row reads '%s', expected '%s'" % [_text(_page._vote_row), want])
		if _text(_page).contains("49.3") != (staged[1] == "presidential_appointment"):
			_fail("49.3 on the page is wrong for '%s'" % staged[1])


## T6: the censure result and 49.3 are two reads, the verdict with its own glyph and tone.
func _check_majority_tones() -> void:
	var ns = _main._state.player()
	var read: Dictionary = PresidencyRows.majority(ns, _main._loader)
	if ns.censure_rule != "none":
		var said := String(read["censure"])
		var carried: bool = Government.resolve_censure(ns, _main._loader.parties.get(ns.id, []), false)["carried"]
		if not said.begins_with("✗" if carried else "✓") or int(read["tone"]) != (PanelKit.Tone.BAD if carried else PanelKit.Tone.GOOD):
			_fail("the censure verdict reads '%s' in tone %s" % [said, read["tone"]])
		if said.contains("49.3"):
			_fail("the censure and 49.3 share one line: '%s'" % said)
	if (String(read["article"]) != "") != (ns.formation_method == "presidential_appointment"):
		_fail("49.3 reads '%s' for '%s'" % [read["article"], ns.formation_method])


## T5: "nothing moved" sits on one line in its row, never wrapped one letter wide.
func _check_nothing_moved_one_line() -> void:
	var row: Control = PresidencyRows.effect_row({"label": "x", "month": 1, "year": 2026, "movements": []})
	root.add_child(row)
	var found := false
	for child in row.find_children("*", "Label", true, false):
		if child.text == Strings.t("nothing moved"):
			found = true
			if child.get_parent() is HBoxContainer and child.autowrap_mode != TextServer.AUTOWRAP_OFF:
				_fail("'nothing moved' wraps inside its row")
	if not found:
		_fail("a decision that moved nothing does not say so")
	row.queue_free()


## T3: a concluded goal's chosen mark stays where it was chosen, and its bar is its verdict.
func _check_concluded_goals() -> void:
	var ns = _main._state.player()
	if ns.programme.is_empty():
		return
	var entry: Dictionary = ns.programme[0]
	var saved := entry.duplicate()
	entry["status"] = ProgrammeK.STATUS_FAIL
	entry["months_live"] = 1
	entry["concluded_term"] = int(ns.terms_served)
	entry["concluded_term_month"] = int(ns.months_in_term)
	var lanes: Array = TermReads.goal_lanes(_main._state, _main._loader)
	var before := int(lanes[0]["chosen"])
	ns.months_in_term = int(ns.months_in_term) + 1
	_main._state.history.append(_main._state.history[-1].duplicate() if not _main._state.history.is_empty() else {})
	lanes = TermReads.goal_lanes(_main._state, _main._loader)
	if before >= 0 and int(lanes[0]["chosen"]) > before:
		_fail("a concluded goal's chosen mark slid from %d to %d as the months passed" % [before, lanes[0]["chosen"]])
	# A concluded goal has a verdict and no distance (test_programme_ruler.gd draws it).
	if not (lanes[0]["read"] as Dictionary).is_empty():
		_fail("a missed goal's lane still carries a distance: %s" % lanes[0]["read"])
	_main._state.history.pop_back()
	ns.months_in_term = int(ns.months_in_term) - 1
	ns.programme[0] = saved
	_draw()


## T8: an approval goal reads the polls in its ruler and its words, never the true approval.
func _check_approval_goal_is_polled() -> void:
	var state = _main._state
	var ns = state.player()
	var entry_id := ""
	for e in _main._loader.programme:
		if String(e.get("current_value", "")) == TermReads.APPROVAL_FIELD:
			entry_id = String(e["id"])
			break
	if entry_id == "":
		_fail("no approval goal in the programme content to check")
		return
	ns.programme.append({"entry_id": entry_id, "chosen_term": int(ns.terms_served), "months_live": 0,
		"status": ProgrammeK.STATUS_ACTIVE, "concluded_term": -1, "concluded_term_month": -1})
	var lane: Dictionary = TermReads.goal_lanes(state, _main._loader)[-1]
	var polled := Num.f(TermReads.approval_now(state), 2)
	if not String(lane["tip"]).contains(polled):
		_fail("an approval goal's words read '%s', not the poll %s" % [lane["tip"], polled])
	var read: Dictionary = lane["read"]
	if not is_equal_approx(float(read.get("now", NAN)), TermReads.approval_now(state)):
		_fail("an approval goal's ruler reads %s, the poll says %s" % [read.get("now"), TermReads.approval_now(state)])
	ns.programme.pop_back()


## T7: the page shows the line the chief spoke at the month's end, and a re-rank does not change it.
func _check_the_chiefs_line_is_the_spoken_one() -> void:
	_draw()
	var said: String = _page._said.text
	ChiefMarkView.refresh(_main, true)
	_draw()
	if _page._said.text != said:
		_fail("a mid-month re-rank changed the chief's line on the page from '%s' to '%s'" % [said, _page._said.text])
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	var key := "%d:%d" % [_main._state.get_instance_id(), int(_main._state.year) * 12 + int(_main._state.month)]
	var spoken := String(game.get("spoken_line", "")) if String(game.get("spoken_key", "")) == key else ""
	if spoken != said:
		_fail("the page's chief line '%s' is not the one he spoke this month '%s'" % [said, spoken])


## QA (2) on #401: a goal concluded N months ago keeps the index it was chosen at, however
## many months pass (months_live stops at the conclusion).
func _check_concluded_chosen_mark() -> void:
	var state = _main._state
	var ns = state.player()
	if TermReads.past(state).size() < 8:
		_advance_months(8 - TermReads.past(state).size())
	var past: Array = TermReads.past(state)
	if ns.programme.is_empty() or past.size() < 8:
		_fail("the concluded-mark check needs a programme and 8 months of history (has %d)" % past.size())
		return
	var entry: Dictionary = ns.programme[0]
	var saved := entry.duplicate()
	entry["status"] = ProgrammeK.STATUS_COMPLETE
	entry["months_live"] = 2
	entry["concluded_term"] = int(ns.terms_served)
	entry["concluded_term_month"] = int(ns.months_in_term) - 3
	var chosen := int(TermReads.goal_lanes(state, _main._loader)[0]["chosen"])
	var want := past.size() - 1 - (2 + 3)
	if chosen != want:
		_fail("a goal chosen 5 months ago (2 live, concluded 3 ago) marks index %d, expected %d" % [chosen, want])
	ns.programme[0] = saved


## QA (1) on #401: a month end where the chief speaks puts that line on the page; in the
## next month, before its end, the page carries no line (he has not spoken in it).
func _check_the_spoken_line_month() -> void:
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	game["said_in"] = "a situation he never spoke in"  # month_end's rule: a new situation speaks
	_advance_months(1)
	var spoken := String(game.get("spoken_line", ""))
	if spoken.is_empty():
		_fail("a month end that speaks stored no line for the page")
		return
	if _page._said.text != spoken:
		_fail("the page's chief line '%s' is not the one he spoke '%s'" % [_page._said.text, spoken])
	# G18: under his line, the file that set the month's situation (none in a calm month).
	var pressing := Priorities.pressing(game.get("lines", []))
	var about := "" if pressing.is_empty() else PriorityWords.title(pressing, _main._state, _main._loader)
	if _page._about.text != about or _page._about.visible != (about != ""):
		_fail("the page's file under his line is '%s', not '%s'" % [_page._about.text, about])
	# ...and the mark hands it over, whatever this month ranked, inside the read's word ceiling; once
	# the file has left the read (answered), its title goes too (the brief's "no stale line").
	var ranked: Array = game["lines"]
	var held := Priorities._standing("election", "national", 99999)
	held["held"] = true
	game["lines"] = [held]
	game["spoken_about"] = held
	ChiefMarkView.refresh(_main)
	_draw()
	var named := PriorityWords.title(held, _main._state, _main._loader)
	if _page._about.text != named or not _page._about.visible:
		_fail("a spoken file shows '%s' under his line, not '%s'" % [_page._about.text, named])
	game["lines"] = []
	ChiefMarkView.refresh(_main)
	_draw()
	if _page._about.visible:
		_fail("the answered file is still named under his line: '%s'" % _page._about.text)
	game["lines"] = ranked
	game["spoken_about"] = pressing
	# The next month, before its end: same lines, no new speech.
	var month := int(_main._state.month)
	_main._state.month = month % 12 + 1
	ChiefMarkView.refresh(_main)
	_draw()
	if not _page._said.text.is_empty():
		_fail("the page still shows last month's line '%s' in a month he has not spoken in" % _page._said.text)
	_main._state.month = month
	ChiefMarkView.refresh(_main)


## QA (3) on #401: a second window taking a key already held, as its extra key, is refused.
func _check_a_clashing_key_is_refused() -> void:
	var probe := Control.new()
	_main._windows.register("probe", "probe", probe, KEY_NONE, "", [KEY_Q])
	if _main._windows.id_for_key(KEY_Q) != "overview":
		_fail("a second window took Q from the page: Q opens '%s'" % _main._windows.id_for_key(KEY_Q))


## A refresh after the state moves redraws the first tile (a firm gone leaves the list).
func _check_open_now_clicks_and_redraws() -> void:
	_draw()
	if _page._open_rows.is_empty():
		return
	var old_row: Button = _page._open_rows[0]
	_page.mark_dirty()
	_page._process(0.0)
	if _page._open_rows.has(old_row) or (old_row.is_inside_tree() and not old_row.is_queued_for_deletion()):
		_fail("the first tile did not rebuild its rows after mark_dirty")


## The parent's TAKE on #401 (QA's lead 2): saved at a month end and loaded, the lead carries
## the chief's line for the month's situation -- speak()'s line, with no voice -- not nothing
## until the next month end. Through main's real load (a rebuilt main, #396).
func _check_the_line_survives_a_load() -> void:
	var error := SaveManager.save_game(_main._state, _main._clock, SLOT)
	if error != "":
		_fail("could not save: %s" % error)
		return
	var next = _main._on_load_requested(SLOT)
	if next == null or next == _main:
		_fail("the load handed back no new main")
		return
	_main = next
	_page = _main._overview_panel
	_draw()
	var game: Dictionary = BriefingDriver._games.get(_main.get_instance_id(), {})
	var lines: Array = game.get("lines", [])
	var chief = Staff.chief_of(_main._loader, String(_main._state.player().id))
	var situation := Priorities.situation(lines)
	var want := String(BriefingDriver.chief_said(_main._loader, String(chief.id), situation, BriefingDriver._turn(_main, situation))["text"])
	if _page._said.text.is_empty():
		_fail("after a load the lead shows no line from the chief until the next month end")
	elif _page._said.text != want:
		_fail("after a load the lead says '%s', speak()'s line for '%s' is '%s'" % [_page._said.text, situation, want])
	for path in [SaveManager._path_for(SLOT), SaveManager._path_for(SLOT) + SaveManager.TEMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## The lead's widest month: three held lines and files to answer fit a 1920 window.
func _stage_three_held_lines() -> void:
	root.size = Vector2i(1920, 1080)
	var line := {"kind": "commitment", "subject": "x|y|meter:balance", "standing": false, "held": true, "more": 2,
		"deadline_month": int(_main._state.year) * 12 + int(_main._state.month) + 11, "go": {"tab": "calendar"}}
	_main._windows.open("overview")
	_flush_rerank()
	_page.files_count = func() -> int: return 12
	_page.set_read({"lines": [line, line.duplicate(), line.duplicate()]})
	_wide_frame = _frame


func _check_three_held_lines_fit() -> void:
	var dock: Control = _page.get_parent()
	if _page._lead_rows.size() != 3 or _page._files_tile == null:
		_fail("the three held lines and the files tile were not staged")
	elif _page.size.x > dock.size.x:
		_fail("three held lines make the page %.0f px wide in a %.0f px workspace" % [_page.size.x, dock.size.x])
	_check_the_rows_line_up()


## T1/T2 (the design gate): the approval read sits level with the vote's row; every name column has one
## width, no wider than its cap, and the spare width goes before the door.
func _check_the_rows_line_up() -> void:
	var scale: float = preload("res://src/ui/ui_theme.gd").text_scale()
	var vote: Control = _page._vote_row
	var read: Control = _page._approval_figure.get_parent()
	var off: float = read.get_global_rect().get_center().y - vote.get_global_rect().get_center().y
	if read.size.y <= vote.size.y and absf(off) > 2.0:
		_fail("the approval read sits %.0f px off the vote's row" % off)
	var first: Control = vote.get_child(0)
	var cap: float = OverviewTerm.NAME_MAX_W * scale
	# This window leaves little width to spare, so the flag is read: an expanding name takes it all when wide.
	if first.size_flags_horizontal & Control.SIZE_EXPAND or first.custom_minimum_size.x > cap + 1.0:
		_fail("the name column does not hug its longest name (%.0f px, cap %.0f)" % [first.custom_minimum_size.x, cap])
	for door in _page._goal_doors:
		var row: Control = door.get_parent()
		var other: Control = row.get_child(0)
		if other.visible and row.get_child(1).visible and not is_equal_approx(other.size.x, first.size.x):
			_fail("two name columns of %.0f and %.0f px" % [first.size.x, other.size.x])
	var spare: Control = vote.get_child(4)
	if spare.size.x < 1.0 or spare.size_flags_horizontal != Control.SIZE_EXPAND_FILL:
		_fail("no spare width before the vote row's door (%.0f px)" % spare.size.x)


## The workspace widens with the inbox away and narrows when it returns, under an open page.
func _put_the_inbox_away() -> void:
	_narrow_dock = (_page.get_parent() as Control).size.x
	_main._hud.inbox.slide_out()
	_away_frame = _frame


func _bring_the_inbox_back() -> void:
	if (_page.get_parent() as Control).size.x <= _narrow_dock:
		_fail("putting the inbox away did not widen the workspace")
	_check_the_feet_share_a_line()
	_check_the_lead_box_fits()
	_main._hud.inbox.slide_in()
	_back_frame = _frame


func _check_the_lead_gave_the_width_back() -> void:
	var dock: Control = _page.get_parent()
	if not is_equal_approx(dock.size.x, _narrow_dock):
		_fail("the workspace is %.0f px with the inbox back, was %.0f" % [dock.size.x, _narrow_dock])
	elif _page.size.x > dock.size.x:
		_fail("the lead keeps the wide workspace's width: a %.0f px page in %.0f px" % [_page.size.x, dock.size.x])
	var row: Control = _page._files_tile.get_parent()
	if (row.get_parent() as Control).get_combined_minimum_size().x < row.get_combined_minimum_size().x:
		_fail("the lead's box does not ask the page for its wrapped tiles' width")
	_check_the_lead_box_fits()


## The box under the chief is as tall as its tiles, no taller and no shorter.
func _check_the_lead_box_fits() -> void:
	var tile: Control = _page._files_tile
	var off: float = _page._rows_box.get_global_rect().end.y - tile.get_global_rect().end.y
	if absf(off) > 1.0:
		_fail("the lead's box ends %.0f px off its tiles' foot" % off)


## One held line beside two others and the files (frame 204's lead): they fit side by side, so every
## Open stays on its tag's line and the page scrolls no further for them.
func _stage_a_usual_month() -> void:
	var due: int = int(_main._state.year) * 12 + int(_main._state.month) + 1
	var line := {"kind": "commitment", "subject": "x|y|meter:balance", "standing": false, "held": true, "more": 2,
		"deadline_month": due, "go": {"tab": "calendar"}}
	var other: Dictionary = line.duplicate()
	other.merge({"held": false, "more": 0}, true)
	_page.set_read({"lines": [line, other, other.duplicate()]})
	_usual_frame = _frame


func _check_the_feet_share_a_line() -> void:
	var tiles: Array = _page._lead_rows + [_page._files_tile]
	if tiles.size() != 4 or tiles.has(null):
		_fail("the usual month drew %d tiles" % tiles.size())
		return
	for tile: Control in tiles:
		var door: Button = _buttons(tile)[0]
		var tops: Array = door.get_parent().get_children().map(func(c: Control) -> float: return c.get_rect().get_center().y)
		if tops.max() - tops.min() > 2.0:
			_fail("a lead tile's foot takes two lines in a month that fits: %s px apart" % (tops.max() - tops.min()))
	if _page.size.x > (_page.get_parent() as Control).size.x:
		_fail("the usual month's page is wider than its workspace")


# --- helpers ----------------------------------------------------------------

func _draw() -> void:
	_main._windows.open("overview")
	_flush_rerank()
	_page.mark_dirty()
	_page._process(0.0)


## The frame's end, where a queued re-rank runs (call_deferred): this test steps no frame between.
func _flush_rerank() -> void:
	if _main.has_meta(ChiefMarkView.RERANK_QUEUED):
		ChiefMarkView._rerank_queued(_main)


func _advance_months(months: int) -> void:
	var clock: Node = _main.get_node("Clock")
	for _d in range(DAYS_PER_MONTH * months):
		clock.advance_one_day()
	_main._windows.close_all()
	_draw()


func _rounded_polled() -> int:
	return int(round(PollNoise.displayed(PollNoise.poll_id(_main._state.year, _main._state.month),
		PollingPanel.HEADLINE_KEY, _main._state.player().overall_approval_pct)))


func _buttons(node: Node) -> Array:
	var out: Array = []
	for child in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion():
			out.append(child)
	return out


func _words(text: String) -> int:
	var n := 0
	for w in text.split(" ", false):
		for part in w.split("\n", false):
			if part.strip_edges() != "":
				n += 1
	return n


## Visible text only, skipping nodes queued for deletion and hidden branches.
## Every label's words under `node`, shown or not (the fold is collapsed).
func _labels(node: Node) -> String:
	var out := ""
	for child in node.get_children():
		if child is Label and not child.is_queued_for_deletion():
			out += String(child.text) + "
"
		out += _labels(child)
	return out


func _text(node) -> String:
	if node == null or node.is_queued_for_deletion():
		return ""
	if node is CanvasItem and not node.visible:
		return ""
	var out := ""
	if node is Label:
		out += node.text + "\n"
	elif node is Button:
		out += node.text + "\n"
	elif node is RichTextLabel:
		out += node.get_parsed_text() + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_presidency_page: all checks passed")
		quit(0)
		return
	for f in _failures:
		printerr("FAIL: %s" % f)
	quit(1)
