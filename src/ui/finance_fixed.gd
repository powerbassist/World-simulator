extends VBoxContainer

## The Books page's FIXED SHEET (the author's pick, 2026-12-15): what the bill's rail (finance_foot.gd) becomes beside the
## list where the workspace is wide enough. One flat sheet, its groups parted by space and a hairline, never a box in a
## box: the deficit and the debt, the balance as two bars, the picked row with its lever, where things stand in two
## years; the changes and the verbs stay the rail's, under it. The list only says which row is picked, so no row moves.
##
## Where the sheet does not fit (a 1080 screen with the inbox open) it hides and the page is as it was: what a row opens
## is under that row, the books are the page's head (books_head.gd), the rail folds to its line.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const Forecast = preload("res://src/ui/budget_forecast.gd")
const FinanceLook = preload("res://src/ui/finance_look.gd")
const FinanceStanding = preload("res://src/ui/finance_standing.gd")

## Widths at text 100. The sheet takes what the list leaves over LIST_ROOM, between LEAST and MOST; it does not fit
## where the list beside the narrowest sheet would keep less than LIST_MIN.
const LEAST := 600.0
const MOST := 775.0
const LIST_ROOM := 1124.0
const LIST_MIN := 900.0
## From this width the page's text is one class up (the author on a 2K screen).
const ROOMY := 700.0
## The picture's own gaps, in a workspace this high and the text one class up; a lower one keeps the close ones. Settled
## when the sheet is fitted and never on a pick, so nothing jumps.
const AIRY_FROM := 1000.0
## A size's next class up.
const UP := {UiTheme.SIZE_MICRO: UiTheme.SIZE_SMALL, UiTheme.SIZE_SMALL: UiTheme.SIZE_BASE, UiTheme.SIZE_BASE: UiTheme.SIZE_LEAD,
	UiTheme.SIZE_LEAD: UiTheme.SIZE_FIGURE, UiTheme.SIZE_TITLE: UiTheme.SIZE_FIGURE, UiTheme.SIZE_FIGURE: UiTheme.SIZE_HERO,
	ControlStyle.SIZE_RATE: 40, ControlStyle.SIZE_DISPLAY: 52}

## The sheet's width, 0 while it does not fit or another tab than Books is shown.
var wide := 0.0
## The list's page, set by it: the sheet is Books' own, the rail's other tabs never have it.
var page: Control
## The page's list: its text is as large as the sheet's.
var list: Control
## What the books hold and where things stand in two years: the pieces the page's head lays in a row.
var standing := FinanceStanding.new()
var _picked := VBoxContainer.new()
var _tail: Control
var _roomy_at := 0.0
var airy := false


func _init() -> void:
	add_theme_constant_override("separation", 12)
	standing.figures.add_theme_constant_override("separation", 56)
	add_child(standing.figures)
	add_child(standing.balance)
	add_child(FinanceLook.rule())
	_picked.name = "Picked"  # i18n: ok a node name, found by tests
	_picked.add_theme_constant_override("separation", 8)
	add_child(_picked)
	standing.ahead.add_theme_constant_override("separation", 8)
	add_child(standing.ahead)
	_tail = FinanceLook.rule()
	add_child(_tail)
	hide()


func _line(parent: Control, text: String, variation: String) -> Label:
	var label := PanelKit.plain_line(parent, text, PanelKit.Tone.PLAIN)
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


func on() -> bool:
	return wide > 0.0


## The text is one class up: the list grows its rows with it.
func roomy() -> bool:
	return _roomy_at > 0.0


## The sheet's width in a workspace `body` wide, 0 where it does not fit beside the list. Read from the workspace, never
## from the page, whose own width follows the answer.
static func width_in(body: float) -> float:
	var scale := UiTheme.text_scale()
	if body - UiTheme.GAP_PANE - LEAST * scale < LIST_MIN * scale:
		return 0.0
	return clampf(body - UiTheme.GAP_PANE - LIST_ROOM * scale, LEAST * scale, MOST * scale)


