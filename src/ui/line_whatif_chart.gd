extends Control

## The head plate's step chart (V5.4 card I-S3c, the author's pick A): what your lines pay a year, month by month from
## today, one step per opening, filled from zero, with the next vote marked on the same axis. A total can step down (a
## rail work finishing between two openings takes its share back).

const UiTheme = preload("res://src/ui/ui_theme.gd")
const Num = preload("res://src/ui/num.gd")

const HEIGHT := 46.0
## The axis runs this far past the last opening, so its step has a width.
const TAIL := 1.2

var steps: Array = []  ## [{months, total}], in month order
var base := 0.0  ## the level before the first opening
var vote := 0  ## months from today to the next vote
var vote_label := ""
var year_of := Callable()  ## months from today -> the year shown under a step


## Where the vote's tick stands on an axis `span` months long, held on it; -1 for a vote not ahead.
static func vote_x(months: int, span: float, width: float) -> float:
	return minf(width * months / span, width - 1.0) if months > 0 else -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	custom_minimum_size.y = HEIGHT * UiTheme.text_scale()


func _draw() -> void:
	if steps.is_empty():
		return
	var font := get_theme_font("font", UiTheme.CAPTION)
	# The kit's two chart sizes (chart_line.gd): the figures, and the words around them.
	var figure_px := roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())
	var px := roundi(UiTheme.SIZE_MICRO * UiTheme.text_scale())
	var tone := get_theme_color("font_color", UiTheme.CAPTION)
	var top := base
	for s in steps:
		top = maxf(top, float(s["total"]))
	var floor_y := size.y - px - 1.0
	var ceil_y := figure_px + 1.0
	var span := maxf(TAIL * float(steps[-1]["months"]), 1.0)
	var x := func(months: float) -> float: return size.x * months / span
	var y := func(value: float) -> float:
		return floor_y if top <= 0.0 else floor_y - (floor_y - ceil_y) * value / top
	var line := PackedVector2Array([Vector2(0.0, y.call(base))])
	for s in steps:
		var at: float = x.call(float(s["months"]))
		line.append(Vector2(at, line[-1].y))
		line.append(Vector2(at, y.call(float(s["total"]))))
	line.append(Vector2(size.x, line[-1].y))
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		if b.x > a.x and floor_y - a.y > 0.5:
			draw_rect(Rect2(a.x, a.y, b.x - a.x, floor_y - a.y), Color(UiTheme.TEXT, 0.13))
	# No width on the thin lines: at interface 0.75 a 1.0 wide one can fall between two screen pixels and vanish.
	draw_line(Vector2(0.0, floor_y), Vector2(size.x, floor_y), Color(tone, 0.6))
	var vx := vote_x(vote, span, size.x)
	var marked := Rect2()
	if vx >= 0.0:
		draw_line(Vector2(vx, ceil_y), Vector2(vx, floor_y + 2.0), tone)
		var named := font.get_string_size(vote_label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		# Right of its tick, left where that would run off the plate.
		marked = Rect2(vx + 3.0 if vx + 3.0 + named <= size.x else vx - 3.0 - named, ceil_y, named, px)
		draw_string(font, Vector2(marked.position.x, ceil_y + px), vote_label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tone)
	draw_polyline(line, UiTheme.TEXT, 1.2, true)
	# From the last step back, so the total the plate heads is always the one that keeps its labels.
	var free_value := size.x
	var free_year := size.x
	for i in range(steps.size() - 1, -1, -1):
		var at: float = x.call(float(steps[i]["months"]))
		var year := str(year_of.call(int(steps[i]["months"])))
		var w := font.get_string_size(year, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var left := clampf(at - w / 2.0, 0.0, size.x - w)
		draw_line(Vector2(at, floor_y), Vector2(at, floor_y + 2.0), Color(tone, 0.6))
		if left + w <= free_year:
			draw_string(font, Vector2(left, size.y - 1.0), year, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tone)
			free_year = left - 6.0
		var total := float(steps[i]["total"])
		var value := Num.f(total, 3)
		var vw := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, figure_px).x
		var from := minf(at + 3.0, size.x - vw)
		# A low step's figure would sit on the vote's name: the row under the chart says it.
		if total >= 0.001 and from + vw <= free_value \
				and not marked.intersects(Rect2(from, y.call(total) - 2.0 - figure_px, vw, figure_px)):
			draw_string(font, Vector2(from, y.call(total) - 2.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, figure_px, UiTheme.TEXT)
			free_value = from - 6.0
