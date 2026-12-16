extends "res://src/ui/fine_slider.gd"

## The picked row's lever in the Finances sheet: a track filled in the row's hue, a white knob, and a tick where the rate
## stands today once the draft moved it. The drag is fine_slider.gd's and the keys the engine's; only the look is here.

const UiTheme = preload("res://src/ui/ui_theme.gd")

const TRACK_H := 7.0
const KNOB_R := 11.0

var hue := Color.WHITE
var live := NAN


func _init() -> void:
	theme_type_variation = UiTheme.LEVER
	scrollable = false  # the wheel scrolls the sheet, never the rate
	custom_minimum_size = Vector2(150.0, 2.0 * KNOB_R + 4.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_changed.connect(queue_redraw.unbind(1))


func x_of(rate: float) -> float:
	return KNOB_R + clampf(inverse_lerp(min_value, max_value, rate), 0.0, 1.0) * (size.x - 2.0 * KNOB_R)


func _draw() -> void:
	var mid := size.y * 0.5
	var at := x_of(value)
	_bar(Rect2(0.0, mid - TRACK_H * 0.5, size.x, TRACK_H), Color(1, 1, 1, 0.1))
	_bar(Rect2(0.0, mid - TRACK_H * 0.5, at, TRACK_H), hue)
	if not is_nan(live) and absf(x_of(live) - at) > 1.0:
		draw_rect(Rect2(x_of(live) - 1.0, mid - 9.0, 2.0, 18.0), Color(1, 1, 1, 0.5))
	if has_focus():
		draw_circle(Vector2(at, mid), KNOB_R + 2.0, UiTheme.accent(), true, -1.0, true)
	draw_circle(Vector2(at, mid), KNOB_R, UiTheme.TEXT, true, -1.0, true)


func _bar(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(TRACK_H * 0.5))
	draw_style_box(box, rect)
