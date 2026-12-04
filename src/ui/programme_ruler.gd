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
## Between the two end labels, times the text size.
const END_GAP := 12.0

## The disc that parts the dot from its track, the surface the ruler stands on; clear on glass, where any colour is a
## dark disc on the blur.
var halo := UiTheme.SHEET
var _read := {}


## `read` is a ProgrammeDistance.split() with a distance to draw; `width` 0 takes the host's.
func setup(read: Dictionary, width := 0.0, around := UiTheme.SHEET) -> void:
	_read = read
	halo = around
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
	var radius := DOT_R
	if halo.a > 0.0:
		draw_circle(Vector2(x, mid), DOT_R + 2.0, halo)
	else:
		radius += 1.0  # nothing parts it from the track: a bigger bead still reads as the mark
	draw_circle(Vector2(x, mid), radius, tone)


## An Overview row's ruler with its two ends named (term_reads.gd's lane), in `box`. A concluded goal and one
## with no distance draw none.
static func picture(box: VBoxContainer, lane: Dictionary) -> void:
	var read: Dictionary = lane["read"]
	if String(lane["status"]) != ProgrammeK.STATUS_ACTIVE or read.is_empty() or read["kind"] == ProgrammeDistance.Kind.NONE:
		return
	var ruler := new()
	box.add_child(ruler)
	ruler.setup(read)
	_ends(box, String(lane["start_text"]), String(lane["goal_text"]))


## The row's status words: the verdict once there is one, else where the figure stands. A wrong way says only
## itself: the ruler already shows that nothing is done.
static func words(parent: Control, lane: Dictionary) -> void:
	match String(lane["status"]):
		ProgrammeK.STATUS_ACTIVE:
			pass
		ProgrammeK.STATUS_COMPLETE:
			_word(parent, "✓ " + Strings.t("Delivered"), PanelKit.Tone.GOOD)
			return
		ProgrammeK.STATUS_FAIL:
			_word(parent, "✗ " + Strings.t("Missed"), PanelKit.Tone.BAD)
			return
		_:
			_word(parent, "— " + Strings.t("Overtaken"), PanelKit.Tone.DIM)
			return
	var read: Dictionary = lane["read"]
	if read.is_empty():
		return
	var parts: Array = ProgrammeDistance.parts(read)
	if read["kind"] == ProgrammeDistance.Kind.WRONG:
		parts = [parts[-1]]
	for part in parts:
		# With no ruler the row's figures are all it says: the judged figure is named.
		var said := String(part["text"])
		if read["kind"] == ProgrammeDistance.Kind.NONE:
			said = ProgrammeDistance.named_standing(read)
		_word(parent, said, int(part["tone"]))


## The ruler's two ends named: "start …" begins at the start's tick, past the share kept for the wrong way, and gives
## that share up only when both words need the room (the Overview sizes its column so they do not); "goal …" ends with
## the ruler.
static func _ends(gutter: VBoxContainer, start_text: String, goal_text: String) -> void:
	var ends := HBoxContainer.new()
	ends.add_theme_constant_override("separation", 0)
	gutter.add_child(ends)
	var lead := Control.new()
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ends.add_child(lead)
	var named := HBoxContainer.new()
	named.add_theme_constant_override("separation", roundi(END_GAP * UiTheme.text_scale()))
	ends.add_child(named)
	for pair in [[lead, BEHIND], [named, 1.0 - BEHIND]]:
		pair[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair[0].size_flags_stretch_ratio = pair[1]
	_word(named, start_text).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_word(named, goal_text)


## A line that never wraps: a wrapping label in a row or a flow takes no width and stacks its words.
static func _word(parent: Control, text: String, tone := PanelKit.Tone.DIM) -> Label:
	var label := PanelKit.plain_line(parent, text, tone)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label
