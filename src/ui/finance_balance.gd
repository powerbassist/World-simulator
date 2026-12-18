extends Control

## The balance as two bars on one scale: what the state spends over what it takes in, each part in its row's hue, and
## what it borrows hatched after the revenue (what it keeps, after the spending). A part's name and money are its hover:
## a family's total is said here and nowhere in the list.

const UiTheme = preload("res://src/ui/ui_theme.gd")

const H := 15.0
const GAP := 1.5

## [[{bn, color, tip}], [..]]: spending, then revenue; a part with `gap` true is hatched.
var bars := [[], []]
var labels := ["", ""]
## What stands between the two bars' lines.
var gap := 2.0


func show_parts(spending: Array, revenue: Array, names: Array) -> void:
	bars = [spending, revenue]
	labels = names
	custom_minimum_size.y = 2.0 * _row_h()
	queue_redraw()


func _row_h() -> float:
	return roundf(maxf(H, float(get_theme_font_size("font_size", UiTheme.CAPTION)) * 1.5)) + gap


func _label_w() -> float:
	var font := get_theme_default_font()
	var px := get_theme_font_size("font_size", UiTheme.CAPTION)
	var most := 0.0
	for label in labels:
		most = maxf(most, font.get_string_size(String(label), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return most + 14.0


## [[rect, part]] of bar `row`, left to right: what _draw paints and the hover reads.
func parts(row: int) -> Array:
	var most := 0.0
	for bar: Array in bars:
		most = maxf(most, bar.reduce(func(sum: float, part) -> float: return sum + float(part["bn"]), 0.0))
	var from := _label_w()
	var k := maxf(size.x - from, 1.0) / maxf(most, 0.001)
	var out := []
	var top := row * _row_h() + (_row_h() - H) * 0.5
	for part in bars[row]:
		var wide := float(part["bn"]) * k
		out.append([Rect2(from, top, maxf(wide - GAP, 0.5), H), part])
		from += wide
	return out


func _draw() -> void:
	var font := get_theme_default_font()
	var px := get_theme_font_size("font_size", UiTheme.CAPTION)
	for row in 2:
		var mid := (row + 0.5) * _row_h()
		draw_string(font, Vector2(0.0, mid + (font.get_ascent(px) - font.get_descent(px)) * 0.5), String(labels[row]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.TEXT_DIM)
		for pair in parts(row):
			var rect: Rect2 = pair[0]
			if not bool(pair[1].get("gap", false)):
				draw_rect(rect, pair[1]["color"])
				continue
			draw_rect(rect, Color(1, 1, 1, 0.08))
			var x := rect.position.x
			while x < rect.end.x:
				var run := minf(rect.size.y, rect.end.x - x)
				draw_line(Vector2(x, rect.end.y), Vector2(x + run, rect.end.y - run), Color(1, 1, 1, 0.34), 1.5)
				x += 6.0


func _get_tooltip(at: Vector2) -> String:
	for pair in parts(clampi(int(at.y / _row_h()), 0, 1)):
		if (pair[0] as Rect2).grow_individual(0.0, H, GAP, H).has_point(at):
			return String(pair[1]["tip"])
	return ""
