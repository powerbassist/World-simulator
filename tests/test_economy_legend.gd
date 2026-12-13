extends SceneTree

## Headless test: godot --headless --script res://tests/test_economy_legend.gd
## Non-zero exit on any failure.
##
## V5.3-0 gate G3, the author: "des chiffres ne correspondent pas, solde budgetaire
## different entre la barre du haut et celui du panneau économie ... cest confus
## car il n'y a pas de legende". The top bar's BUDGET BALANCE (-0,99 %) and the
## panel header (-0,09 %) were never the same figure: the header was GROWTH, with
## no caption. And the panel's own balance said "deficit" over a signed balance,
## at one decimal against the bar's two, so even the right figure read different.
##
## Pinned: every figure on the page carries its caption, and the panel's balance prints exactly the top bar's text
## under the bar's own name. R1 of the Economy spec: growth is no tile now, it is the title of its chart sheet, in the
## strip's own text.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const EconomyPanel = preload("res://src/ui/economy_panel.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const FigurePlate = preload("res://src/ui/figure_plate.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const ChartLine = preload("res://src/ui/chart_line.gd")

var _failures: Array[String] = []
var _panel
var _state
var _loader
var _frame := 0


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	_state = GameState.new_game(_loader, "FRA")
	var ns = _state.player()
	# Off the start values, so a growth and a balance cannot coincide by rounding.
	ns.growth_annual_pct = -0.09
	ns.deficit_pct_gdp = 0.987
	ns.inflation_pct += 0.4  # a drift, so the row has a note to place
	_panel = EconomyPanel.new()
	root.add_child(_panel)
	# The width of the page at the smaller interface size: a wrap measured in a narrower one is no wrap a player sees.
	_panel.size = Vector2(1400.0, 900.0)
	_panel.setup(_state, _loader)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_panel._refresh()
		_run()
		# The figures' captions in French, at the largest text size (100 %): laid out
		# a frame later, each must still read on one line (an autowrapping
		# caption in an unsized row can wrap word by word).
		Strings.set_language("fr")
		_panel._refresh()
	elif _frame == 4:
		# Every label of the sheets of rows stays on one line but a sentence: a note under a row, a line of prose (the
		# growth sheet's lead lies outside the rows and wraps by design).
		for child in _labels(_panel._rows):
			if not child.text.ends_with(".") and child.get_line_count() > 1:
				_fail("'%s' wraps to %d lines in French" % [child.text, child.get_line_count()])
		Strings.set_language("en")
		_finish()
	return false


func _run() -> void:
	var ns = _state.player()
	var growth := StripReadings.growth_text(ns)
	# F3 (Design's fix list on #577): no figure in a chart's title; today's growth stands on the chart's dot, in the strip's text.
	if _panel.find_children("*", "Control", true, false).filter(
			func(c: Node) -> bool: return c.get_script() == ChartLine and not c.is_queued_for_deletion() and c._dot == growth).is_empty():
		_fail("no chart prints the strip's growth '%s' on its dot" % growth)
	# H1 (the author's pick, over R1's F7): the deficit is the page's one head figure, on its plate, at figure size.
	var head_sizes := [UiTheme.FIGURE, UiTheme.FIGURE_ALERT, UiTheme.FIGURE_GOOD]
	var big := _labels(_panel).filter(func(l: Label) -> bool: return head_sizes.has(String(l.theme_type_variation)))
	if big.size() != 1:
		_fail("the page draws %d figures at figure size, not its one head" % big.size())
	# F8: a short drift note stands on its row's own line.
	var inflation := _labels(_panel).filter(func(l: Label) -> bool: return l.text == "Inflation")
	if inflation.is_empty() or inflation[0].get_parent().get_parent().get_child_count() != 1:
		_fail("Inflation is not one line")

	# One reading for both (the B10 pin, restored at #418 pass 2): the figure and its word.
	var money: Dictionary = StripReadings.read("deficit", _state, _loader)
	var bar: String = String(money["text"])
	var balance: Control = _figure_of(bar)
	if balance == null:
		_fail("the panel's budget balance does not print the top bar's '%s'" % bar)
	else:
		# The plate's name over the figure, and the share of GDP beside it.
		var said := _labels(_plate_of(balance)).map(func(l: Label) -> String: return l.text)
		if not said.has(String(money["caption"]).to_upper()) or not said.any(func(t: String) -> bool: return t.ends_with("% of GDP")):
			_fail("the panel's balance is named %s, not the top bar's '%s' and its share of GDP" % [said, money["caption"]])

	# No headline figure left bare: every LEAD or FIGURE label holding a digit sits
	# in a box with a caption.
	for label in _labels(_panel):
		# A sentence (the growth sheet's lead) is its own caption.
		if label.theme_type_variation in [UiTheme.FIGURE, UiTheme.LEAD] and _has_digit(label.text) and not label.text.ends_with("."):
			var box: Node = label.get_parent()
			if box.get_script() == FigureUnit:
				box = _plate_of(box).find_children("*", "HBoxContainer", true, false)[0]  # the plate's name line
			if _caption(box).is_empty():
				_fail("the headline figure '%s' has no caption" % label.text)


## The figure-and-unit piece that prints `value` whole (figure_unit.gd), or null.
func _figure_of(value: String) -> Control:
	for piece in _panel.find_children("*", "HBoxContainer", true, false):
		if piece.get_script() == FigureUnit and not piece.is_queued_for_deletion() and piece.get_meta("shown") == value:
			return piece
	return null


func _plate_of(node: Node) -> Node:
	while node != null and node.get_script() != FigurePlate:
		node = node.get_parent()
	return node


## A figure's caption: under it (PanelKit.figure) or over it in small capitals (a tile).
func _caption(box) -> String:
	if box == null:
		return ""
	for child in box.get_children():
		if child is Label and child.theme_type_variation in [UiTheme.FIGURE_LABEL, UiTheme.MICRO]:
			return String(child.text)
	return ""


func _labels(node: Node) -> Array:
	var out: Array = []
	if node is Label and not node.is_queued_for_deletion():
		out.append(node)
	for child in node.get_children():
		out.append_array(_labels(child))
	return out


func _has_digit(text: String) -> bool:
	for c in text:
		if c >= "0" and c <= "9":
			return true
	return false


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: " + message)


func _finish() -> void:
	for f in _failures:
		print("FAIL: " + f)
	print("test_economy_legend: %d failures" % _failures.size())
	quit(1 if not _failures.is_empty() else 0)
