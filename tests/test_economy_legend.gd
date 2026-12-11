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
	var titled := _labels(_panel).filter(func(l: Label) -> bool: return l.text.contains(growth) and l.text.begins_with(Strings.t("Growth, a year").to_upper()))
	if titled.is_empty():
		_fail("no sheet is titled with the strip's growth '%s'" % growth)

	# One reading for both (the B10 pin, restored at #418 pass 2): the figure and its word.
	var money: Dictionary = StripReadings.read("deficit", _state, _loader)
	var bar: String = String(money["text"])
	var balance_box = _figure_box(bar)
	if balance_box == null:
		_fail("the panel's budget balance does not print the top bar's '%s'" % bar)
	elif not _caption(balance_box).to_lower().begins_with(String(money["caption"]).to_lower()) or not _caption(balance_box).ends_with("% of GDP"):
		_fail("the panel's balance is captioned '%s', not the top bar's '%s'" % [_caption(balance_box), money["caption"]])

	# No headline figure left bare: every LEAD or FIGURE label holding a digit sits
	# in a box with a caption.
	for label in _labels(_panel):
		# A sentence (the growth sheet's lead) is its own caption.
		if label.theme_type_variation in [UiTheme.FIGURE, UiTheme.LEAD] and _has_digit(label.text) and not label.text.ends_with("."):
			if _caption(label.get_parent()).is_empty():
				_fail("the headline figure '%s' has no caption" % label.text)


func _figure_box(value: String):
	for label in _labels(_panel):
		if label.text == value and label.theme_type_variation == UiTheme.FIGURE:
			return label.get_parent()
	return null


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
