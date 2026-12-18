extends RefCounted

## What one answer does to each voter group (the author's pick B for event choices): the six
## groups in the sim's order with their share of voters, a bar from a centre line on one scale
## every choice of every event shares, the signed points, and the weighted total under them.
## The figures are EventPoints.of()'s, never worked out here.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Strings = preload("res://src/ui/strings.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const ChartDiverge = preload("res://src/ui/chart_diverge.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")

## The bar's half width in points, the same on every chart so two events compare (the largest
## effect in data/events is 4.9). A longer one stops at the end; its figure still says it.
const SPAN := 5.0
## Under this a move prints as 0.0 and draws no bar.
const ZERO := 0.05


static func build(parent: Control, effect: Dictionary) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.set_meta("event_chart", true)
	parent.add_child(box)
	PanelKit.heading(box, Strings.t("What each group thinks of you"))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	_cell(grid, Strings.t("Group"), UiTheme.CAPTION)
	_cell(grid, Strings.t("voters"), UiTheme.CAPTION, true)
	_axis(grid)
	_cell(grid, Strings.t("pt"), UiTheme.CAPTION, true)
	for bloc in OpinionK.BLOC_KEYS:
		var points := _shown(float((effect["blocs"] as Dictionary).get(bloc, 0.0)))
		_cell(grid, Labels.bloc(bloc), &"")
		_cell(grid, "%d %%" % roundi(100.0 * float(OpinionK.BLOC_SIZE[bloc])), UiTheme.CAPTION, true)
		var bar := ChartDiverge.new()
		bar.setup(points, SPAN)
		bar.custom_minimum_size.x = 40.0
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(bar)
		_cell(grid, signed(points), &"", true)
	box.add_child(HSeparator.new())
	var total := _shown(float(effect["total"]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var name := _cell(row, Strings.t("All voters, weighted"), &"")
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cell(row, Strings.t("%s pt") % signed(total),
		UiTheme.GOOD_TEXT if total > 0.0 else (UiTheme.BAD_TEXT if total < 0.0 else &""), true)


## "+1.5", "-1.1", "0.0": one decimal, the sign only where something moved.
static func signed(points: float) -> String:
	var v := _shown(points)
	return Num.f(0.0, 1) if v == 0.0 else Num.fs(v, 1)


static func _shown(points: float) -> float:
	return 0.0 if absf(points) < ZERO else points


static func _cell(parent: Control, text: String, variation: StringName, right := false) -> Label:
	var label := Label.new()
	label.text = text  # i18n: row-ok the callers pass shown text
	label.theme_type_variation = variation
	if right:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(label)
	return label


## The bar column's head: the scale's two ends and its zero, over the bars they measure.
static func _axis(grid: Control) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(row)
	var ends := [Num.fs(-SPAN, 0), Num.f(0.0, 0), Num.fs(SPAN, 0)]
	for i in ends.size():
		var tick := _cell(row, ends[i], UiTheme.CAPTION)
		tick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tick.horizontal_alignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][i]
