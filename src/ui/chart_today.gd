extends Control

## A range against today -- ChartKit.today_range (the Books head, the author's pick A): the bar is where the figure
## stands in two years, the tick is today, which may be outside the bar (chart_range.gd's estimate never is, and it
## prints three values this one's caller already prints). As tall as a month chart, which takes its place once a
## change is drafted. No range yet: it keeps its room and draws nothing.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const Num = preload("res://src/ui/num.gd")
const Strings = preload("res://src/ui/strings.gd")
const ChartMonths = preload("res://src/ui/chart_months.gd")

const BAR_H := 8.0

var _lo := 0.0
var _hi := 0.0
var _today := 0.0
var _has := false
## The decimals the caller's own figure prints, so the hover reads as the tile does.
var _places := 1


func setup(lo: float, hi: float, today: float, places := 1) -> void:
	_places = places
	_lo = lo
	_hi = hi
	_today = today
	_has = true
	_fit()


func clear() -> void:
	_has = false
	_fit()


func _fit() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(ChartMonths.MIN_W * UiTheme.text_scale(), ChartMonths.height(self))
	queue_redraw()


func drawn_width() -> float:
	return minf(size.x, ChartMonths.MAX_W * UiTheme.text_scale())


## The axis holds the range and today, 8 % past each.
func x_of(v: float) -> float:
	var a := minf(_lo, _today)
	var b := maxf(_hi, _today)
	var pad := (b - a) * 0.08 + 1e-9
	return (v - (a - pad)) / ((b + pad) - (a - pad)) * drawn_width()


func bar_rect() -> Rect2:
	var mid := ChartMonths.PLOT_H * UiTheme.text_scale() * 0.65
	return Rect2(x_of(_lo), mid - BAR_H * 0.5, maxf(x_of(_hi) - x_of(_lo), 2.0), BAR_H)


func _draw() -> void:
	if not _has:
		return
	var bar := bar_rect()
	var mid := bar.get_center().y
	# No width: a hairline of one screen pixel. A width of 1 vanished at the small interface size (Design's R1).
	draw_line(Vector2(0.0, mid), Vector2(drawn_width(), mid), UiTheme.EDGE)
	draw_rect(bar, UiTheme.NEUTRAL_BAR)
	var x := x_of(_today)
	draw_rect(Rect2(x - 1.0, mid - BAR_H, 2.0, BAR_H * 2.0), UiTheme.TEXT)
	var font := get_theme_font("font", UiTheme.MICRO)
	var fs := get_theme_font_size("font_size", UiTheme.MICRO)
	var word := Strings.t("today").to_upper()
	var wide := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var left := clampf(x - wide * 0.5, 0.0, maxf(drawn_width() - wide, 0.0))
	draw_string(font, Vector2(left, mid - BAR_H - 3.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)


func _get_tooltip(_at: Vector2) -> String:
	if not _has:
		return ""
	return Strings.t("Today %s%%, in 2 years %s to %s%%") % [Num.f(_today, _places), Num.f(_lo, _places), Num.f(_hi, _places)]
