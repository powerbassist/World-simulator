extends Control

## The start-to-goal ruler (the author's pick A, 2026-11-28): the track from the figure on the day of the choice to the
## goal, the way done filled toward the goal, the wrong way drawn behind the start. Colour never says it alone: the
## words beside it name the state (programme_distance.gd parts()).

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const ProgrammeDistance = preload("res://src/ui/programme_distance.gd")
const ProgrammeK = preload("res://src/sim/programme_constants.gd")
const Strings = preload("res://src/ui/strings.gd")

## The share of the width kept behind the start for the wrong way; a longer slide stops at the end.
const BEHIND := 0.2
const HEIGHT := 16.0
const TRACK := 6.0
const DOT_R := 4.0

var _read := {}


## `read` is a ProgrammeDistance.split() with a distance to draw; `width` 0 takes the host's.
func setup(read: Dictionary, width := 0.0) -> void:
	_read = read
	custom_minimum_size = Vector2(width, HEIGHT) * UiTheme.text_scale()
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func start_x() -> float:
	return size.x * BEHIND


func goal_x() -> float:
	return size.x - DOT_R - 2.0


## Where the figure stands on the ruler, clamped to its two ends.
func dot_x() -> float:
	var per_unit := (goal_x() - start_x()) / maxf(float(_read.get("span", 0.0)), 1e-9)
	if _read.get("kind") == ProgrammeDistance.Kind.WRONG:
		return maxf(start_x() - float(_read["wrong"]) * per_unit, DOT_R + 2.0)
	return start_x() + float(_read.get("done", 0.0)) * per_unit


func _draw() -> void:
	if _read.is_empty():
		return
	var mid := size.y * 0.5
	var tone := UiTheme.GOOD
	match _read["kind"]:
		ProgrammeDistance.Kind.WRONG:
			tone = UiTheme.BAD
		ProgrammeDistance.Kind.IDLE:
			tone = UiTheme.TEXT
	var x := dot_x()
	draw_rect(Rect2(0.0, mid - TRACK * 0.5, goal_x(), TRACK), UiTheme.LINE_STRONG)
	draw_rect(Rect2(minf(x, start_x()), mid - TRACK * 0.5, absf(x - start_x()), TRACK), tone)
	for tick in [start_x(), goal_x()]:
		draw_line(Vector2(tick, 1.0), Vector2(tick, size.y - 1.0), UiTheme.TEXT, 2.0)
	draw_circle(Vector2(x, mid), DOT_R + 2.0, UiTheme.SHEET)
	draw_circle(Vector2(x, mid), DOT_R, tone)


## A Presidency lane's gutter under the goal's name (term_reads.gd's lane): the verdict once there is one; else the
## ruler with its two ends named, and the status words. With no distance to draw, the words alone.
static func fill(gutter: VBoxContainer, lane: Dictionary) -> void:
	match String(lane["status"]):
		ProgrammeK.STATUS_ACTIVE:
			pass
		ProgrammeK.STATUS_COMPLETE:
			_word(gutter, "✓ " + Strings.t("Delivered"), PanelKit.Tone.GOOD)
			return
		ProgrammeK.STATUS_FAIL:
			_word(gutter, "✗ " + Strings.t("Missed"), PanelKit.Tone.BAD)
			return
		_:
			_word(gutter, "— " + Strings.t("Overtaken"), PanelKit.Tone.DIM)
			return
	var read: Dictionary = lane["read"]
	if read.is_empty():
		return
	var parts: Array = ProgrammeDistance.parts(read)
	if read["kind"] == ProgrammeDistance.Kind.NONE:
		PanelKit.plain_line(gutter, String(parts[0]["text"]), int(parts[0]["tone"]))
		return
	var ruler := new()
	gutter.add_child(ruler)
	ruler.setup(read)
	var ends := HBoxContainer.new()
	gutter.add_child(ends)
	_word(ends, String(lane["start_text"])).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_word(ends, String(lane["goal_text"]))
	var said := HFlowContainer.new()
	said.add_theme_constant_override("h_separation", 12)
	said.add_theme_constant_override("v_separation", 0)
	gutter.add_child(said)
	for part in parts:
		_word(said, String(part["text"]), int(part["tone"]))


## A line that never wraps: a wrapping label in a row or a flow takes no width and stacks its words.
static func _word(parent: Control, text: String, tone := PanelKit.Tone.DIM) -> Label:
	var label := PanelKit.plain_line(parent, text, tone)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label
