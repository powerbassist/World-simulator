extends PanelContainer

## The sheet the Finances list scrolls in: spending over revenue, one column of rows (finance_list.gd).

const GapBars = preload("res://src/ui/gap_bars.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

## The width a page in columns stops at, times the text size (the parent's ruling, gate-2k.md note 3; sector_panel.gd).
const CEILING := 1880.0
const ROW_GAP := 4

var scroll := ScrollContainer.new()
var spending := VBoxContainer.new()
var revenue := VBoxContainer.new()


func _init() -> void:
	theme_type_variation = UiTheme.PLATE
	var inset := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inset.add_theme_constant_override(side, 16 if side.ends_with("t") else 6)
	add_child(inset)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_meta(GapBars.FOLLOWS, true)
	inset.add_child(scroll)
	var books := VBoxContainer.new()
	books.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	books.add_theme_constant_override("separation", 0)
	scroll.add_child(books)
	# Spending first: the lines are what a budget sets; revenue after them. The reading and focus order in both.
	for box in [spending, revenue]:
		box.add_theme_constant_override("separation", ROW_GAP)
		books.add_child(box)
