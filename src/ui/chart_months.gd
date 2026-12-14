extends Control

## A difference a month around a zero line -- ChartKit.months (the Books head, the author's pick A): one bar a month,
## GOOD or BAD by whether the move is good (growth up, unemployment and debt down), on the chart's own scale. The
## signed figure beside it gives the size, so the colour is never alone and two charts are not compared by height.
## "now / 1 year / 2 years" under it; each month answers on hover. No values: it keeps its room and draws nothing.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")

## The bars' band and the least width a month chart takes; past MAX_W a month's bar is a block.
const PLOT_H := 36.0
const MIN_W := 96.0
const MAX_W := 300.0
## Under this the figure beside the chart rounds to nothing: a chart of it would show noise at full height.
const NONE := 0.05

var values := PackedFloat64Array()
var up_is_good := true
## A line under each month's hover (growth: GDP at the end).
var note := ""


func setup(series: PackedFloat64Array, rising_is_good: bool, hover_note := "") -> void:
	values = series
	up_is_good = rising_is_good
	note = hover_note
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(MIN_W * UiTheme.text_scale(), height(self))
	queue_redraw()


## The room a month chart takes, and the range bar's in the other state (chart_today.gd): one height, so a draft
## moves nothing under it.
static func height(on: Control) -> float:
	return ceilf(PLOT_H * UiTheme.text_scale() + 2.0 + on.get_theme_font_size("font_size", UiTheme.MICRO) * 1.4)


## The widest it draws.
func drawn_width() -> float:
	return minf(size.x, MAX_W * UiTheme.text_scale())


## The largest month, or 0 when every month rounds to nothing.
func span() -> float:
	var out := 0.0
	for v in values:
		out = maxf(out, absf(v))
	return out if out >= NONE else 0.0


## Where the zero line stands: at the foot when every month is above it, at the top when every one is below, else
## in the middle.
func zero_y() -> float:
	var plot := PLOT_H * UiTheme.text_scale()
	var most := span()
	var below := false
	var above := false
	for v in values:
		below = below or v < -0.02 * most
		above = above or v > 0.02 * most
	if most == 0.0 or (above and below):
		return plot * 0.5
	return plot - 1.0 if above else 1.0


## Month `i`'s bar, empty for a zero.
func bar_rect(i: int) -> Rect2:
	var most := span()
	if most == 0.0:
		return Rect2()
	var plot := PLOT_H * UiTheme.text_scale()
	var zero := zero_y()
	var room := (plot - zero if values[i] < 0.0 else zero) - 1.0
	var tall := room * absf(values[i]) / most
	var step := drawn_width() / float(values.size())
	if tall < 0.5:
		return Rect2()
	return Rect2(i * step + 1.0, zero - tall if values[i] > 0.0 else zero, maxf(step - 2.0, 1.5), tall)


func colour_of(v: float) -> Color:
	return UiTheme.GOOD if (v > 0.0) == up_is_good else UiTheme.BAD


func _draw() -> void:
	if values.is_empty():
		return
	var wide := drawn_width()
	var plot := PLOT_H * UiTheme.text_scale()
	draw_line(Vector2(wide * 0.5, 0.0), Vector2(wide * 0.5, plot), UiTheme.EDGE, -1.0)  # the year mark
	for i in values.size():
		var r := bar_rect(i)
		if r.size.y > 0.0:
			draw_rect(r, colour_of(values[i]))
	draw_line(Vector2(0.0, zero_y()), Vector2(wide, zero_y()), UiTheme.TEXT_DIM, -1.0)
	var font := get_theme_font("font", UiTheme.MICRO)
	var fs := get_theme_font_size("font_size", UiTheme.MICRO)
	var y := plot + 2.0 + font.get_ascent(fs)
	var words: Array[String] = [Strings.t("now").to_upper(), Strings.t("1 year").to_upper(), Strings.t("2 years").to_upper()]
	var widths := words.map(func(word: String) -> float: return font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	draw_string(font, Vector2(0.0, y), words[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
	draw_string(font, Vector2(wide - widths[2], y), words[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
	# The middle word only where it stands clear of both ends: a narrow chart keeps its year line.
	var middle: float = (wide - widths[1]) * 0.5
	if middle > widths[0] + 6.0 and middle + widths[1] + 6.0 < wide - widths[2]:
		draw_string(font, Vector2(middle, y), words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)


func _get_tooltip(at: Vector2) -> String:
	if values.is_empty() or at.x > drawn_width():
		return ""
	var i := clampi(int(at.x / drawn_width() * values.size()), 0, values.size() - 1)
	var v := values[i]
	var said := Strings.t("no visible effect") if absf(v) < NONE else Strings.t("%s pp") % Num.fs(v, 1)
	var out: String = Strings.t("Month %d: %s") % [i + 1, said]
	return out if note == "" else out + "\n" + note
