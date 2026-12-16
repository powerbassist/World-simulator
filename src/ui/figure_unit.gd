extends HBoxContainer

## A figure with its unit (H1, "L'habit du chiffre"): the figure in tabular bold, its unit a class down in the caption
## tone, a minus as the true sign. It takes the whole shown text ("12.7 bn €", "3 of 100") and cuts it at the figure, so
## the words around it keep the language's own order and spacing, no-break spaces included.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")

## A sign (never the hyphen of "FRA-3"), then digits with the separators that stand between digits (never a trailing
## one): Num and money_text group with a comma or a no-break space, never a plain one.
const FIGURE := "(?:(?<![\\w])[+\\-\u2212])?\\d(?:[\\d.,\u00a0\u202f]*\\d)?"

## [what stands before the figure, the figure, what stands after]; a text with no digit is all figure ("—").
## shortcut: one figure a text; a range ("6.99 to 7.92%") cuts after its first number. Split both ends when a range takes this piece.
static func split(text: String) -> Array:
	var found := RegEx.create_from_string(FIGURE).search(text)  # per call: a handful a page, and no static to reset on a load
	if found == null:
		return ["", text, ""]
	return [text.left(found.get_start()), found.get_string(), text.substr(found.get_end())]


var _number: Label
## Both null for a bare figure: built only when a unit follows, so a rebuilt page leaks none.
var _unit: Label
var _inset: MarginContainer


## `big` is a head figure (FIGURE); otherwise a row's. `variation` names another class for the figure (a page's DISPLAY).
func setup(text: String, big := false, variation := "") -> void:
	var parts := split(text)
	add_theme_constant_override("separation", 0)
	if parts[0] != "":
		var before := Label.new()
		before.theme_type_variation = UiTheme.CAPTION
		before.text = String(parts[0])
		before.size_flags_vertical = Control.SIZE_SHRINK_END
		add_child(before)
	_number = Label.new()
	_number.theme_type_variation = variation if variation != "" else (UiTheme.FIGURE if big else ControlStyle.STRONG)
	_number.text = String(parts[1]).replace("-", "\u2212")
	_number.size_flags_vertical = Control.SIZE_SHRINK_END
	add_child(_number)
	if parts[2] != "":
		_unit = Label.new()
		_inset = MarginContainer.new()
		_unit.theme_type_variation = UiTheme.CAPTION
		_unit.text = String(parts[2])
		_inset.size_flags_vertical = Control.SIZE_SHRINK_END
		if variation != "":  # a display figure stands clear of its unit
			_inset.add_theme_constant_override("margin_left", 6)
		_inset.add_child(_unit)
		add_child(_inset)
	set_meta("shown", text)  # the caller's own text, its hyphen minus included, for a reader that compares


## Boxes align by their edges, not their baselines: the unit stands up by what the figure's line holds under its
## baseline over the unit's. Read at layout, when both labels have their theme.
func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _unit != null:
		var lift := maxi(roundi(_under_baseline(_number) - _under_baseline(_unit)), 0)
		if not _inset.has_theme_constant_override("margin_bottom") or _inset.get_theme_constant("margin_bottom") != lift:
			_inset.add_theme_constant_override("margin_bottom", lift)


static func _under_baseline(label: Label) -> float:
	return label.get_combined_minimum_size().y - label.get_theme_font("font").get_ascent(label.get_theme_font_size("font_size"))
