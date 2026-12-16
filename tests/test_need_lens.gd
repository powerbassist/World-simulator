extends SceneTree

## Headless test: godot --headless --script res://tests/test_need_lens.gd
## Non-zero exit on any failure.
##
## V5.4 A1, the need lenses (docs/design/v5.4-need-lenses.md): the Regions tab's Map chips gain one lens per
## unit type the nation's data has (never a fixed list); the map tints by it with the WARNING card's rule
## (Units.band), not the Regions tint's bands; a list beside it, worst first, with Build here; a hatch on a
## banded region where a build is under way, its opening year in the list; the warning card's Open lands on
## the lens with its region open.

const NeedLens = preload("res://src/ui/need_lens.gd")
const Units = preload("res://src/sim/units.gd")
const UK = preload("res://src/sim/units_constants.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitWarnings = preload("res://src/sim/unit_warnings.gd")
const RegisterWarning = preload("res://src/ui/register_warning.gd")
const NeedLensList = preload("res://src/ui/need_lens_list.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

class Programmes extends RefCounted:
	var unit_programmes: Array = []


class Reg extends RefCounted:
	var id := ""
	var region_name := ""


var _failures: Array[String] = []
var _rows_before := {}
var _main
var _panel
var _overlay
var _frame := 0
var _type := ""
var _banded: Array = []
var _noop := func(..._args) -> void: pass


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		2:
			_check_chips_are_the_datas()
			_check_builds_under_way()
			_check_buttons_on_the_rows()
			_panel = _main._windows.content("region")
			_overlay = _panel.get("_overlay")
			_main._windows.open("region")
		4:
			_check_chip_per_type()
			_type = String(NeedLens.types(_main._loader, _main._state.player().id)[0])
			_banded = Units.band(_main._state.player(), _main._loader, _type).keys()
			if _banded.is_empty():
				_fail("premise: France has no region in the %s band at the start" % _type)
				return _finish()
			_press(_chip(NeedLens.measure_of(_type)))
		6:
			_check_tint()
			_check_list()
			_press_build_here()
		8:
			_check_door()
			_start_build()
		10:
			_check_hatch()
			_check_open_at()
		12:
			_check_open_at_landed()
			_check_list_edges()
			_check_no_leave_without_a_card()
			_rows_before = _row_places()
			RegisterWarning.arrive(_main, {"units": [{"kind": UnitWarnings.KIND, "type": _type, "region": String(_banded[-1]), "figure": 1.0, "national": 2.0}]})
			_panel.mark_dirty()
		14:
			_check_leave_with_a_card()
		16:
			_check_left()
			return _finish()
	return false


## The chips are the data's: for every nation, the types its stock file names that are capacity types.
func _check_chips_are_the_datas() -> void:
	var loader = _main._loader
	for nation_id in loader.unit_stock:
		var expected: Array = []
		for id in loader.unit_types:
			if (loader.unit_stock[nation_id] as Dictionary).has(id):
				expected.append(String(id))
		expected.sort()
		var got: Array = NeedLens.types(loader, String(nation_id))
		got.sort()
		if got != expected:
			_fail("%s: the lenses %s are not the stock's types %s" % [nation_id, got, expected])


## Only a build under way of the lens's type counts, and two of them in one region give the earliest opening (QA on #571).
func _check_builds_under_way() -> void:
	var ns := Programmes.new()
	ns.unit_programmes = [
		_programme("hospital", UK.STATE_BUILDING, "A", 30),
		_programme("hospital", UK.STATE_BUILDING, "A", 12),
		_programme("hospital", UK.STATE_BUILDING, "A", 40),
		_programme("hospital", UK.STATE_DONE, "B", 5),
		_programme("secondary_school", UK.STATE_BUILDING, "C", 5),
	]
	var out := NeedLens.building(ns, "hospital")
	var soonest := UnitPrice.opens_at(ns.unit_programmes[1])
	if int(out.get("A", -1)) != soonest:
		_fail("A opens at %s, not the earliest of its three builds (%d)" % [out.get("A", -1), soonest])
	if out.has("B"):
		_fail("a finished programme counts as a build under way")
	if out.has("C"):
		_fail("another type's programme counts as this lens's build")


func _programme(type_id: String, state: String, region: String, months_left: int) -> Dictionary:
	return {"type": type_id, "state": state, "rows": [{"region": region, "units": 1}], "voted": 10, "months_left": months_left}


## Build here stands on every marked row and on the open one, marked or not; Leave it only under the open, warned, marked row.
func _check_buttons_on_the_rows() -> void:
	var regions: Array = []
	for id in ["A", "B", "C"]:
		var region := Reg.new()
		region.id = id
		region.region_name = "Region " + id
		regions.append(region)
	var rows: Array = [
		{"id": "A", "region": regions[0], "figure": 1.0, "gap": 0.5, "marked": true, "opens": -1},
		{"id": "B", "region": regions[1], "figure": 1.5, "gap": 0.4, "marked": true, "opens": -1},
		{"id": "C", "region": regions[2], "figure": 2.0, "gap": 0.1, "marked": false, "opens": -1},
	]
	var by_id := {}
	for row in rows:
		by_id[row["id"]] = row
	var lens := {"national": 2.5, "band": {"A": 1, "B": 1}, "rows": rows, "by_id": by_id}
	var warned := func(_t: String, _r: String) -> bool: return true
	for open in ["C", "A"]:
		var box := VBoxContainer.new()
		NeedLensList.build(box, _main._loader, regions, lens, "hospital", open, "", _noop, _noop, warned, _noop)
		var builds := _buttons_with(box, "lens_build")
		var leaves := _buttons_with(box, "lens_leave")
		var wanted_builds := 3 if open == "C" else 2
		var wanted_leaves := 0 if open == "C" else 1
		if builds != wanted_builds:
			_fail("region %s open: Build here on %d rows, not %d" % [open, builds, wanted_builds])
		if leaves != wanted_leaves:
			_fail("region %s open: Leave it %d times, not %d" % [open, leaves, wanted_leaves])
		box.free()


func _buttons_with(box: Node, meta: String) -> int:
	return box.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return b.has_meta(meta)).size()


func _check_chip_per_type() -> void:
	var want: Array = NeedLens.types(_main._loader, _main._state.player().id).map(func(t): return NeedLens.measure_of(String(t)))
	if want.is_empty():
		_fail("premise: the played nation has no unit type")
	var got: Array = []
	for chip in _panel.find_children("*", "Button", true, false):
		if chip.has_meta("measure") and NeedLens.is_lens(String(chip.get_meta("measure"))):
			got.append(String(chip.get_meta("measure")))
	if got != want:
		_fail("the chips carry the lenses %s, the data's are %s" % [got, want])
	for fixed in ["jobless", "per_head", "change"]:
		if _chip(fixed) == null:
			_fail("the %s chip went" % fixed)


## The map marks the warning's band, and only it: not the Regions tint's 5 % and 15 %.
func _check_tint() -> void:
	var ns = _main._state.player()
	var band := Units.band(ns, _main._loader, _type)
	var marked := 0
	for region in _main._loader.regions[ns.id]:
		var id := String(region.id)
		var on: bool = _overlay.fill_of(id).a > 0.0
		if on != band.has(id):
			_fail("%s: tinted %s, in the warning's band %s" % [id, on, band.has(id)])
		if band.has(id):
			marked += 1
			if not _overlay.label_of(id).begins_with(NeedLens.BEHIND):
				_fail("%s: a marked region without its glyph ('%s')" % [id, _overlay.label_of(id)])
		elif _overlay.label_of(id) != "" and _overlay.label_of(id).begins_with(NeedLens.BEHIND):
			_fail("%s: a glyph on a region out of the band" % id)
	if marked > UK.UNIT_REGION_WORST:
		_fail("%d regions marked, the rule's most is %d" % [marked, UK.UNIT_REGION_WORST])
	if not _overlay.visible:
		_fail("the overlay is hidden with the lens up")


## Worst first; Build here on a marked row and on no unmarked, unopened one.
func _check_list() -> void:
	var ns = _main._state.player()
	var key_line: Array = _panel.find_children("*", "Label", true, false).filter(
		func(l): return (l as Label).text == NeedLens.legend_words() and not l.is_queued_for_deletion())
	if key_line.size() != 1 or (key_line[0] as Label).tooltip_text != NeedLens.legend_tip() \
			or (key_line[0] as Label).mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_fail("the list's key line carries the threshold on a hover that can be reached (%d lines)" % key_line.size())
	var rows: Array = _panel.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("lens_region"))
	if rows.size() < 2:
		_fail("the lens list has %d rows" % rows.size())
		return
	var gap := {}
	for row in NeedLens.read(ns, _main._loader, _main._loader.regions[ns.id], _type)["rows"]:
		gap[String(row["id"])] = float(row["gap"])
	for i in rows.size() - 1:
		if float(gap[rows[i].get_meta("lens_region")]) < float(gap[rows[i + 1].get_meta("lens_region")]) - 1e-9:
			_fail("the list is not worst first at row %d" % i)
	var band := Units.band(ns, _main._loader, _type)
	for r in rows:
		var id := String(r.get_meta("lens_region"))
		var door = _door(r)
		if band.has(id) != (door != null):
			_fail("%s: marked %s but Build here %s" % [id, band.has(id), door != null])
	if String(rows[0].get_meta("lens_region")) != String(band.keys()[0]):
		_fail("the first row is %s, the warning's worst is %s" % [rows[0].get_meta("lens_region"), band.keys()[0]])


