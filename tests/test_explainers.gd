extends SceneTree

## Headless test: godot --headless --script res://tests/test_explainers.gd
## Non-zero exit on any failure.
##
## The author, 2026-12-15: a sentence that explains a screen is not standing text ("AI slop");
## a definition is a tooltip, a how-to is told once at first use. Three halves:
##
##   1. TipOn: a Label ignores the pointer, so a tooltip on one never shows; the helper makes the
##      host reachable and leaves a control that already takes the pointer alone.
##   2. HintOnce: a key is unseen, marked, then seen for good; a private file stands in for the settings.
##   3. The sentences that were removed stay removed: none is a string literal in src/ui again.

const TipOn = preload("res://src/ui/tip_on.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")

const CONFIG := "user://test_explainers_hints.cfg"
## The standing sentences the sweep took out (explainer-list.md); a fragment is enough to find one.
const GONE := [
	"Click a country on the map to open its file",
	"The rest: pick a group above",
	"Pick one, then choose its place on the map",
	"Ask a member to vote for.",
	"Drafting first; when it completes",
	"Click the map in %s to place the station",
	"Click another region of %s to move it",
	"Now click a free day on the calendar",
	"Click a ringed city to add a stop, or anywhere else",
	"Click the city where the line starts",
	"The line can end here. Keep clicking",
	"Budget lines, tax rates and the finance bill are in Finances",
	"Charged as spending in the Budget",
	"Every unit voted is built over its months",
	"It runs until you change it in the finance bill",
]

var _failures: Array[String] = []


func _init() -> void:
	_check_tip()
	_check_hint()
	_check_gone()
	if _failures.is_empty():
		print("test_explainers: all checks passed")
		quit(0)
	else:
		for f in _failures:
			push_error(f)
		quit(1)


func _check_tip() -> void:
	var label := Label.new()
	TipOn.put(label, "words")
	if label.tooltip_text != "words" or label.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_failures.append("a Label given a tooltip cannot be hovered: filter %d" % label.mouse_filter)
	var button := Button.new()
	TipOn.put(button, "words")
	if button.mouse_filter != Control.MOUSE_FILTER_STOP:
		_failures.append("a Button's own filter was changed: %d" % button.mouse_filter)
	label.free()
	button.free()


func _check_hint() -> void:
	HintOnce.config_path = CONFIG
	DirAccess.remove_absolute(CONFIG)
	HintOnce.forget()
	if HintOnce.seen("a"):
		_failures.append("a fresh profile has seen a hint")
	HintOnce.mark("a")
	if not HintOnce.seen("a") or HintOnce.seen("b"):
		_failures.append("a mark did not stay on its own key")
	HintOnce.forget()
	if not HintOnce.seen("a"):
		_failures.append("a mark was not written through to its file")
	DirAccess.remove_absolute(CONFIG)
	if not HintOnce.seen("a"):
		_failures.append("a flag read once was read again from the file")  # the cache: sheets ask on every refresh
	HintOnce.forget()
	if HintOnce.seen("a"):
		_failures.append("the flag outlived its file")


func _check_gone() -> void:
	var dir := DirAccess.open("res://src/ui")
	for file in dir.get_files():
		if not file.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://src/ui/" + file)
		for fragment in GONE:
			if text.contains('"%s' % fragment) or text.contains('t("%s' % fragment):
				_failures.append("%s says again: %s" % [file, fragment])
