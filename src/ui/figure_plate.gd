extends PanelContainer

## A head figure's plate (H1, look C): its name and aside on top, the figure with its unit and a pill for what moved,
## the curve filled behind. For the one to three figures that head a sheet; a list figure is figure_row.gd's.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const FigureUnit = preload("res://src/ui/figure_unit.gd")
const FigureFill = preload("res://src/ui/figure_fill.gd")

## The curve's ground at the plate's right foot.
const CURVE := Vector2(112.0, 26.0)

var _box: VBoxContainer


## A part under the figure's line, full width: a chart too big for the plate's foot.
func add_below(part: Control) -> void:
	_box.add_child(part)


## `pill` is {} or {text, variation}; `values` under two points draws no curve.
func setup(caption: String, aside: String, figure: String, pill: Dictionary, values: PackedFloat64Array, opts := {}) -> void:
	theme_type_variation = UiTheme.TILE_PANEL
	if values.size() > 1:
		var curve := FigureFill.new()
		var spec := opts.duplicate()
		spec["spark"] = true
		curve.setup([{"label": "", "values": values}], [], spec)
		curve.custom_minimum_size = CURVE
		curve.mouse_filter = Control.MOUSE_FILTER_IGNORE
		curve.size_flags_horizontal = Control.SIZE_SHRINK_END
		curve.size_flags_vertical = Control.SIZE_SHRINK_END
		add_child(curve)
	var inset := MarginContainer.new()  # not a tile: a head plate pads slimmer than a kit tile, to hold the sheet's height
	for side in ["margin_left", "margin_right"]:
		inset.add_theme_constant_override(side, 8)
	for side in ["margin_top", "margin_bottom"]:
		inset.add_theme_constant_override(side, 4)
	add_child(inset)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	inset.add_child(box)
	_box = box
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	var title := PanelKit.heading(head, caption)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PanelKit.plain_line(head, aside).autowrap_mode = TextServer.AUTOWRAP_OFF
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var unit := FigureUnit.new()
	unit.setup(figure, true)
	line.add_child(unit)
	if not pill.is_empty():
		var chip := PanelKit.chip(line, String(pill["text"]), String(pill["variation"]))  # i18n: row-ok already shown text
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# A pill is one line; a wrapping label would have no width of its own here.
		(chip.find_children("*", "Label", true, false)[0] as Label).autowrap_mode = TextServer.AUTOWRAP_OFF  # i18n: ok a class name
