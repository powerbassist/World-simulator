extends VBoxContainer

## The Books page's FIXED SHEET (direction B, the author's pick, 2026-12-15): what the bill's rail (finance_foot.gd)
## becomes beside the list where the workspace is wide enough. It holds, from the top, the picked line or tax with its
## lever (the same finance_editor.gd a row opened before), the deficit and the debt, the balance, and the two-year
## forecast; the bill stays under them. The list only says which row is picked, so no row ever moves.
##
## This node is the top part; `ahead` is the forecast's place, which the rail puts under its balance chart. Where the
## sheet does not fit (a 1080 screen with the inbox open) both hide and the page is as it was: the editor in the row,
## the rail folded to its line.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const FinanceRows = preload("res://src/ui/finance_rows.gd")
const FinanceDraft = preload("res://src/ui/finance_draft.gd")

## Widths at text 100. The sheet takes what the list leaves over LIST_ROOM, between LEAST and MOST; it does not fit
## where the list beside the narrowest sheet would keep less than LIST_MIN (its one table, read whole).
const LEAST := 640.0  # what a spending line's sectors need: a row picked never widens the sheet, or the list would shift
const MOST := 775.0
const LIST_ROOM := 1124.0
const LIST_MIN := 900.0
## From this width the sheet's text is one class up (the author on a 2K screen).
const ROOMY := 700.0
## A size's next class up.
const UP := {UiTheme.SIZE_MICRO: UiTheme.SIZE_SMALL, UiTheme.SIZE_SMALL: UiTheme.SIZE_BASE, UiTheme.SIZE_BASE: UiTheme.SIZE_LEAD,
	UiTheme.SIZE_LEAD: UiTheme.SIZE_FIGURE, UiTheme.SIZE_TITLE: UiTheme.SIZE_FIGURE, UiTheme.SIZE_FIGURE: UiTheme.SIZE_HERO}

## The sheet's width, 0 while it does not fit or another tab than Books is shown.
var wide := 0.0
## The list's page, set by it: the sheet is Books' own, the rail's other tabs never have it.
var page: Control
var books := VBoxContainer.new()
var ahead := VBoxContainer.new()
var _tile: PanelContainer
var _name: Label
var _family: Label
var _host: VBoxContainer
var _roomy_at := 0.0


func _init() -> void:
	add_theme_constant_override("separation", 10)
	_tile = PanelKit.padded_tile()
	add_child(_tile)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	PanelKit.tile_body(_tile).add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	body.add_child(head)
	_name = PanelKit.plain_line(head, "", PanelKit.Tone.PLAIN)
	_name.theme_type_variation = UiTheme.LEAD
	_name.name = "PickedName"  # i18n: ok a node name, found by tests
	_family = PanelKit.plain_line(head, "", PanelKit.Tone.DIM)
	for label in [_name, _family]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.size_flags_vertical = Control.SIZE_SHRINK_END
	_host = VBoxContainer.new()
	body.add_child(_host)
	add_child(books)
	_tile.hide()
	hide()
	ahead.hide()


func on() -> bool:
	return wide > 0.0


## The sheet's width in a workspace `body` wide, 0 where it does not fit beside the list. Read from the workspace, never
## from the page, whose own width follows the answer.
static func width_in(body: float) -> float:
	var scale := UiTheme.text_scale()
	if body - UiTheme.GAP_PANE - LEAST * scale < LIST_MIN * scale:
		return 0.0
	return clampf(body - UiTheme.GAP_PANE - LIST_ROOM * scale, LEAST * scale, MOST * scale)


## Asked each time the rail is placed: the sheet in a workspace `body` wide. `dressed` is the part of the rail whose
## text follows the width. True when the arrangement or the width changed.
func fit(body: float, dressed: Control) -> bool:
	var want := width_in(body) if page != null and page.is_visible_in_tree() else 0.0
	var changed := not is_equal_approx(want, wide)
	wide = want
	visible = on()
	ahead.visible = on()
	var roomy_at := UiTheme.text_scale() if wide >= ROOMY * UiTheme.text_scale() else 0.0
	if not is_equal_approx(roomy_at, _roomy_at):
		_roomy_at = roomy_at
		dressed.theme = one_class_up() if roomy_at > 0.0 else null
		changed = true
	return changed


## Shows the picked row: its name and family over its lever. `editor` is the row's own (finance_editor.gd).
func show_picked(ns, channel: String, key: String, editor: Control) -> void:
	clear()
	var tax := channel == FinanceDraft.TAX
	_name.text = Strings.row_name("taxes", ns.tax_library[key]) if tax else Labels.portfolio(key)
	_family.text = FinanceRows.group_name(String(ns.tax_library[key]["group"])) if tax else Strings.t("Spending")
	_host.add_child(editor)
	_tile.show()


func clear() -> void:
	for child in _host.get_children():
		_host.remove_child(child)
		child.queue_free()
	_tile.hide()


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
