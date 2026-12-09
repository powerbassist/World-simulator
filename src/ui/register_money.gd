extends Control

## The register sheet's money a year (V5.3 c' slice 1; the price range is ChartKit.range_bar):
## one bar a year from now, on one axis in bn: the capital while it builds (grey),
## the running cost once it opens (in the hue of the spending line it lands on), the
## legend under it. The running cost never stops, so the years shown run past
## the opening on purpose.
## The caller passes the sim's quote; the bars are its numbers spread over the calendar.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")

const BUILD := UiTheme.NEUTRAL_BAR  ## capital, neutral; the running cost wears its spending line's hue
const CASH_H := 72.0
const YEARS_AFTER := 3

## cash: [[year, capital_bn, running_bn]], and the legend's two words.
var _years: Array = []
var _legend: Array = []
## The share of each building bar that is an overrun (the Building tab's "if you pay"), drawn on
## top as an outline with a third legend entry; 0 on the order form.
var _overrun := 0.0
## The running cost's hue: the spending line it lands on (both callers set it, Diane's R4 on #443); the accent only
## for a caller that sets none.
var running_color := Color(0, 0, 0, 0)


func mark_overrun(share: float) -> void:
	_overrun = clampf(share, 0.0, 1.0)
	queue_redraw()


## `start_month` is months since year 0 (UnitPrice.now), the bill billed from the month after.
func cash_of(start_month: int, build_months: int, estimate_bn: float, running_bn_year: float, legend: Array) -> void:
	_legend = legend
	_years = []
	# UnitPrice.now() is year x 12 + a 1-BASED month; the loop below counts 0-based months.
	var s0 := start_month - 1
	var first := s0 / 12
	var open_at := s0 + build_months
	# A drawn line has no running cost, and its caller passes no legend word for one (the empty entry):
	# the years after the opening would be empty. Keyed on that, never on a zero figure, which a unit
	# programme can also have.
	var no_running: bool = legend.size() > 1 and String(legend[1]) == ""
	var last := open_at / 12 + (0 if no_running else YEARS_AFTER)
	for year in range(first, last + 1):
		var capital := 0.0
		var running := 0.0
		for m in 12:
			var month := year * 12 + m
			if month > s0 and month <= open_at:
				capital += estimate_bn / float(build_months)
			elif month > open_at:
				running += running_bn_year / 12.0
		_years.append([year, capital, running])
	custom_minimum_size = Vector2(240.0, CASH_H + _fs() * 3.2)
	queue_redraw()


func years() -> Array:
	return _years


func _fs() -> int:
	return roundi(UiTheme.SIZE_SMALL * UiTheme.text_scale())


func _draw() -> void:
	_draw_cash()


func _draw_cash() -> void:
	if _years.is_empty():
		return
	var font := get_theme_default_font()
	var fs := _fs()
	var top := 1e-9
	for y in _years:
		top = maxf(top, float(y[1]) + float(y[2]))
	var n := _years.size()
	var slot := size.x / float(n)
	var w := slot - 3.0
	var accent := running_color if running_color.a > 0.0 else UiTheme.accent()
	for i in n:
		var capital := float(_years[i][1])
		var running := float(_years[i][2])
		var x0 := slot * i
		var hc := capital / top * CASH_H
		var hr := running / top * CASH_H
		if hr > 0.0:
			draw_rect(Rect2(x0, CASH_H - hr, w, hr), accent)
		if hc > 0.0:
			var base := CASH_H - hr - (2.0 if hr > 0.0 else 0.0)
			draw_rect(Rect2(x0, base - hc, w, hc), BUILD)
			if _overrun > 0.0:
				# An outlined piece, not amber: amber is only the date the ask is answered by (Building in C).
				if hc * _overrun >= 2.0:
					draw_rect(Rect2(x0 + 0.5, base - hc + 0.5, w - 1.0, hc * _overrun - 1.0), UiTheme.TEXT, false, 1.5)
				else:  # too thin for an outline: a 1 px line, so the legend's "The overrun, paid" still has a mark
					draw_rect(Rect2(x0, base - hc, w, 1.0), UiTheme.TEXT)
		# Two digits of the year: the bars are narrow, the century never changes here.
		draw_string(font, Vector2(x0, CASH_H + fs + 2.0), "%02d" % (int(_years[i][0]) % 100), HORIZONTAL_ALIGNMENT_CENTER, w, fs, UiTheme.TEXT_DIM)
	var ly := CASH_H + fs * 2.6 + 2.0
	var lx := 0.0
	for k in _legend.size():
		if String(_legend[k]) == "":  # i18n: row-ok an entry the caller leaves out
			continue
		if k == 2:
			draw_rect(Rect2(lx + 0.5, ly - fs * 0.75 + 0.5, 9.0, 9.0), UiTheme.TEXT, false, 1.5)  # the overrun: outlined
		else:
			draw_rect(Rect2(lx, ly - fs * 0.75, 10.0, 10.0), BUILD if k == 0 else accent)
		draw_string(font, Vector2(lx + 15.0, ly), String(_legend[k]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)  # i18n: row-ok the caller passes shown text
		lx += 15.0 + font.get_string_size(String(_legend[k]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0  # i18n: row-ok the caller passes shown text


func _get_tooltip(at: Vector2) -> String:
	if _years.is_empty():
		return ""
	var i := clampi(int(at.x / (size.x / float(_years.size()))), 0, _years.size() - 1)
	if String(_legend[1]) == "":  # i18n: row-ok no running cost to add
		return "%d  %s" % [int(_years[i][0]), EffectsStrip.size_text(float(_years[i][1]), 2)]
	return "%d  %s + %s" % [int(_years[i][0]), EffectsStrip.size_text(float(_years[i][1]), 2), EffectsStrip.size_text(float(_years[i][2]), 2)]  # i18n: row-ok chart data
