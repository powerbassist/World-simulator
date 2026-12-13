extends RefCounted

## A fan chart's "with your bill" (chart_line.gd, opts "fan"."bill"; Economy R3): the forecast's fan drawn again where the
## bill moves it, as an accent outline with no fill and the same width, so it reads as the law's and not a second forecast.

const UiTheme = preload("res://src/ui/ui_theme.gd")

## The dash before the bill's line, the outline's sample.
const SWATCH := 10.0


## The moved fan in plot pixels, {today, hi, lo}; `bill` carries lo and hi in the series' units.
static func points(bill: Dictionary, today: Vector2, plot: Rect2, range: Vector2) -> Dictionary:
	var span := maxf(range.y - range.x, 1e-9)
	var y := func(v: float) -> float: return plot.position.y + plot.size.y * (1.0 - (v - range.x) / span)
	return {"today": today, "hi": Vector2(plot.end.x, y.call(float(bill["hi"]))), "lo": Vector2(plot.end.x, y.call(float(bill["lo"])))}


## The sample's two ends before `line`, the box of the bill's words; empty when it would start left of `left`.
static func sample(line: Rect2, left: float) -> PackedVector2Array:
	var from := line.position.x - SWATCH - 4.0
	if from < left:
		return PackedVector2Array()
	return PackedVector2Array([Vector2(from, line.get_center().y), Vector2(from + SWATCH, line.get_center().y)])


## The two edges, and the sample before the words.
static func draw(on: CanvasItem, mine: Dictionary, line: Rect2, left: float) -> void:
	var accent := UiTheme.accent()
	on.draw_line(mine["today"], mine["hi"], accent, 1.5, true)
	on.draw_line(mine["today"], mine["lo"], accent, 1.5, true)
	var dash := sample(line, left)
	if not dash.is_empty():
		on.draw_line(dash[0], dash[1], accent, 1.5)
