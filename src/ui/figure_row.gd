extends Container

## A list line with a slot for the figure's reference (H1, look B): the name at the left, the figure and its door at the
## right, and between them a few reference words and a trace (a sparkline, a gauge). The trace gives way first; then the
## words drop under the name. Neither counts in the line's minimum width, so a reference never widens a sheet.

const SEP := 8.0

var _name: Label
var _words: Label
var _trace: Control
var _figure: Control
var _door: Control
## The words are on a second line.
var _under := false


## `words` and `trace` may be null, `door` too (a sheet with no door column). A part already built on this line stays.
func setup(label: Label, words: Label, trace: Control, figure: Control, door: Control) -> void:
	_name = label
	_words = words
	_trace = trace
	_figure = figure
	_door = door
	for part in [label, words, trace, figure, door]:
		if part != null and part.get_parent() == null:
			add_child(part)


## A trace built on this line after setup() (ChartKit.spark and PanelKit.meter add their own child).
func set_trace(trace: Control) -> void:
	_trace = trace
	queue_sort()


func _get_minimum_size() -> Vector2:
	if _figure == null:
		return Vector2.ZERO
	var fixed := _wide(_figure) + (SEP + _wide(_door) if _door != null else 0.0)
	var line := _line_height()
	if _under:
		line += _words.get_combined_minimum_size().y
	return Vector2(fixed, line)


func _line_height() -> float:
	var high := 0.0
	for part in [_name, _words if not _under else null, _figure, _door]:
		if part != null:
			high = maxf(high, part.get_combined_minimum_size().y)
	return high


static func _wide(part: Control) -> float:
	return part.get_combined_minimum_size().x


## The name's width on one line.
func _name_width() -> float:
	return ceilf(_name.get_theme_font("font").get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		_name.get_theme_font_size("font_size")).x)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _figure != null:
		_lay_out()


func _lay_out() -> void:
	var right := size.x
	if _door != null:
		right -= _wide(_door)
		_place(_door, right, _wide(_door))
		right -= SEP
	right -= _wide(_figure)
	_place(_figure, right, _wide(_figure))
	right -= SEP
	var spare := right - _name_width()
	var under := _words != null and spare < SEP + _wide(_words)
	if _trace != null:
		var held := SEP + _wide(_words) if _words != null and not under else 0.0
		_trace.visible = spare - held >= SEP + _wide(_trace)
		if _trace.visible:
			right -= _wide(_trace)
			var high := _trace.get_combined_minimum_size().y
			fit_child_in_rect(_trace, Rect2(right, roundf((_line_height() - high) / 2.0), _wide(_trace), high))
			right -= SEP
	if _words != null and not under:
		right -= _wide(_words)
		_place(_words, right, _wide(_words))
		right -= SEP
	_place(_name, 0.0, maxf(right, 0.0))  # a sheet narrower than the figure and its door
	if under:
		var high := _words.get_combined_minimum_size().y
		fit_child_in_rect(_words, Rect2(0.0, _line_height() if _under else size.y - high, _wide(_words), high))
	if under != _under:
		_under = under
		update_minimum_size()
		queue_sort()


## A text on the first line: its foot level with the figure's and the name's, the whole centred against a taller door.
func _place(part: Control, x: float, width: float) -> void:
	var high := part.get_combined_minimum_size().y
	var body := maxf(_name.get_combined_minimum_size().y, _figure.get_combined_minimum_size().y)
	var y := roundf((_line_height() + body) / 2.0) - high
	if part == _door:
		y = roundf((_line_height() - high) / 2.0)
	fit_child_in_rect(part, Rect2(x, y, width, high))
