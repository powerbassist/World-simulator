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


## Boxes align by their edges, not their baselines: the unit stands up by the difference of the two descents.
func _notification(what: int) -> void:
	if (what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE) and _unit.get_parent() != null \
			and is_inside_tree():
		var lift := _number.get_theme_font("font").get_descent(_number.get_theme_font_size("font_size")) \
			- _unit.get_theme_font("font").get_descent(_unit.get_theme_font_size("font_size"))
		_inset.add_theme_constant_override("margin_bottom", maxi(roundi(lift), 0))