func _press_build_here() -> void:
	var door = _door_of(String(_banded[0]))
	if door == null:
		_fail("no Build here on the worst region")
		return
	_press(door)


## Build here opens the build sheet on the LENS's type and that region, one unit, the register closed.
func _check_door() -> void:
	var build = _main.get_node("UnitBuildMode")
	if not build.is_open() or build.type_id != _type or build.region_id != String(_banded[0]) or build.count != 1 or _main._windows.is_open("register"):
		_fail("Build here opened %s / %s x%d, not %s / %s" % [build.type_id, build.region_id, build.count, _type, _banded[0]])
	build.close()
	_main._windows.open("region")


## A build under way in a banded region, and in one the band left out.
func _start_build() -> void:
	var ns = _main._state.player()
	var other := ""
	for region in _main._loader.regions[ns.id]:
		if not _banded.has(String(region.id)) and Units.start_capacity(_main._loader, ns.id, _type, String(region.id)) > 0.0:
			other = String(region.id)
			break
	for id in [String(_banded[0]), other]:
		ns.unit_programmes.append({"id": "t:%s" % id, "type": _type, "state": UK.STATE_BUILDING, "rows": [{"region": id, "units": 1}],
			"voted": UnitPrice.now(_main._state), "months_left": 30, "build_months": 48})
	_panel.mark_dirty()


