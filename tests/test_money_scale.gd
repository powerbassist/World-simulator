extends SceneTree

## Headless test: godot --headless --script res://tests/test_money_scale.gd
## Non-zero exit on any failure.
##
## One money scale game-wide (the author, 2026-11-28): every money figure a player reads is printed by
## effects_strip.gd, in billions, millions, thousands or euros as its size calls for, each with its own unit, so a
## 40 m cost never reads "0.0 bn" on one screen and "-40 m" on another. Pinned: no file of src/ui/ but that one writes
## a money unit into a format string (a walk of the folder, no list of files), and each tier reads through a real row.
## The assembly poll's price (thousands) and the poll strip's neutral price are test_poll_card.gd's.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const President = preload("res://src/sim/president.gd")
const PartyMoney = preload("res://src/sim/party_money.gd")
const CampaignChest = preload("res://src/ui/campaign_chest.gd")
const ChartRange = preload("res://src/ui/chart_range.gd")
const CompanyVerb = preload("res://src/ui/company_verb.gd")
const EconomyPanel = preload("res://src/ui/economy_panel.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const FinanceOfWhich = preload("res://src/ui/finance_of_which.gd")
const LeverWords = preload("res://src/ui/lever_words.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const Strings = preload("res://src/ui/strings.gd")

const UI_DIR := "res://src/ui"
const FORMATTER := "effects_strip.gd"

## A money unit written by hand: after a placeholder ("%s bn", "%.0fbn", "%s m", "%s k", a no-break space too), before
## one ("EUR %.0f", "€%s"), or glued to a figure (" bn"). A unit that is not a sum's ("%s € a job", " €/l", "bn a year"
## on an axis) passes.
const BY_HAND := [
	"%[-+ 0-9.]*[sdf][\\s\\x{a0}]*(bn|Bn|BN)\\b",
	"%[-+ 0-9.]*[sdf][ \\x{a0}][mk]\\b",
	"(€|EUR)\\s*%",
	"\"\\s+(bn|Bn)\"",
]

## A headcount in thousands, not money (PanelKit.pop_text): the one line the walk lets through, in that file only.
const HEADCOUNT := ["panel_kit.gd", "return \"%.0f k\" % (pop / 1_000.0)"]

var _failures: Array[String] = []
var _loader
var _state
var _panel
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


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		1:
			_panel.show()
			_state = GameState.new_game(_loader, "FRA")
			_panel.setup(_state, _loader)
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
"Num.f(a, 1) + \" bn\""]:
		if not _by_hand(bad, rules):
			_fail("the lint misses %s" % bad)
	for good in ["## \"%s bn\" in a comment", "x = 1  # \"%s bn\"", "tr(\"%d months\")", "{\"bn\": bn}",
			"t(\"%s € a job · %s tax point\")", "return \" €/l\"", "t(\"Deficit, bn a year\")", "t(\"%d min\")"]:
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
	for pair in [[1284.4, "1284 bn"], [10.0, "10 bn"], [-12.6, "-13 bn"], [9.4, "9.4 bn"], [-0.4, "-0.4 bn"],
			[0.04, "40 m"], [0.0019, "1.9 m"], [-0.004, "-4.0 m"], [-0.00005, "-50 k"], [0.0000004, "400 €"], [0.0, "0.0 bn"],
			# Neither tier ever prints "10.0".
			[0.00994, "9.9 m"], [0.00995, "10 m"], [0.00996, "10 m"], [9.94, "9.9 bn"], [9.96, "10 bn"]]:
		var got := EffectsStrip.level_text(float(pair[0]))
		if got != String(pair[1]):
			_fail("level_text(%s) reads '%s', not '%s'" % [pair[0], got, pair[1]])


## Two sums close under a billion stay apart where the page asks for two decimals (the register's price range).
func _check_a_finer_grain() -> void:
	for pair in [[0.104, "0.10 bn"], [0.151, "0.15 bn"], [0.04, "40 m"], [0.0, "0.00 bn"]]:
		var got := EffectsStrip.size_text(float(pair[0]), 2)
		if got != String(pair[1]):
			_fail("size_text(%s, 2) reads '%s', not '%s'" % [pair[0], got, pair[1]])


func _words_of(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + " | "
	return out


func _check_billions_on_the_economy_page() -> void:
	var gdp := EffectsStrip.whole_text(float(_state.player().gdp_eur_bn))
	if not gdp.ends_with(" bn"):
		_fail("premise: France's GDP reads '%s'" % gdp)
	var words := _words_of(_panel)
	if not words.contains(gdp + " | "):
		_fail("the Economy page does not print the GDP as '%s': %s" % [gdp, words.left(200)])
	if words.contains("EUR "):
		_fail("the Economy page still writes its own unit: %s" % words.left(300))


func _check_millions_on_an_offer() -> void:
	var said := LeverWords.offer_terms({"currency": "party_money", "amount_eur_m": 40.0})
	if not said.begins_with("40 m "):
		_fail("a 40 m offer reads '%s'" % said)


## The author's bug: a month's balance under 50 m read "0.0 bn".
func _check_millions_on_the_strip() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	ns.deficit_pct_gdp = 0.04 * 12.0 * 100.0 / ns.gdp_eur_bn  # a month's deficit of 40 m
	var reading := StripReadings.read("deficit", state, _loader)
	if String(reading.get("text", "")) != "40 m":
		_fail("a 40 m month reads '%s' on the strip" % reading.get("text", ""))


func _check_small_parts_of_the_books() -> void:
	var box := VBoxContainer.new()
	root.add_child(box)
	FinanceOfWhich.build(box, [{"part": "tariffs", "bn": 0.04}, {"part": "plant rescues", "bn": 0.0000004},
		{"part": "the Union", "bn": -14.52}], "x", {"open_groups": {"x": true}, "toggle": func(_id: String) -> void: pass})
	var words := _words_of(box)
	for figure in ["+40 m", "+400 €", "-14.5 bn"]:
		if not words.contains(figure):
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
	if words.contains("0.0 bn") or not words.contains("| 0 m |"):
		_fail("an empty chest reads: %s" % words)
	box.free()
	if EffectsStrip.millions_text(-0.0019) != "-1.9 m" or EffectsStrip.millions_text(1e-12) != "0 m":
		_fail("millions_text reads '%s' and '%s'" % [EffectsStrip.millions_text(-0.0019), EffectsStrip.millions_text(1e-12)])


## A range with an end at nothing says "up to": never "0.0 bn to 40 m".
func _check_a_price_range_from_nothing() -> void:
	for case in [[0.0, 0.04, "Costs the treasury up to 40 m."], [0.02, 0.04, "Costs the treasury 20 m to 40 m."],
			[-1.0, 2.0, "Costs the treasury -1.0 bn to 2.0 bn."], [-0.04, 0.0, "Raises up to 40 m for the treasury."],
			[-0.04, -0.02, "Raises 20 m to 40 m for the treasury."]]:
		var said := CompanyVerb.treasury_range(float(case[0]), float(case[1]))
		if said != String(case[2]):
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
