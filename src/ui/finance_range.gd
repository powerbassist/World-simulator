extends Control

## Where a measure may stand in two years: a band on a track, a white tick where it stands today.

const FinanceLook = preload("res://src/ui/finance_look.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

const H := 6.0

var _low := NAN
var _high := NAN
var _today := NAN


func _init() -> void:
	custom_minimum_size = Vector2(90.0, 16.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_PASS


func setup(low: float, high: float, today: float) -> void:
	_low = low
	_high = high
	_today = today
	queue_redraw()


func x_of(value: float) -> float:
	var low := minf(_low, _today)
	var high := maxf(_high, _today)
	var room := maxf(high - low, 0.001) * 0.35
	return inverse_lerp(low - room, high + room, value) * size.x


func _draw() -> void:
	var mid := size.y * 0.5
	_bar(Rect2(0.0, mid - H * 0.5, size.x, H), Color(1, 1, 1, 0.07))
	if is_nan(_low):
		return
	_bar(Rect2(x_of(_low), mid - H * 0.5, maxf(x_of(_high) - x_of(_low), 2.0), H), FinanceLook.SPENDING)
	draw_rect(Rect2(x_of(_today) - 1.0, 0.0, 2.0, size.y), UiTheme.TEXT)


func _bar(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(3)
	draw_style_box(box, rect)
