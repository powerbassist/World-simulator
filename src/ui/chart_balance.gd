extends Control

## A balance walked on one drawn scale -- ChartKit.balance (Design's option C for the bill document, the author's pick).
## An axis row (the ticks in bn, the sides named), then one row a bar: where it stands today, what each side moves,
## and where it stands after. Deficits are left of zero and surpluses right of it, tick labels unsigned, so a surplus is
## never a negative deficit; each figure stands at the end its bar reaches. A gridline falls from every tick, zero's the
## brightest, and a dashed connector hands each bar's end to the next.
##
## A side's bar is cut into its changes only when they all pull the way the bar does, add up to it and are each wide
## enough to see; otherwise it is the net alone (a red cut under a green bar would lie about the sum). Tones are state:
## the totals and a side that moves nothing are the neutral bar, a worsening move BAD, a bettering one GOOD, and every
## move prints its sign, so the colour is never alone.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ControlStyle = preload("res://src/ui/control_style.gd")
const ChartWaterfall = preload("res://src/ui/chart_waterfall.gd")
const Num = preload("res://src/ui/num.gd")

## Sizes at text 100: the name column, the room a figure takes past the scale's ends (only BARE_PAD at the right of a
## scale with no surplus), the axis row and a data row.
const NAME_W := 190.0
const PAD := 74.0
const BARE_PAD := 12.0
const AXIS_H := 32.0
const ROW_H := 38.0
const BAR_H := 12.0
const AIR := 6.0
## The narrowest change a cut bar shows; below it the bar is the net.
const MIN_CUT := 6.0
## How far a side's changes may sit from its bar and still be its cut: the rows add to the side to a thousandth of a
## billion, so anything further (an amendment's rows against the whole bill) is not this bar's parts.
const SUM_SLACK := 0.01
## The most steps a scale is cut into.
const MOST := 6.0

var _rows: Array = []   # [{label, sub, from, to, kind: "total"|"step", figure, tip, parts}]
var _names := {}        # {title, deficit, surplus, surplus_only}
var _ticks := PackedFloat64Array()
var _lo := 0.0
var _hi := 1.0
var _step_text := Callable()
var _zero_under := 0.0
## _area() measures every row's figure, and every x asks for it: kept for the width it was measured at.
var _area_for := -1.0
var _area_kept := Vector2.ZERO


## `start` and `end` {label, sub, value, figure} are totals (`figure` is their shown text, no sign); `steps`
## [{label, sub, value, tip?, parts?}] are signed moves of the balance, `parts` [{name, value}] the changes a move is
## made of. opts: title (over the names), deficit, surplus, surplus_only (the side names; the last when there is no
## deficit side to carry the unit), step_text (a signed move as the caller words it), zero_under.
func setup(start: Dictionary, steps: Array, end: Dictionary, opts := {}) -> void:
	_names = opts
	_step_text = opts.get("step_text", Callable())
	_zero_under = float(opts.get("zero_under", 1e-9))
	_rows = [_total(start)]
	var at := float(start["value"])
	var reached: Array[float] = [0.0, at]
	for step in steps:
		var run := at
		for part in step.get("parts", []):
			run += float(part["value"])
			reached.append(run)
		var to := at + float(step["value"])
		_rows.append({"label": String(step["label"]), "sub": String(step.get("sub", "")), "from": at, "to": to, "kind": "step",  # i18n: row-ok chart data, the caller's shown text
			"tip": String(step.get("tip", "")), "parts": step.get("parts", []), "delta": float(step["value"])})
		at = to
		reached.append(at)
	_rows.append(_total(end))
	reached.append(float(end["value"]))
	_scale(reached.min(), reached.max())
	_area_for = -1.0
	tooltip_text = " "  # _get_tooltip names what is under the pointer
	accessibility_name = "; ".join(PackedStringArray(range(_rows.size()).map(_spoken)))  # i18n: row-ok chart data
	_fit_height()
	queue_redraw()


