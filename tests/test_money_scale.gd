extends SceneTree

## Headless test: godot --headless --script res://tests/test_money_scale.gd
## Non-zero exit on any failure.
##
## One money scale game-wide (the author, 2026-11-28): every money figure a player reads is printed by
## effects_strip.gd, in billions, millions, thousands or euros as its size calls for, each with its own unit, so a
## 40 m cost never reads "0.0 bn" on one screen and "-40 m" on another. Pinned: no file of src/ui/ but that one writes
## a money unit into a format string (a walk of the folder, no list of files), and each tier reads through a real row.
## Every sum carries the euro on its right (the author, 2026-11-30), figure, unit and euro held together by no-break
## spaces, and a range is printed in one unit. The Books scale gives up its half mark when its end figure grows into it.
## The assembly poll's price (thousands) and the poll strip's neutral price are test_poll_card.gd's.

const FigureUnit = preload("res://src/ui/figure_unit.gd")
const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const President = preload("res://src/sim/president.gd")
const PartyMoney = preload("res://src/sim/party_money.gd")
const CampaignChest = preload("res://src/ui/campaign_chest.gd")
const ChartRange = preload("res://src/ui/chart_range.gd")
const CompanyVerb = preload("res://src/ui/company_verb.gd")
const EconomyPanel = preload("res://src/ui/economy_panel.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const FinanceLever = preload("res://src/ui/finance_lever.gd")
const FinanceOfWhich = preload("res://src/ui/finance_of_which.gd")
const FinancesPanel = preload("res://src/ui/finances_panel.gd")
const LeverWords = preload("res://src/ui/lever_words.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const Strings = preload("res://src/ui/strings.gd")

const UI_DIR := "res://src/ui"
const FORMATTER := "effects_strip.gd"

## A money unit written by hand: after a placeholder ("%s bn", "%.0fbn", "%s m", "%s k", a no-break space too), before
## one ("EUR %.0f", "€%s"), or glued to a figure (" bn"). A unit that is not a sum's (" €/l" on a rate, "bn € a year"
## on an axis) passes.
const BY_HAND := [
	"%[-+ 0-9.]*[sdf][\\s\\x{a0}]*(bn|Bn|BN)\\b",
	"%[-+ 0-9.]*[sdf][ \\x{a0}][mk]\\b",
	"(€|EUR)\\s*%",
	"\"\\s+(bn|Bn)\"",
	"%[-+ 0-9.]*[sdf][\\s\\x{a0}]*€",
	"\"[\\s\\x{a0}]*€[\\s\\x{a0}]*\"",
]

## A headcount in thousands, not money (PanelKit.pop_text): the one line the walk lets through, in that file only.
const HEADCOUNT := ["panel_kit.gd", "return \"%.0f k\" % (pop / 1_000.0)"]

var _failures: Array[String] = []
var _loader
var _state
var _panel
var _finances
var _head: Label
var _frame := 0


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	Strings.set_language("en")
	_panel = EconomyPanel.new()
	root.add_child(_panel)
	_finances = FinancesPanel.new()
	root.add_child(_finances)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_panel.show()
			_state = GameState.new_game(_loader, "FRA")
			_panel.setup(_state, _loader)
			_finances.show()
			_finances.setup(_state, _loader)
			_head = Label.new()
			root.add_child(_head)
			_head.size = Vector2(240.0, 40.0)
			FinanceLever.axis(_head, ["0", "279", "558"])
		3:
			_check_the_lint_catches()
			_check_no_unit_by_hand()
			_check_a_level()
			_check_a_finer_grain()
			_check_billions_on_the_economy_page()
			_check_millions_on_an_offer()
			_check_millions_on_the_strip()
			_check_small_parts_of_the_books()
			_check_a_party_with_nothing()
			_check_a_price_range_from_nothing()
			_check_range_labels_stay_inside()
			_check_a_range_takes_one_unit()
			_check_a_total_rounds()
			_check_a_books_row_keeps_its_unit()
			_check_the_euro_stays_with_its_figure()
			if not (_head.get_child(1) as Label).visible:
				_fail("premise: a short scale on a 240 px head hides its half mark")
			(_head.get_child(2) as Label).text = "558 000 000 000 bn €"
		6:
			if (_head.get_child(1) as Label).visible or _head.size.x != 240.0:
				_fail("an end figure grown under a still head leaves the half mark beside it (head %s)" % _head.size)
			_finish()
	return false


func _lint() -> Array[RegEx]:
	var out: Array[RegEx] = []
	for pattern in BY_HAND:
		out.append(RegEx.create_from_string(pattern))
	return out


## The string literals of one line of code, a comment left out.
func _literals(line: String) -> PackedStringArray:
	var out := PackedStringArray()
	# A comment, and the console's own dump, are not read by a player.
	if line.strip_edges().begins_with("#") or line.strip_edges().begins_with("print("):
		return out
	for hit in RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"|#.*$").search_all(line):
		if not hit.get_string().begins_with("#"):
			out.append(hit.get_string())
	return out


func _by_hand(line: String, rules: Array[RegEx]) -> bool:
	for literal in _literals(line):
		for rule in rules:
			if rule.search(literal) != null:
				return true
	return false


## The walk below proves nothing if its rules match nothing.
func _check_the_lint_catches() -> void:
	var rules := _lint()
	for bad in ["x = Strings.t(\"%s bn\") % a", "tr(\"EUR %.0fbn\")", "tr(\"€%s m · %s\")", "tr(\"poll — €%s k\")",
			"\"Debt %.0f Bn, %.0f%% of GDP\"", "\"%.1f m\"", "\"%d m\"", "\"%.0f k €\"", "\"%s bn €\"", "t(\"%s to %s m\")", "t(\"%s m\")",
"Num.f(a, 1) + \" bn\"", "t(\"%s € a job\")", "t(\"%s €\")", "figure + \" €\""]:
		if not _by_hand(bad, rules):
			_fail("the lint misses %s" % bad)
	for good in ["## \"%s bn\" in a comment", "x = 1  # \"%s bn\"", "tr(\"%d months\")", "{\"bn\": bn}",
			"t(\"bn € a year\")", "return \" €/l\"", "t(\" € a passenger\")", "t(\"Deficit, bn a year\")", "t(\"%d min\")"]:
		if _by_hand(good, rules):
			_fail("the lint flags %s" % good)


func _check_no_unit_by_hand() -> void:
	var rules := _lint()
	var seen := 0
	var folders := [UI_DIR]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd") or file == FORMATTER:
				continue
			seen += 1
			var lines := FileAccess.get_file_as_string(folder.path_join(file)).split("\n")
			for i in lines.size():
				if file == HEADCOUNT[0] and lines[i].strip_edges() == HEADCOUNT[1]:
					continue
				if _by_hand(lines[i], rules) or lines[i].contains("EffectsStrip.money_text("):
					_fail("%s:%d writes money by hand: %s" % [file, i + 1, lines[i].strip_edges()])
	if seen < 100:
		_fail("the walk read only %d files of %s" % [seen, UI_DIR])


## A level in a table: whole billions from ten, one decimal under, then the smaller units; a minus kept, no "+".
func _check_a_level() -> void:
	for pair in [[1284.4, "1284 bn €"], [10.0, "10 bn €"], [-12.6, "-13 bn €"], [9.4, "9.4 bn €"], [-0.4, "-0.4 bn €"],
			[0.04, "40 m €"], [0.0019, "1.9 m €"], [-0.004, "-4.0 m €"], [-0.00005, "-50 k €"], [0.0000004, "400 €"], [0.0, "0.0 bn €"],
			# Neither tier ever prints "10.0".
			[0.00994, "9.9 m €"], [0.00995, "10 m €"], [0.00996, "10 m €"], [9.94, "9.9 bn €"], [9.96, "10 bn €"]]:
		var got := EffectsStrip.level_text(float(pair[0]))
		if got != _nb(String(pair[1])):
			_fail("level_text(%s) reads '%s', not '%s'" % [pair[0], got, pair[1]])


## Two sums close under a billion stay apart where the page asks for two decimals (the register's price range).
func _check_a_finer_grain() -> void:
	for pair in [[0.104, "0.10 bn €"], [0.151, "0.15 bn €"], [0.04, "40 m €"], [0.0, "0.00 bn €"]]:
		var got := EffectsStrip.size_text(float(pair[0]), 2)
		if got != _nb(String(pair[1])):
			_fail("size_text(%s, 2) reads '%s', not '%s'" % [pair[0], got, pair[1]])


func _words_of(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + " | "
	return out


## The page's one sum of money is the month's deficit, the top bar's own text (the two GDP tiles left it, R1): in the
## shared formatter's scale, and no unit of its own.
func _check_billions_on_the_economy_page() -> void:
	var money := String(StripReadings.read("deficit", _state, _loader)["text"])
	if not money.ends_with("\u00a0bn\u00a0€"):
		_fail("premise: France's deficit reads '%s'" % money)
	var words := _words_of(_panel)
	var printed: Array = _panel.find_children("*", "HBoxContainer", true, false).filter(
		func(c: Node) -> bool: return c.get_script() == FigureUnit and not c.is_queued_for_deletion()).map(
		func(c: Node) -> String: return String(c.get_meta("shown")))
	if not printed.has(money):
		_fail("the Economy page does not print the deficit as '%s': %s" % [money, printed])
	if words.contains("EUR "):
		_fail("the Economy page still writes its own unit: %s" % words.left(300))


func _check_millions_on_an_offer() -> void:
	var said := LeverWords.offer_terms({"currency": "party_money", "amount_eur_m": 40.0})
	if not said.begins_with(_nb("40 m € ")):
		_fail("a 40 m offer reads '%s'" % said)


## The author's bug: a month's balance under 50 m read "0.0 bn".
func _check_millions_on_the_strip() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	ns.deficit_pct_gdp = 0.04 * 12.0 * 100.0 / ns.gdp_eur_bn  # a month's deficit of 40 m
	var reading := StripReadings.read("deficit", state, _loader)
	if String(reading.get("text", "")) != _nb("40 m €"):
		_fail("a 40 m month reads '%s' on the strip" % reading.get("text", ""))


func _check_small_parts_of_the_books() -> void:
	var box := VBoxContainer.new()
	root.add_child(box)
	FinanceOfWhich.build(box, [{"part": "tariffs", "bn": 0.04}, {"part": "plant rescues", "bn": 0.0000004},
		{"part": "the Union", "bn": -14.52}], "x", {"open_groups": {"x": true}, "toggle": func(_id: String) -> void: pass})
	var words := _words_of(box)
	for figure in ["+40 m €", "+400 €", "-14.5 bn €"]:
		if not words.contains(_nb(figure)):
			_fail("the books' parts do not read '%s': %s" % [figure, words])
	box.free()


## The party's books are kept in millions: an empty chest reads "0 m", never "0.0 bn".
func _check_a_party_with_nothing() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	President.adjust_party_money_eur_m(ns, _loader, String(ns.incumbent_party_id), -PartyMoney.money_eur_m(ns, _loader))
	var box := VBoxContainer.new()
	root.add_child(box)
	CampaignChest.build(box, ns, _loader)
	var words := _words_of(box)
	if words.contains("0.0\u00a0bn") or not words.contains(_nb("| 0 m € |")):
		_fail("an empty chest reads: %s" % words)
	box.free()
	if EffectsStrip.millions_text(-0.0019) != _nb("-1.9 m €") or EffectsStrip.millions_text(1e-12) != _nb("0 m €"):
		_fail("millions_text reads '%s' and '%s'" % [EffectsStrip.millions_text(-0.0019), EffectsStrip.millions_text(1e-12)])


## A range with an end at nothing says "up to": never "0.0 bn to 40 m".
func _check_a_price_range_from_nothing() -> void:
	for case in [[0.0, 0.04, "Costs the treasury up to 40 m €."], [0.02, 0.04, "Costs the treasury 20 to 40 m €."],
			[-1.0, 2.0, "Costs the treasury -1.0 to 2.0 bn €."], [-0.04, 0.0, "Raises up to 40 m € for the treasury."],
			[-0.04, -0.02, "Raises 20 to 40 m € for the treasury."]]:
		var said := CompanyVerb.treasury_range(float(case[0]), float(case[1]))
		if said != _nb(String(case[2])):
			_fail("a price from %s to %s reads '%s'" % [case[0], case[1], said])


## A wide figure under an end mark is moved in, never drawn past the chart's edges.
func _check_range_labels_stay_inside() -> void:
	var chart := ChartRange.new()
	root.add_child(chart)
	chart.setup(1.0, 1.1, 1.25)
	chart.size = Vector2(240.0, 40.0)
	for value in [1.0, 1.1, 1.25]:
		var left: float = chart.label_left(value, 110.0)
		if left < 0.0 or left + 110.0 > 240.0:
			_fail("the label of %s starts at %s, past a 240 px chart" % [value, left])
	if absf(chart.label_left(1.1, 20.0) + 10.0 - chart.tick_x()) > 0.5:
		_fail("a label with room is not centred on its mark")
	chart.free()


## One unit for both ends, the one the larger end needs; an end that is nothing in it reads "up to".
func _check_a_range_takes_one_unit() -> void:
	# lo, hi, places, signed, the words
	for case in [[0.099, 0.13, 2, false, "0.10 to 0.13 bn €"], [-0.5, -0.04, 1, true, "-0.50 to -0.04 bn €"],
			[-0.03, -0.02, 1, true, "-30 to -20 m €"], [-0.03, -0.0300001, 1, true, "-30 m €"],
			[-2.0, -1.0, 1, true, "-2.0 to -1.0 bn €"], [-4.12, -4.08, 1, true, "-4.1 bn €"],
			[0.0, 0.04, 1, false, "up to 40 m €"], [-0.04, 0.0, 1, true, "0 to -40 m €"],
			[0.0, 0.04, 1, true, "0 to +40 m €"], [-0.04, 0.0, 1, false, "0 to -40 m €"], [0.0, -2.0, 1, true, "0 to -2.0 bn €"],
			[0.004, 2.0, 1, false, "up to 2.0 bn €"], [0.0004, 0.02, 1, false, "0.4 to 20.0 m €"],
			[0.0, 0.0, 1, true, "0.0 bn €"], [0.1004, 0.099, 2, false, "0.10 bn €"]]:
		var got := EffectsStrip.range_text(float(case[0]), float(case[1]), int(case[2]), bool(case[3]))
		if got != _nb(String(case[4])):
			_fail("a range from %s to %s reads '%s', not '%s'" % [case[0], case[1], got, case[4]])
	# The three figures of a range bar read in the range's unit.
	for pair in [[0.099, "0.10 bn €"], [0.11, "0.11 bn €"], [0.13, "0.13 bn €"]]:
		var got := EffectsStrip.size_in(float(pair[0]), 0.099, 0.13, 2)
		if got != _nb(String(pair[1])):
			_fail("%s in its range reads '%s', not '%s'" % [pair[0], got, pair[1]])


## A total rounds to the nearest billion (QA's lead 8 on #489).
func _check_a_total_rounds() -> void:
	for pair in [[1284.6, "1285 bn €"], [1.6, "2 bn €"], [-12.4, "12 bn €"], [0.6, "1 bn €"], [0.4, "0.4 bn €"], [0.0, "0 bn €"]]:
		var got := EffectsStrip.whole_text(float(pair[0]))
		if got != _nb(String(pair[1])):
			_fail("whole_text(%s) reads '%s', not '%s'" % [pair[0], got, pair[1]])


## Every row of the Books prints its money with its own unit and the euro, never a bare figure under a header's unit
## (QA's lead 7 on #489).
func _check_a_books_row_keeps_its_unit() -> void:
	var unit := RegEx.create_from_string("^-?[0-9.]+\\x{a0}(bn|m|k)\\x{a0}€$")
	var levers: Array = _finances.find_children("Lever_*", "", true, false)
	for lever in levers:
		var cell := (lever as Node).get_parent().get_child((lever as Node).get_index() + 1) as Label
		if cell == null or unit.search(cell.text) == null:
			_fail("%s reads '%s' for its money" % [(lever as Node).name, "no cell" if cell == null else cell.text])
	if levers.size() < 10:
		_fail("premise: only %d rows on the Books" % levers.size())


## A sum never wraps between its figure, its unit and its euro.
func _check_the_euro_stays_with_its_figure() -> void:
	for said in [EffectsStrip.money_text(6.0), EffectsStrip.sum_text(-0.04), EffectsStrip.sum_text(0.000005),
			EffectsStrip.sum_text(0.0000008), EffectsStrip.level_text(40.0), EffectsStrip.whole_text(40.0),
			EffectsStrip.millions_text(0.0)]:
		if not said.ends_with("\u00a0€") or said.contains(" "):
			_fail("'%s' can wrap inside itself" % said)
	if not EffectsStrip.per_job_text("15 100", "0.13").begins_with("15 100\u00a0€ "):
		_fail("the price a job does not hold its euro: '%s'" % EffectsStrip.per_job_text("15 100", "0.13"))


## A sum as the formatter writes it, the words around it left as typed: figure, unit and euro joined by no-break
## spaces.
func _nb(said: String) -> String:
	return RegEx.create_from_string(" (bn|m|k) €").sub(said, "\u00a0$1\u00a0€", true).replace(" €", "\u00a0€")


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_money_scale: all checks passed")
		quit(0)
	else:
		for f in _failures:
			printerr(f)
		quit(1)
