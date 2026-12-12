extends SceneTree

## V5.4e S3a, #570 pass 2 (QA on 1a41dec8): the screens that print a trip read it on the
## state's graph, so a built line shortens what they say. The Diary's booking form
## (calendar_panel.gd, Diplomacy.travel_days) and the campaign's site picker and running
## effort's line (campaign_panel.gd, Campaign.travel_days_to and factor_of). Loads the
## real main scene and reads each panel's own figure, a line open, against the figure the
## content's graph would print: a caller flipped back to the loader's graph goes red.

const LineLinks = preload("res://src/sim/line_links.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const Diplomacy = preload("res://src/sim/diplomacy.gd")
const Campaign = preload("res://src/sim/campaign.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")
const Num = preload("res://src/ui/num.gd")

var _failures: Array[String] = []
var _main
var _frame := 0


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false  # let the scene's _ready() run
	if _frame == 2:
		var state = _main._state
		_line(state, ["FR1_paris", "PL91_warsaw"], 1360.0)
		_line(state, ["FR1_paris", "FRM_ajaccio"], 900.0)
		LineLinks.relink(state, _main._loader)
		_check_the_diary()
		_check_the_campaign()
		_finish()
	return false


## A voted high-speed line on `stops`, its one section open.
func _line(state, stops: Array, km: float) -> void:
	var section := {"from": stops[0], "to": stops[1], "items": [], "km_region": {}, "km_nation": {"FRA": km},
		"km": {"plain": km, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0}}
	var row := {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": [1, 2], "sections": [section]}
	row["quote"] = UnitPrice.quote(state, state.player(), _main._loader, row)
	var p := UnitBuild.open(state, state.player(), _main._loader, row)
	p["sections"][0]["state"] = LK.SECTION_DONE


## The booking form, a meeting with Poland filled: the days it reserves for the journey.
func _check_the_diary() -> void:
	var loader = _main._loader
	var state = _main._state
	var meeting = null
	for a in loader.diplomatic_actions:
		if a.opens_meeting and meeting == null:
			meeting = a
	_main._calendar_panel.fill_booking(String(meeting.id), "POL", _main._windows)
	var want := Diplomacy.travel_days(loader, state.region_graph, "FRA", "POL")
	var content := Diplomacy.travel_days(loader, loader.region_graph, "FRA", "POL")
	if not want < content:
		_fail("premise: the Warsaw line does not shorten the visit (%d days, the content %d)" % [want, content])
	var got: int = _main._calendar_panel._selected_travel_days()
	if got != want:
		_fail("the Diary's form reserves %d days for Warsaw, the line makes it %d" % [got, want])


## The site picker on Ajaccio, and a running effort sited there: their days and reach.
func _check_the_campaign() -> void:
	var loader = _main._loader
	var state = _main._state
	var ns = state.player()
	var panel = _main._campaign_panel
	var days := Campaign.travel_days_to(ns, loader, state.region_graph, "FRM")
	var content := Campaign.travel_days_to(ns, loader, loader.region_graph, "FRM")
	var factor := Num.f(Campaign.factor_of(ns, loader, state.region_graph, "FRM"), 2)
	if not days < content or factor == Num.f(Campaign.factor_of(ns, loader, loader.region_graph, "FRM"), 2):
		_fail("premise: the Ajaccio line moves neither the days (%d, the content %d) nor the reach" % [days, content])
	panel._site_region = "FRM"
	panel._refresh()
	var line := ""
	for label in _labels(panel):
		if label.text.contains("travel ·"):
			line = label.text
	if line == "":
		_fail("the site picker printed no travel line for Ajaccio")
	elif int(line.get_slice(" ", 0)) != days or not line.contains("×%s a month" % factor):
		_fail("the site picker reads '%s', the line makes it %d days at ×%s" % [line, days, factor])
	ns.campaign_sites["zz_effort"] = "FRM"
	var text: String = panel._site_text(ns, "zz_effort")
	ns.campaign_sites.erase("zz_effort")
	if not text.contains("· %d day" % days) or text.contains("· %d day" % content):
		_fail("the running effort reads '%s', the line makes it %d days" % [text, days])


func _labels(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Label:
			out.append(child)
		out.append_array(_labels(child))
	return out


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_line_readers: all checks passed")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		quit(1)