func _total(row: Dictionary) -> Dictionary:
	return {"label": String(row["label"]), "sub": String(row.get("sub", "")), "from": 0.0, "to": float(row["value"]), "kind": "total",  # i18n: row-ok chart data, the caller's shown text
		"figure": String(row["figure"]), "tip": String(row.get("tip", "")), "parts": []}


## The scale: the first of 1, 2, 5, 10, 20, 25, 50... that covers `lo`..`hi` in MOST steps or fewer.
func _scale(lo: float, hi: float) -> void:
	if hi - lo < 1e-9:
		hi = lo + 1.0
	var step := 0.0
	var mag := 1.0
	while step == 0.0:
		for m: float in [1.0, 2.0, 2.5, 5.0]:
			var s := m * mag
			if step == 0.0 and not (m == 2.5 and mag == 1.0) and ceilf(hi / s) - floorf(lo / s) <= MOST:
				step = s
		mag *= 10.0
	_lo = floorf(lo / step) * step
	_hi = ceilf(hi / step) * step
	_ticks = PackedFloat64Array()
	for i in roundi((_hi - _lo) / step) + 1:
		_ticks.append(_lo + i * step)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and not _rows.is_empty():
		_area_for = -1.0
		_fit_height()
		queue_redraw()


func _fit_height() -> void:
	custom_minimum_size = Vector2(0.0, row_top(_rows.size()))


func _sz(px: float) -> float:
	return roundf(px * UiTheme.text_scale())


func row_count() -> int:
	return _rows.size()


func row_top(i: int) -> float:
	return _sz(AXIS_H) + i * _sz(ROW_H)


func name_width() -> float:
	return _sz(NAME_W)


func ticks() -> PackedFloat64Array:
	return _ticks


func label(i: int) -> String:
	return String(_rows[i]["label"])  # i18n: row-ok chart data, the caller's shown text


## The line under row i's name.
func sub(i: int) -> String:
	return String(_rows[i]["sub"])


func figure(i: int) -> String:
	var row: Dictionary = _rows[i]
	if String(row["kind"]) == "total":
		return String(row["figure"])  # i18n: row-ok chart data
	if _step_text.is_valid():
		return String(_step_text.call(float(row["delta"])))
	return Num.fs(float(row["delta"]), 1)


## Row i as it is read out: a total says its side, for its figure is unsigned.
func _spoken(i: int) -> String:
	var out := "%s: %s" % [label(i), figure(i)]  # i18n: row-ok chart data, the caller's shown text
	if String(_rows[i]["kind"]) != "total":
		return out
	var side := "deficit" if float(_rows[i]["to"]) < 0.0 else ("surplus" if _lo < 0.0 else "surplus_only")  # i18n: ok option keys
	return "%s, %s" % [out, _names.get(side, "")]


## A figure stands left of the point its bar reaches: a deficit's total, a worsening move.
func _on_left(i: int) -> bool:
	var row: Dictionary = _rows[i]
	return float(row["to"]) < 0.0 if String(row["kind"]) == "total" else float(row["delta"]) < -_zero_under


func _strong() -> Font:
	return get_theme_font("font", ControlStyle.STRONG)


