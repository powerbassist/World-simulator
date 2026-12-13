extends SceneTree

## Headless test: godot --headless --script res://tests/test_growth_block.gd
## Non-zero exit on any failure.
##
## V5.3, the author's pick C on "what drives growth": the Economy screen's table
## splits growth's move over a picked span and its level now into the sim's own
## terms. Pinned: the rows sum to the change and to the level on every span (a
## dropped term goes red), a term the screen does not know still lands in a row,
## NOW is the last entry's term, the picker changes MOVED, a family with no cause
## says so, a game with nothing to compare says that too, a door asks for its
## screen, and the two other families never wear a hue near the player's accent.
## Under the block, unemployment and debt are not said a second time once their
## charts draw a line (the word budget); before that the sentences stay.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const EconomyPanel = preload("res://src/ui/economy_panel.gd")
const GrowthCauses = preload("res://src/ui/growth_causes.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const AccentRule = preload("res://src/ui/accent_rule.gd")
const Num = preload("res://src/ui/num.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Strings = preload("res://src/ui/strings.gd")
const ChartBars = preload("res://src/ui/chart_bars.gd")
const EconomySheets = preload("res://src/ui/economy_sheets.gd")
const ChartLine = preload("res://src/ui/chart_line.gd")

const TERMS := ["trend", "gap", "demand", "external", "coercion", "firm", "regulation", "unrest",
	"cycle", "inflation", "energy", "process", "clamp"]

var _failures: Array[String] = []
var _loader
var _state
var _panel
var _asked: Array = []
var _frame := 0
var _moved_before := ""


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_state = GameState.new_game(_loader, "FRA")
	_check_sums()
	_check_unknown_term()
	_check_no_baseline()
	_check_names()
	_check_colours()
	_check_lead()
	_state.history.assign(_history())
	_state.player().months_in_term = 3
	_panel = EconomyPanel.new()
	root.add_child(_panel)
	_panel.setup(_state, _loader)
	_panel.tab_requested.connect(func(id: String) -> void: _asked.append(id))


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		4:
			_check_the_head_of_the_sheet()
			_moved_before = _cell("demand", "moved")
			if _moved_before == "":
				_fail("the table has no row for the budget")
			_segment("term").grab_focus()
			_press_segment("term")
		7:
			var focused := root.gui_get_focus_owner()
			if focused == null or focused.get_meta("segment", "") != "term":
				_fail("picking a span from the keyboard leaves the focus on %s" % focused)
			# Diplomacy opens with no nation picked and no verb: no door leads there.
			for term in ["external", "coercion"]:
				if _find(_row(term), func(n: Node) -> bool: return n is Button) != null:
					_fail("the %s row has a door to a screen without its lever" % term)
			var after := _cell("demand", "moved")
			if after == _moved_before:
				_fail("picking The term left MOVED at %s" % after)
			_press_door("demand")
			if _asked != ["finances"]:
				_fail("the budget's door asked for %s, not the Finances screen" % [_asked])
			_quiet_month()
		10:
			if not _words(_panel).contains("nothing in force"):
				_fail("a family with no cause does not read 'nothing in force'")
			_check_said_once()
			_check_your_decisions_door()
			_months_of(_history() + _history())
		13:
			_check_said_once()
			_check_page_doors()
			var trends := _words(_panel).count("over 6 months.")
			if trends != 0:
				_fail("%d six-month sentences under the charts: the deficit's change is its plate's pill (H1)" % trends)
			_months_of(_history().slice(-1))
		16:
			_check_said_once()
			# Months of history, one of them carrying the two figures: the charts still draw no line.
			var thin := _history()
			for entry in thin.slice(0, -1):
				entry.erase("unemployment_pct")
				entry.erase("debt_to_gdp_pct")
			_months_of(thin)
		19:
			_check_said_once()
			_hold_a_door()
		21:
			var focused := root.gui_get_focus_owner()
			if focused == null or focused.theme_type_variation != ControlStyle.DOOR or not _panel._rows.is_ancestor_of(focused):
				_fail("a refresh left the keyboard on %s, not on a door of the finances rows" % focused)
			_without_money_readings()
		24:
			_check_no_bars_without_readings()
			_months_of(_one_knock_cause())
		27:
			_check_a_lone_cause_and_a_small_move()
			_finish()
	return false


## Four months, December to March: every term non-zero and moving, growth their sum.
func _history() -> Array:
	var out: Array = []
	var stamps := [[2025, 12], [2026, 1], [2026, 2], [2026, 3]]
	for m in stamps.size():
		var terms := {}
		var sum := 0.0
		for i in TERMS.size():
			var value := (0.11 + 0.013 * i) * (1.0 + 0.37 * m) * (1.0 if i % 3 else -1.0)
			terms[TERMS[i]] = value
			sum += value
		out.append({"year": stamps[m][0], "month": stamps[m][1], "growth_terms": terms, "growth_annual_pct": sum,
			"unemployment_pct": 7.0, "debt_to_gdp_pct": 110.0, "deficit_pct_gdp": 5.0, "total_revenue_pct_gdp": 46.0, "total_spending_pct_gdp": 51.0})
	return out


func _check_sums() -> void:
	var history := _history()
	# "year" starts at the year before's last month, December (the fixture's first).
	var before := {"month": 2, "year": 0, "term": 1}
	for span in before:
		var model: Dictionary = GrowthCauses.model(history, span, 2 if span == "term" else 3)
		var old: Dictionary = history[before[span]]
		var moved: float = model["trend"]["moved"]
		var now: float = model["trend"]["now"]
		var seen := ["trend"]
		for family in model["families"]:
			moved += float(family["moved"])
			now += float(family["now"])
			for row in family["rows"]:
				seen.append(row["term"])
				if absf(row["now"] - history[-1]["growth_terms"][row["term"]]) > 1e-9:
					_fail("%s: NOW for %s is %f, not the last month's term" % [span, row["term"], row["now"]])
		var change: float = history[-1]["growth_annual_pct"] - old["growth_annual_pct"]
		if absf(moved - change) > 1e-9 or absf(model["growth"]["moved"] - change) > 1e-9:
			_fail("%s: MOVED rows sum to %f, growth moved %f" % [span, moved, change])
		if absf(now - history[-1]["growth_annual_pct"]) > 1e-9:
			_fail("%s: NOW rows sum to %f, growth is %f" % [span, now, history[-1]["growth_annual_pct"]])
		for term in TERMS:
			if not seen.has(term):
				_fail("%s: no row for the term %s" % [span, term])


func _check_unknown_term() -> void:
	var history := _history()
	history[-1]["growth_terms"]["tides"] = 0.5
	history[-1]["growth_annual_pct"] += 0.5
	var model: Dictionary = GrowthCauses.model(history, "month", 3)
	var found := false
	var now: float = model["trend"]["now"]
	for family in model["families"]:
		now += float(family["now"])
		for row in family["rows"]:
			found = found or row["term"] == "tides"
	if not found or absf(now - history[-1]["growth_annual_pct"]) > 1e-9:
		_fail("a term the screen does not know is dropped")


func _check_no_baseline() -> void:
	if not GrowthCauses.model([], "month", 0).is_empty():
		_fail("an empty history drew a table")
	var one := _history().slice(-1)
	var model: Dictionary = GrowthCauses.model(one, "month", 0)
	if model.is_empty() or not is_nan(model["growth"]["moved"]) or not model["since"].is_empty():
		_fail("one month alone claims a move: %s" % [model.get("growth")])
	# A save from before the terms: the oldest month that has them is the span's start.
	var older := _history()
	older[0].erase("growth_terms")
	older[1].erase("growth_terms")
	model = GrowthCauses.model(older, "term", 3)
	if int(model["since"].get("month", 0)) != 2:
		_fail("the term's start is %s, not the oldest month with terms" % [model["since"].get("month")])


func _check_names() -> void:
	var history := _history()
	history[-2]["growth_terms"]["demand"] = -0.44
	history[-1]["growth_terms"]["demand"] = -0.40
	history[-2]["growth_terms"]["gap"] = -0.2
	history[-1]["growth_terms"]["gap"] = -0.3
	var names := {}
	for family in GrowthCauses.model(history, "month", 3)["families"]:
		for row in family["rows"]:
			names[row["term"]] = row["name"]
	if names.get("demand") != "Your budget, wearing off":
		_fail("a budget moving back to zero is named '%s'" % names.get("demand"))
	if names.get("gap") != "Cooling off":
		_fail("a negative gap is named '%s'" % names.get("gap"))


## The growth sheet opens on one whole sentence: growth against its trend, then the biggest drag and the biggest lift
## once each is 0.05 point of growth or more (N4). Every case is one form, so a case is a fixed string, never glued.
func _check_lead() -> void:
	Strings.set_language("en")
	var history := _history()
	var model: Dictionary = GrowthCauses.model(history, "month", 3)
	var growth: float = history[-1]["growth_annual_pct"]
	var trend: float = history[-1]["growth_terms"]["trend"]
	var lead := GrowthCauses.lead(model)
	var side := "under" if growth < trend else "over"
	if not lead.begins_with("Growth is %s%%, %s its trend of %s%%." % [_n(growth), side, _n(trend)]):
		_fail("the lead does not open on growth against its trend: '%s'" % lead)
	var worst := ""
	var best := ""
	var down := 0.0
	var up := 0.0
	for term in history[-1]["growth_terms"]:
		var v: float = history[-1]["growth_terms"][term]
		if term == "trend":
			continue
		if v < down:
			down = v
			worst = term
		if v > up:
			up = v
			best = term
	# A cause is quoted by its plain name, never by its "easing" form, and without its figure.
	for pair in [["Drag: ", worst], ["Lift: ", best]]:
		var now: float = history[-1]["growth_terms"][pair[1]]
		var plain := "Cooling off" if pair[1] == "gap" and now < 0.0 else GrowthCauses.line_name(pair[1])
		var said: String = pair[0] + plain + "."  # the figure is in the table, two rows under (F5)
		if not lead.contains(said):
			_fail("the lead does not say '%s': '%s'" % [said, lead])
	if lead.contains("easing") or lead.contains("points"):
		_fail("the lead names a cause's trend or a gap figure: '%s'" % lead)
	# Causes under 0.05 point are not named; none left, the sentence stops at the trend.
	for term in history[-1]["growth_terms"]:
		if term != "trend":
			history[-1]["growth_annual_pct"] += 0.04 - float(history[-1]["growth_terms"][term])
			history[-1]["growth_terms"][term] = 0.04
	var quiet := GrowthCauses.lead(GrowthCauses.model(history, "month", 3))
	if quiet.contains("Drag") or quiet.contains("Lift"):
		_fail("a cause of 0.04 point is named: '%s'" % quiet)
	# Growth that prints as its trend is "at its trend", in one form.
	for term in history[-1]["growth_terms"]:
		if term != "trend":
			history[-1]["growth_terms"][term] = 0.0
	history[-1]["growth_annual_pct"] = float(history[-1]["growth_terms"]["trend"])
	var flat := GrowthCauses.lead(GrowthCauses.model(history, "month", 3))
	if flat != "Growth is %s%%, at its trend." % _n(history[-1]["growth_terms"]["trend"]):
		_fail("growth at its trend reads '%s'" % flat)
	if GrowthCauses.lead({}) != "":
		_fail("a game with no terms still has a lead")


func _n(value: float) -> String:
	return Num.f(value, 2).replace("-", "\u2212")


## F5: one row over the table and the chart (the sentence and the picker), the sentence not in LEAD, the title in the
## table's header, no caption over or under the chart.
func _check_the_head_of_the_sheet() -> void:
	var lead := _find(_panel, func(n: Node) -> bool: return n is Label and n.name == "Lead")
	if lead == null:
		_fail("the growth sheet has no sentence")
		return
	if lead.theme_type_variation != ControlStyle.STRONG:
		_fail("the sentence is drawn as %s, not strong at body size" % lead.theme_type_variation)
	if lead.get_parent().find_children("*", "Button", true, false).size() != 3:
		_fail("the span picker is not on the sentence's row")
	var words := _words(_panel)
	for gone in ["Against trend, by month", "Columns: what pushes it, keyed at right.", "moved since"]:
		if words.contains(gone):
			_fail("'%s' still stands on the growth sheet" % gone)
	var row := _find(_panel, func(n: Node) -> bool: return n.get_meta("header", false))
	if row == null or not _words(row).contains("What drives growth"):
		_fail("the table's header row does not say what the table is")


## March with Catch-up as the only knock-on cause, moving by 0.02 point since February.
func _one_knock_cause() -> Array:
	var history := _history()
	for entry in history:
		for term in ["unrest", "inflation", "clamp"]:
			entry["growth_annual_pct"] -= entry["growth_terms"][term]
			entry["growth_terms"][term] = 0.0
	history[-2]["growth_terms"]["gap"] = 0.28
	history[-1]["growth_terms"]["gap"] = 0.30
	return history


## F6: a family with one cause is one row, the family's name and the cause's on it; a move under 0.05 point is dim.
func _check_a_lone_cause_and_a_small_move() -> void:
	var family := _find(_panel, func(n: Node) -> bool: return n.get_meta("family", "") == "knock")
	if family == null:
		_fail("no knock-on row")
		return
	var said := _words(family)
	if not said.to_lower().contains("knock-on effects") or not said.contains("Catch-up"):
		_fail("the lone cause's row reads '%s'" % said)
	if family.get_meta("term", "") != "gap":
		_fail("the lone cause's row is not the cause's too")
	var rows: Array = _panel.find_children("*", "", true, false).filter(
		func(n: Node) -> bool: return not n.is_queued_for_deletion() and n.get_meta("term", "") == "gap")
	if rows.size() != 1:
		_fail("Catch-up stands on %d rows, not one" % rows.size())
	var moved := _find(family, func(n: Node) -> bool: return n.get_meta("column", "") == "moved")
	if moved == null or moved.theme_type_variation != UiTheme.CAPTION:
		_fail("a move of 0.02 point is not dim")


## "Your decisions" has its door to Finances with nothing in force too.
func _check_your_decisions_door() -> void:
	var row := _find(_panel, func(n: Node) -> bool: return n.get_meta("family", "") == "yours")
	if row == null or _find(row, func(n: Node) -> bool: return n is Button) == null:
		_fail("the Your decisions row has no door when nothing is in force")


## Every door on the page asks for its own screen, and the one filled button stands in the workspace's header (R2).
func _check_page_doors() -> void:
	_asked.clear()
	var doors: Array = _panel.find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool: return not b.is_queued_for_deletion() and b.theme_type_variation == ControlStyle.DOOR)
	for door in doors:
		door.pressed.emit()
	# Retired people's lever is the migration law (Parliament); unemployment's is the budget, so only unrest opens Opinion.
	var wanted := ["finances", "society", "energy", "companies", "region", "legislature"]
	for id in wanted:
		if not _asked.has(id):
			_fail("no door on the page opens %s: %s" % [id, _asked])
	for id in _asked:
		if not wanted.has(id):
			_fail("a door opens %s, which the spec does not name" % id)
	_check_sheet_doors()
	# Inflation has no verb in the sim, so its row has no door.
	var inflation := _find(_panel, func(n: Node) -> bool: return n is Label and n.text == "Inflation")
	if inflation == null or _find(inflation.get_parent(), func(n: Node) -> bool: return n is Button) != null:
		_fail("the Inflation row is missing or has a door")
	# One filled button, the header's (R2: header_action()), none in the page; it opens the finance bill's screen.
	var is_filled := func(b: Node) -> bool: return not b.is_queued_for_deletion() and b.theme_type_variation == UiTheme.PRIMARY
	var inside: Array = _panel.find_children("*", "Button", true, false).filter(is_filled)
	var filled: Array = _panel.header_action().find_children("*", "Button", true, false).filter(is_filled)
	if not inside.is_empty() or filled.size() != 1:
		_fail("%d filled buttons in the page and %d in the header, not none and one" % [inside.size(), filled.size()])
	else:
		_asked.clear()
		filled[0].pressed.emit()
		if _asked != ["finances"]:
			_fail("the filled button asks for %s, not finances" % [_asked])
	_asked.clear()


## Each chart sheet's own door asks for its own screen: the set above would pass a growth sheet that led to Energy.
func _check_sheet_doors() -> void:
	for spec in EconomySheets.SHEETS:
		var host := VBoxContainer.new()
		_panel.add_child(host)
		EconomySheets.sheet(host, _state, spec)
		var doors: Array = host.find_children("*", "Button", true, false).filter(
			func(b: Node) -> bool: return b.theme_type_variation == ControlStyle.DOOR)
		# F3: a chart sheet has no door of its own; the header's button serves all three.
		if not doors.is_empty():
			_fail("the %s sheet has %d doors, not none" % [spec["key"], doors.size()])
		host.queue_free()


func _check_colours() -> void:
	for id in _loader.nations:
		var accent: Color = UiTheme.accent_for(_loader.nations[id].flag_bands)
		var colours: Dictionary = GrowthCauses.family_colours(accent)
		for family in ["out", "knock"]:
			if _apart(colours[family], accent) < 30.0:
				_fail("%s: the %s family is %d degrees from the accent" % [id, family, _apart(colours[family], accent)])
		if _apart(colours["out"], colours["knock"]) < 30.0:
			_fail("%s: the two other families wear near hues" % id)
	var usual: Dictionary = GrowthCauses.family_colours(UiTheme.accent_for(_loader.nations["FRA"].flag_bands))
	var german: Dictionary = GrowthCauses.family_colours(UiTheme.accent_for(_loader.nations["DEU"].flag_bands))
	var british: Dictionary = GrowthCauses.family_colours(UiTheme.accent_for(_loader.nations["GBR"].flag_bands))
	if german["out"] == usual["out"]:
		_fail("Germany's gold accent keeps the ochre family")
	if british["knock"] == usual["knock"]:
		_fail("Britain's blue accent keeps the violet family")


func _apart(a: Color, b: Color) -> float:
	return AccentRule.hue_distance(a.h * 360.0, b.h * 360.0)


## March with nothing of the player's in force.
func _quiet_month() -> void:
	var history := _history()
	for entry in history:
		for term in ["demand", "firm", "regulation", "process", "energy"]:
			entry["growth_annual_pct"] -= entry["growth_terms"][term]
			entry["growth_terms"][term] = 0.0
	_months_of(history)


func _months_of(history: Array) -> void:
	var twin = GameState.new_game(_loader, "FRA")
	twin.history.assign(history)
	twin.player().unrest_pct = 3.0  # the unrest row (and its door) stands only once there is some
	_panel.setup(twin, _loader)


## With a chart line drawn the figure is on the chart; with none it is only in the column.
## The page says each figure once: unemployment and debt are beside today's dot on their charts, in the history or without
## it, and never again as a caption or a sentence under the sheets (R1 of the Economy spec).
func _check_said_once() -> void:
	var ns = _panel.get("_state").player()
	var words := "\n" + _words(_panel)
	for sentence in ["\nunemployment\n", "\nDebt %s%% of GDP." % Num.f(ns.debt_to_gdp_pct(), 1)]:
		if words.contains(sentence):
			_fail("'%s' is said again under the chart sheets" % sentence.strip_edges())
	# The positive half: each figure is drawn beside today's dot (has_line: _draw returns early without it), in no Label.
	var drawn: Array = _panel.find_children("*", "Control", true, false).filter(
		func(c: Node) -> bool: return c is ChartLine and not c.is_queued_for_deletion() and c.has_line())
	# Without a fan too, today keeps the right end of the past's room: one point is not drawn at the left edge.
	for chart in drawn:
		if chart._fan.is_empty() and chart._slots() != chart._past + 1:
			_fail("a chart without a fan lays %d slots, not %d" % [chart._slots(), chart._past + 1])
	for figure in ["%s%%" % Num.f(ns.unemployment_pct, 2), "%s%%" % Num.f(ns.debt_to_gdp_pct(), 1)]:
		var said: Array = _panel.find_children("*", "Label", true, false).filter(
			func(l: Node) -> bool: return not l.is_queued_for_deletion() and l.text.contains(figure))
		var dots := drawn.filter(func(c: Node) -> bool: return c._dot == figure).size()
		if dots != 1 or not said.is_empty():
			_fail("%s is drawn on %d dots and %d labels, not on one dot alone" % [figure, dots, said.size()])


## The keyboard on the first door of the sheets of rows, then the page rebuilds them (a month ticked).
func _hold_a_door() -> void:
	var doors: Array = _panel._rows.find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool: return b.theme_type_variation == ControlStyle.DOOR)
	if doors.is_empty():
		_fail("the sheets of rows have no door to hold")
		return
	doors[0].grab_focus()
	_panel._refresh()