func _check_hatch() -> void:
	var ns = _main._state.player()
	var band := Units.band(ns, _main._loader, _type)
	if not band.has(String(_banded[0])):
		_fail("premise: the region left the band with a programme counted as under way")
		return
	if not _overlay.is_hatched(String(_banded[0])):
		_fail("a banded region with a build under way is not hatched")
	for id in _banded.slice(1):
		if _overlay.is_hatched(String(id)):
			_fail("%s is hatched with no build under way" % id)
	for region in _main._loader.regions[ns.id]:
		if not band.has(String(region.id)) and _overlay.is_hatched(String(region.id)):
			_fail("%s is hatched but is not behind" % region.id)
	var row = _row_of(String(_banded[0]))
	if row == null or _door(row) != null or _opens(row) == null:
		_fail("the building region's row has Build here, or no opening year")
	elif not String(_opens(row).text).contains(str(NeedLens.opens_year(UnitPrice.opens_at(ns.unit_programmes[0])))):
		_fail("the row says '%s', not the opening year" % _opens(row).text)


## The card's Open: the lens, the region open, the tab up.
func _check_open_at() -> void:
	_main._windows.close("region")
	_panel._game.measure = "jobless"
	_panel._game.open_region = ""
	if not _panel.open_lens_at(_type, String(_banded[-1])):
		_fail("open_lens_at refused with nothing holding the screen")


func _check_open_at_landed() -> void:
	if String(_panel._game.measure) != NeedLens.measure_of(_type) or String(_panel._game.open_region) != String(_banded[-1]) \
			or not _main._windows.is_open("region"):
		_fail("open_lens_at landed on %s / %s" % [_panel._game.measure, _panel._game.open_region])
	if _overlay.selected != String(_banded[-1]):
		_fail("the region is not the map's selected one")