## Asked each time the rail is placed: the sheet in a workspace `body` wide. `dressed` are the parts whose text follows
## the width, with the list. True when the arrangement or the width changed.
func fit(body: Vector2, dressed: Array) -> bool:
	var want := width_in(body.x) if page != null and page.is_visible_in_tree() else 0.0
	var changed := not is_equal_approx(want, wide)
	wide = want
	visible = on()
	var roomy_at := UiTheme.text_scale() if wide >= ROOMY * UiTheme.text_scale() else 0.0
	if not is_equal_approx(roomy_at, _roomy_at):
		_roomy_at = roomy_at
		var up: Theme = one_class_up() if roomy_at > 0.0 else null
		for part: Control in dressed + ([list] if list != null else []):
			part.theme = up
		changed = true
	var now_airy := roomy() and body.y >= AIRY_FROM * UiTheme.text_scale()
	if changed or now_airy != airy:
		airy = now_airy
		add_theme_constant_override("separation", 22 if airy else (18 if roomy() else 12))
		_picked.add_theme_constant_override("separation", 22 if airy else (14 if roomy() else 8))
		standing.figures.add_theme_constant_override("separation", 64 if airy else 56)
		standing.ahead.add_theme_constant_override("separation", 14 if airy else 8)
		standing.balance.gap = 6.0 if airy else 2.0
		changed = true
	return changed


## The books and the two years, with the draft (finance_standing.gd).
func refresh(ns, book: Dictionary, changes: int, priced: Dictionary, forecast: Forecast, note: String, births: int, moved: Dictionary, amendment: bool) -> void:
	_tail.visible = changes > 0
	standing.refresh(ns, book, changes, priced, forecast, note, births, moved, amendment)


## Shows the picked row, its glyph and name over what it holds; returns the place its rate goes, at the head's right.
func show_picked(glyph: String, hue: Color, name: String, content: Control) -> void:
	clear()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	if glyph != "":
		head.add_child(FinanceLook.glyph(glyph, hue, 24.0 * UiTheme.text_scale()))
	var said := _line(head, name, UiTheme.FIGURE)
	said.name = "PickedName"  # i18n: ok a node name, found by tests
	said.autowrap_mode = TextServer.AUTOWRAP_WORD
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var shown := VBoxContainer.new()
	shown.add_theme_constant_override("separation", 14 if roomy() else 8)
	_picked.add_child(shown)
	shown.add_child(head)
	if content.has_method("take_head"):
		content.take_head(head)
	shown.add_child(content)
	_picked.add_child(FinanceLook.rule())


func clear() -> void:
	for child in _picked.get_children():
		_picked.remove_child(child)
		child.queue_free()


## The theme's type scale one class up and nothing else in it: colours, faces and boxes are still read from the theme
## above, and a size from here first. A pure rule of the width, so no panel sets a size of its own.
static func one_class_up() -> Theme:
	var base := UiTheme.build()
	var out := Theme.new()
	var classes := {}
	for size in UP:
		classes[roundi(size * UiTheme.text_scale())] = roundi(UP[size] * UiTheme.text_scale())
	for type in base.get_font_size_type_list():
		for item in base.get_font_size_list(type):
			var px := base.get_font_size(item, type)
			out.set_font_size(item, type, int(classes.get(px, px)))
	# The plain controls carry no size of their own (the theme's default): named here, since a default would answer for
	# every variation too.
	var plain := {"Label": ["font_size"], "Button": ["font_size"], "LinkButton": ["font_size"], "LineEdit": ["font_size"],  # i18n: ok class names
		"OptionButton": ["font_size"], "RichTextLabel": ["normal_font_size", "bold_font_size"]}  # i18n: ok class names
	for type in plain:
		for item in plain[type]:
			if not base.get_font_size_list(type).has(item):
				out.set_font_size(item, type, int(classes[roundi(UiTheme.SIZE_BASE * UiTheme.text_scale())]))
	for type in base.get_type_list():
		if base.get_type_variation_base(type) != &"":
			out.set_type_variation(type, base.get_type_variation_base(type))
	return out
