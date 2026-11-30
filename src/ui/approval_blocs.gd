extends RefCounted

## The six bloc tiles: share of voters, the bloc's poll, its change over six months
## (toned only past two polls' margins) and, under it, what pulls that bloc today by
## family: one row a family in the legend's order, its swatch and figure. The family's
## name is on the row's hover and its accessible name; six tiles repeating five names
## were most of the screen's words.

const ApprovalRecord = preload("res://src/ui/approval_record.gd")
const ApprovalList = preload("res://src/ui/approval_list.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Labels = preload("res://src/ui/labels.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")


## `tiles` are ApprovalRecord.blocs(), `looks` its family_looks().
static func build(parent: Control, tiles: Array, looks: Dictionary) -> void:
	var box := PanelKit.section(parent, Strings.t("Approval by bloc"))
	var pulling := tiles.any(func(tile: Dictionary) -> bool: return not tile["families"].is_empty())
	PanelKit.plain_line(box, (Strings.t("Voter share · %d-month change · pulls now") if pulling
		else Strings.t("Voter share · %d-month change")) % ApprovalRecord.BLOC_MONTHS)
	var grid := GridContainer.new()
	grid.columns = tiles.size()
	grid.add_theme_constant_override("h_separation", 10)
	box.add_child(grid)
	for tile in tiles:
		_bloc(grid, tile, looks)


static func _bloc(grid: GridContainer, tile: Dictionary, looks: Dictionary) -> void:
	var plate := PanelKit.padded_tile()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(plate)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	PanelKit.tile_body(plate).add_child(column)
	_label(column, ("%s · %.0f%%" % [Labels.bloc(tile["id"]), tile["share"] * 100.0]).to_upper(), UiTheme.MICRO, true)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	_label(head, "%.0f%%" % tile["now"], UiTheme.LEAD)
	var change := _label(head, change_text(tile), [UiTheme.CAPTION, UiTheme.GOOD_SMALL, UiTheme.BAD_SMALL][[0, 1, -1].find(tile["tone"])])
	change.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if is_nan(tile["change"]):
		change.tooltip_text = Strings.t("No poll %d months back to compare with.") % ApprovalRecord.BLOC_MONTHS
		change.mouse_filter = Control.MOUSE_FILTER_STOP
	for family in tile["families"]:
		var look: Dictionary = looks.get(family[0], {})
		var name := String(look.get("shown", family[0]))
		var figure: Array = ApprovalRecord.toned(family[1])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.tooltip_text = name  # i18n: row-ok worded by family_looks()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.accessibility_name = "%s %s" % [name, figure[0]]  # i18n: ok both already worded
		column.add_child(row)
		row.add_child(ApprovalList.swatch(look.get("color", UiTheme.TEXT_DIM)))
		_label(row, figure[0], figure[1])


## "+0.5" inside the margins, "▲ +6.4" past them, a dash with nothing to compare.
static func change_text(tile: Dictionary) -> String:
	if is_nan(tile["change"]):
		return "—"
	if tile["tone"] != 0:
		return ApprovalRecord.glyph(tile["tone"] > 0) + " " + Num.fs(tile["change"], 1).replace("-", "−")
	return Num.f(0.0, 1) if tile["change"] == 0.0 else Num.fs(tile["change"], 1).replace("-", "−")


static func _label(parent: Control, words: String, variation: String, wraps := false) -> Label:
	var label := Label.new()
	label.text = words  # i18n: row-ok the caller passes shown text
	label.theme_type_variation = variation
	if wraps:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
	parent.add_child(label)
	return label