## An empty lens says so; the open region keeps a row even where it holds none of the type.
func _check_list_edges() -> void:
	var regions: Array = _main._loader.regions[_main._state.player().id]
	var none := {"national": 1.0, "band": {}, "rows": [], "by_id": {}}
	var box := VBoxContainer.new()
	NeedLensList.build(box, _main._loader, regions, none, _type, "", "", _noop, _noop)
	if box.find_children("*", "Label", true, false).filter(func(l): return l.text == tr("No region holds this.")).is_empty():
		box.free()
		_fail("a lens no region holds says nothing")
		return
	box.free()
	var open := String(regions[0].id)
	var kept := VBoxContainer.new()
	NeedLensList.build(kept, _main._loader, regions, none, _type, open, "", _noop, _noop)
	if kept.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("lens_region") and b.get_meta("lens_region") == open).is_empty():
		_fail("the open region has no row when it holds none of the type")
	kept.free()


## "Leave it" is the warning's other answer, on the open row, and only while the card waits.
func _check_no_leave_without_a_card() -> void:
	if _leave_button() != null:
		_fail("Leave it shows with no warning card waiting")


func _check_leave_with_a_card() -> void:
	if RegisterWarning.warning_month(_type, String(_banded[-1]), _main) < 0:
		_fail("premise: the warning's card did not arrive")
	if _leave_button() == null:
		_fail("no Leave it on the open, warned row")
		return
	# Design's take on #571: the warned row holds both answers and no row moves for it.
	var slot: Node = _leave_button().get_parent()
	if slot.get_children().filter(func(b: Node) -> bool: return b.has_meta("lens_build")).size() != 1:
		_fail("Leave it is not beside Build here in the open row")
	var places := _row_places()
	for id in _rows_before:
		if places.get(id) != _rows_before[id]:
			_fail("row %s moved for the warning: %s, was %s" % [id, places.get(id), _rows_before[id]])
	var wide: float = NeedLensList.COLUMNS[2] * UiTheme.text_scale()
	if (slot as Control).size.x > wide + 0.5:
		_fail("the two buttons take %.0f px, more than the %.0f every row keeps for them" % [(slot as Control).size.x, wide])
	_press(_leave_button())


## Region id -> (the name's y, its width) on the list as laid out.
func _row_places() -> Dictionary:
	var out := {}
	for b in _panel.find_children("*", "Button", true, false):
		if b.has_meta("lens_region") and not b.is_queued_for_deletion():
			out[String(b.get_meta("lens_region"))] = Vector2(b.global_position.y, b.size.x)
	return out


func _check_left() -> void:
	if RegisterWarning.warning_month(_type, String(_banded[-1]), _main) >= 0:
		_fail("Leave it left the warning's card waiting")
	if _leave_button() != null:
		_fail("Leave it stays on the row after it was taken")


func _leave_button():
	for b in _panel.find_children("*", "Button", true, false):
		if b.has_meta("lens_leave"):
			return b
	return null


func _chip(measure: String):
	for chip in _panel.find_children("*", "Button", true, false):
		if chip.has_meta("measure") and String(chip.get_meta("measure")) == measure:
			return chip
	return null


func _row_of(region_id: String):
	for b in _panel.find_children("*", "Button", true, false):
		if b.has_meta("lens_region") and String(b.get_meta("lens_region")) == region_id:
			return b
	return null


func _door(pick: Node):
	for b in pick.get_parent().find_children("*", "Button", true, false):
		if b.has_meta("lens_build"):
			return b
	return null


func _door_of(region_id: String):
	var row = _row_of(region_id)
	return null if row == null else _door(row)


func _opens(pick: Node):
	for l in pick.get_parent().find_children("*", "Label", true, false):
		if l.has_meta("lens_opens"):
			return l
	return null


func _press(button) -> void:
	if button == null:
		_fail("a button to press is missing")
		return
	button.pressed.emit()


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> bool:
	for f in _failures:
		printerr("FAIL: ", f)
	print("test_need_lens: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)
	return true