func _wide(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _figure_wide(i: int) -> float:
	return ceilf(_wide(_strong(), figure(i), roundi(_sz(UiTheme.SIZE_BASE))))


## The scale's left end and width: after the names, a pad each side wide enough for the figures that stand there.
func _area() -> Vector2:
	if _area_for == size.x:
		return _area_kept
	var left := _sz(PAD)
	for i in _rows.size():
		if _on_left(i):
			left = maxf(left, _figure_wide(i) + AIR + 2.0)
	var right := _sz(PAD) if _hi > 0.0 else _sz(BARE_PAD)
	var span := size.x - name_width() - left
	for i in _rows.size():
		if _on_left(i):
			continue
		var need := AIR + _figure_wide(i) + 2.0
		var behind := (_hi - float(_rows[i]["to"])) / (_hi - _lo)
		if behind * (span - right) + right < need:
			right = need
	_area_for = size.x
	_area_kept = Vector2(name_width() + left, maxf(span - right, 1.0))
	return _area_kept


func x_of(value: float) -> float:
	var area := _area()
	return area.x + (value - _lo) / (_hi - _lo) * area.y


## The middle of row i's name: its bar and its figure stand on it, the line under the name below them.
func name_y(i: int) -> float:
	var mid := row_top(i) + _sz(ROW_H) * 0.5
	return mid if sub(i) == "" else mid - _sz(8.0)


## The title and the sides' names share one line over the ticks.
func title_y() -> float:
	return row_top(0) * 0.25


func side_y() -> float:
	return title_y()


func _bar_top(i: int) -> float:
	return floorf(name_y(i) - BAR_H * 0.5)


func bar_rect(i: int) -> Rect2:
	var row: Dictionary = _rows[i]
	if String(row["kind"]) == "step" and absf(float(row["delta"])) <= _zero_under:
		return Rect2(x_of(float(row["to"])) - 1.0, _bar_top(i), 2.0, BAR_H)
	var a := x_of(minf(float(row["from"]), float(row["to"])))
	var b := x_of(maxf(float(row["from"]), float(row["to"])))
	return Rect2(a, _bar_top(i), maxf(b - a, 1.0 if String(row["kind"]) == "total" else 2.0), BAR_H)


func bar_color(i: int) -> Color:
	var row: Dictionary = _rows[i]
	if String(row["kind"]) == "total" or absf(float(row["delta"])) <= _zero_under:
		return UiTheme.NEUTRAL_BAR
	return UiTheme.BAD if float(row["delta"]) < 0.0 else UiTheme.GOOD


## The bar cut into its changes, in their order from where the bar starts, 2 px between them; empty when the bar is
## the net.
func cut_rects(i: int) -> Array:
	var row: Dictionary = _rows[i]
	var parts: Array = row["parts"]
	if parts.is_empty() or absf(float(row.get("delta", 0.0))) <= _zero_under:
		return []
	var down := float(row["delta"]) < 0.0
	var sum := 0.0
	var at := float(row["from"])
	var out := []
	for part in parts:
		var v := float(part["value"])
		var wide := absf(x_of(at + v) - x_of(at))
		if (v < 0.0) != down or wide < MIN_CUT:
			return []
		out.append(Rect2(minf(x_of(at), x_of(at + v)) + 1.0, _bar_top(i), wide - 2.0, BAR_H))
		at += v
		sum += v
	return out if absf(sum - float(row["delta"])) <= SUM_SLACK else []


func figure_rect(i: int) -> Rect2:
	var to := x_of(float(_rows[i]["to"]))
	var wide := _figure_wide(i)
	var bar := bar_rect(i)
	# A bar drawn wider than its value (a mark, a sliver) pushes its figure off itself.
	var x := minf(to, bar.position.x) - AIR - wide if _on_left(i) else maxf(to, bar.end.x) + AIR
	var tall := _strong().get_height(roundi(_sz(UiTheme.SIZE_BASE)))
	return Rect2(x, name_y(i) - tall * 0.5, wide, tall)


## The zero line: 1 px, down every data row.
func zero_rect() -> Rect2:
	return Rect2(floorf(x_of(0.0)), row_top(0), 1.0, row_top(_rows.size()) - row_top(0))


## [[name, x]] of the sides drawn: the deficit's from the scale's left end, the surplus's from zero, moved right when
## the deficit's name reaches it.
func side_names() -> Array:
	var out := []
	var fs := get_theme_font_size("font_size", UiTheme.MICRO)
	var font := get_theme_font("font", UiTheme.MICRO)
	var clear := 0.0
	if _lo < 0.0:
		out.append([String(_names.get("deficit", "")), x_of(_lo)])
		clear = x_of(_lo) + _wide(font, String(out[0][0]).to_upper(), fs) + 12.0
	if _hi > 0.0:
		var word := String(_names.get("surplus" if _lo < 0.0 else "surplus_only", ""))
		var at := maxf(x_of(0.0) + 8.0, clear)
		out.append([word, minf(at, size.x - _wide(font, word.to_upper(), fs))])
	return out


## One line of text, centred on `y`.
func _line(font: Font, fs: int, x: float, y: float, text: String, color: Color) -> void:
	draw_string(font, Vector2(x, y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


func _draw() -> void:
	var plain := get_theme_default_font()
	var micro := get_theme_font("font", UiTheme.MICRO)
	var micro_fs := get_theme_font_size("font_size", UiTheme.MICRO)
	var base := roundi(_sz(UiTheme.SIZE_BASE))
	var small := roundi(_sz(UiTheme.SIZE_SMALL))
	var room := name_width() - 8.0
	var axis := row_top(0)
	_line(micro, micro_fs, 0.0, title_y(), ChartWaterfall.fit(micro, String(_names.get("title", "")).to_upper(), room, micro_fs), UiTheme.TEXT_DIM)
	for side in side_names():
		_line(micro, micro_fs, side[1], side_y(), String(side[0]).to_upper(), UiTheme.TEXT_DIM)
	for t in _ticks:
		var word := Num.f(absf(t), 0)
		var x := x_of(t)
		_line(plain, micro_fs, x - _wide(plain, word, micro_fs) * 0.5, axis * 0.75, word, UiTheme.TEXT_DIM)
		var mid := floorf(x) + 0.5  # a line, not a 1 px rect: that too can vanish under interface 1.0
		draw_line(Vector2(mid, axis), Vector2(mid, row_top(_rows.size())), UiTheme.TEXT_DIM if is_zero_approx(t) else UiTheme.LINE_STRONG, -1.0)
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var total := String(row["kind"]) == "total"
		var mid := name_y(i)
		var sub := String(row["sub"])
		var head := _strong() if total else plain
		_line(head, base, 0.0, mid, ChartWaterfall.fit(head, String(row["label"]), room, base), UiTheme.TEXT)  # i18n: row-ok chart data
		if sub != "":
			_line(plain, small, 0.0, mid + _sz(17.0), ChartWaterfall.fit(plain, sub, room, small), UiTheme.TEXT_DIM)
		var cuts := cut_rects(i)
		for rect in (cuts if not cuts.is_empty() else [bar_rect(i)]):
			draw_rect(rect, bar_color(i))
		var tone := UiTheme.TEXT
		if not total:
			tone = UiTheme.TEXT_DIM if absf(float(row["delta"])) <= _zero_under else bar_color(i)
		_line(_strong(), base, figure_rect(i).position.x, mid, figure(i), tone)
		if i + 1 < _rows.size():
			var at := x_of(float(row["to"]))
			draw_dashed_line(Vector2(at, _bar_top(i) + BAR_H), Vector2(at, _bar_top(i + 1)), UiTheme.LINE_STRONG, -1.0, 3.0)


func _get_tooltip(at: Vector2) -> String:
	if at.y < row_top(0) or _rows.is_empty():
		return ""
	var i := mini(int((at.y - row_top(0)) / _sz(ROW_H)), _rows.size() - 1)
	var row: Dictionary = _rows[i]
	var cuts := cut_rects(i)
	for n in cuts.size():
		if (cuts[n] as Rect2).grow(1.0).has_point(Vector2(at.x, _bar_top(i) + BAR_H * 0.5)):
			var part: Dictionary = row["parts"][n]
			return "%s · %s" % [part["name"], String(_step_text.call(float(part["value"]))) if _step_text.is_valid() else Num.fs(float(part["value"]), 1)]  # i18n: row-ok chart data, the caller's shown text
	if String(row["tip"]) != "":
		return String(row["tip"])
	return "%s: %s" % [row["label"], figure(i)]  # i18n: row-ok chart data, the caller's shown text
