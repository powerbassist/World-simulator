extends HBoxContainer

## A figure with its unit (H1, "L'habit du chiffre"): the figure in tabular bold, its unit a class down in the caption
## tone, a minus as the true sign. It takes the whole shown text ("12.7 bn €", "3 of 100") and cuts it at the figure, so
## the words around it keep the language's own order and spacing, no-break spaces included.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")

## A sign, then digits with the separators that stand between digits (never a trailing one).
const FIGURE := "[+\\-\u2212]?\\d(?:[\\d.,\u00a0\u202f]*\\d)?"

static var _figure: RegEx


## [what stands before the figure, the figure, what stands after]; a text with no digit is all figure ("—").
## shortcut: one figure a text; a range ("6.99 to 7.92%") cuts after its first number. Split both ends when a range takes this piece.
static func split(text: String) -> Array:
	if _figure == null:
		_figure = RegEx.create_from_string(FIGURE)
	var found := _figure.search(text)
	if found == null:
		return ["", text, ""]
	return [text.left(found.get_start()), found.get_string(), text.substr(found.get_end())]


var _number := Label.new()
var _unit := Label.new()
var _inset := MarginContainer.new()


## `big` is a head figure (FIGURE); otherwise a row's.
func setup(text: String, big := false) -> void:
	var parts := split(text)
	add_theme_constant_override("separation", 0)
	if parts[0] != "":
		var before := Label.new()
		before.theme_type_variation = UiTheme.CAPTION
		before.text = String(parts[0])
		before.size_flags_vertical = Control.SIZE_SHRINK_END
		add_child(before)
	_number.theme_type_variation = UiTheme.FIGURE if big else ControlStyle.STRONG
	_number.text = String(parts[1]).replace("-", "\u2212")
	_number.size_flags_vertical = Control.SIZE_SHRINK_END
	add_child(_number)
	if parts[2] != "":
		_unit.theme_type_variation = UiTheme.CAPTION
		_unit.text = String(parts[2])
		_inset.size_flags_vertical = Control.SIZE_SHRINK_END
		_inset.add_child(_unit)
		add_child(_inset)
	set_meta("shown", "%s%s%s" % [parts[0], _number.text, parts[2]])


## Boxes align by their edges, not their baselines: the unit stands up by what the figure's line holds under its
## baseline over the unit's. Read at layout, when both labels have their theme.
func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _unit.get_parent() != null:
		var lift := maxi(roundi(_under_baseline(_number) - _under_baseline(_unit)), 0)
		if not _inset.has_theme_constant_override("margin_bottom") or _inset.get_theme_constant("margin_bottom") != lift:
			_inset.add_theme_constant_override("margin_bottom", lift)


static func _under_baseline(label: Label) -> float:
	return label.get_combined_minimum_size().y - label.get_theme_font("font").get_ascent(label.get_theme_font_size("font_size"))