## History whose last month lacks revenue and spending: the sheet's rows without the two bars, never two zero bars.
func _without_money_readings() -> void:
	var history := _history()
	for entry in history:
		entry.erase("total_revenue_pct_gdp")
		entry.erase("total_spending_pct_gdp")
	_months_of(history)


func _check_no_bars_without_readings() -> void:
	if _find(_panel, func(n: Node) -> bool: return n.get_script() == ChartBars and n._gap) != null:
		_fail("revenue and spending are drawn from a history that carries neither")
	# F1: "Fills in" is the growth sheet's sentence alone, and only before its first terms.
	if _words(_panel).contains("Fills in as the months pass.") or not _words(_panel).contains("Debt service"):
		_fail("the finances sheet without its readings is not its rows alone")


func _find(node: Node, wanted: Callable) -> Node:
	if node.is_queued_for_deletion():
		return null
	if wanted.call(node):
		return node
	for child in node.get_children():
		var found := _find(child, wanted)
		if found != null:
			return found
	return null


func _row(term: String) -> Node:
	return _find(_panel, func(n: Node) -> bool: return n.get_meta("term", "") == term)


func _cell(term: String, column: String) -> String:
	var row := _row(term)
	if row == null:
		return ""
	var label := _find(row, func(n: Node) -> bool: return n.get_meta("column", "") == column)
	return label.text if label != null else ""


func _segment(id: String) -> Button:
	return _find(_panel, func(n: Node) -> bool: return n is Button and n.get_meta("segment", "") == id) as Button


func _press_segment(id: String) -> void:
	var button := _segment(id)
	if button == null:
		_fail("no %s segment in the picker" % id)
		return
	button.pressed.emit()


func _press_door(term: String) -> void:
	var row := _row(term)
	var door: Node = _find(row, func(n: Node) -> bool: return n is Button) if row != null else null
	if door == null:
		_fail("the %s row has no door" % term)
		return
	door.pressed.emit()


func _words(node: Node) -> String:
	if node.is_queued_for_deletion():
		return ""
	var out: String = node.text + "\n" if node is Label else ""
	for child in node.get_children():
		out += _words(child)
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	for f in _failures:
		printerr("FAIL: %s" % f)
	print("test_growth_block: %d failures" % _failures.size())
	quit(1 if not _failures.is_empty() else 0)
