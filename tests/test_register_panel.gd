extends SceneTree

## Headless test: godot --headless --script res://tests/test_register_panel.gd
## Non-zero exit on any failure.
##
## V5.3 c' slice 1, the construction register's order form (docs/design/v5.3-c-register.md
## section 9; the author's pick "A pour commander"): a tab under Regions where the player
## picks a unit type, how many and where, reads what the regions' figures, the money and the
## dates become, and puts the programme in the finance bill.
##
## The author's rule for it, verbatim: "i want this scalable with other data in the future".
## So every type on the sheet comes from the catalogue (data/units/): the test swaps the
## catalogue for the fixture's at run time and the sheet shows the fixture's types with no
## other change. Every figure is the sim's (Units.preview, UnitPrice.quote).
##
## Driven through the real controls a frame apart (AGENTS.md: a Control built but not shown
## fails silently).

const Units = preload("res://src/sim/units.gd")
const UnitsLoader = preload("res://src/core/loaders/units_loader.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const FinanceRowsUi = preload("res://src/ui/finance_rows.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const WindowManager = preload("res://src/ui/window_manager.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")

const FIXTURE := "res://tests/fixtures/units"

var _failures: Array[String] = []
var _main
var _panel
var _frame := 0
var _spin
var _held_stock
var _money_before := ""
var _quote_before_press := {}


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		2:
			_panel = _main._windows.content("register")
			if _panel == null:
				_fail("no window registered as 'register'")
				_finish()
				return false
			_main._windows.open("register")
		4:
			_check_types_come_from_the_catalogue()
			_check_rows_are_filled_by_need()
			_check_the_dots_are_the_sims()
			_check_the_money_is_the_quote()
			# A risk without a date is plain text with its glyph (Register in C): never the amber chip, which is a date's.
			var odds = _with_meta("odds")
			if odds == null or odds.get_parent().get_child(0) is not TextureRect or String(odds.theme_type_variation).begins_with("Chip"):
				_fail("the overrun odds are not a line with its warning glyph")
			_check_running_cost_wears_its_line()
			_check_the_table_rows_hold_their_units()
			var press = _with_meta("table")
			if press == null or press.theme_type_variation != UiTheme.PRIMARY:
				_fail("the press is not the Primary button")
			# QA's TAKE on #447: the summary line carries the stock sentence, not only its meta.
			var stock = _with_meta("stock")
			if stock == null or not String(stock.text).contains("Standing there now"):
				_fail("the picked region's stock line is missing: '%s'" % (stock.text if stock != null else ""))
		5:
			# A hand in a row's stepper: the value moves, the sheet waits for the box to be left.
			_spin = _with_meta("region_units")
			_spin.get_line_edit().grab_focus()
			_spin.value = 3
		6:
			if not is_instance_valid(_spin) or not _spin.is_inside_tree() or not _spin.get_line_edit().has_focus():
				_fail("the sheet was rebuilt under the focused stepper")
			_spin.get_line_edit().release_focus()
		7:
			# By need refills the programme's count (the rows' sum) over the regions most behind.
			_press(_fill_button("need"))
		8:
			_check_count_refills(3)
			_check_by_population_and_back()
			# A law holds the slot: the press is refused before it, and says why.
			_main._state.player().tabled_bill = {"law_id": String(_main._loader.laws[0].id), "referendum": false,
				"vote_year": 2026, "vote_month": 1, "vote_day": 31}
			_panel.mark_dirty()
		10:
			_check_refused_before_the_press()
			_main._state.player().tabled_bill = {}
			_panel.mark_dirty()
		12:
			_quote_before_press = _panel._quote(_main._state.player())
			_press(_with_meta("table"))
		14:
			_check_tabled()
			# QA T-B (b): the programme just tabled is this one, never an earlier order of itself.
			if _panel._quote(_main._state.player()) != _quote_before_press:
				_fail("once tabled, the programme is priced against itself: %s was %s" % [_panel._quote(_main._state.player()), _quote_before_press])
			# A save reads the bill back through JSON with its counts as floats (3 becomes 3.0):
			# the loaded programme is still the one held, never a second order of it.
			var ns = _main._state.player()
			_money_before = String(_with_meta("money").text)
			ns.tabled_bill = JSON.parse_string(JSON.stringify(ns.tabled_bill))
			_panel.mark_dirty()
		16:
			_check_held_after_a_load()
			_check_another_held_order_counts()
		17:
			# The region sheet's door opens the register on that region, the count placed THERE
			# (a region that is not the worst, so by need would put it elsewhere).
			_main._windows.open("region")
			var region_panel = _main._windows.content("region")
			region_panel.open_region_at(_other_region())
		19:
			_press(_with_meta("register_door"))
		21:
			_check_door_opened(_other_region())
			# A nation with no stock file is not offered the tab (a rule over data).
			var ns = _main._state.player()
			_held_stock = _main._loader.unit_stock[ns.id]
			_main._loader.unit_stock.erase(ns.id)
			# What a panel offers changes while the domain stays: the workspace closes and the next
			# tab opened is in the SAME domain (the register's), so the row is read again, not kept.
			# A load swaps in a fresh main today (GameReload.swap); this pins the row for any other path.
			_main._windows.close_all()
		22:
			_main._windows.open("finances")
		23:
			if _main._windows.tab_ids().has("register"):
				_fail("the register tab is offered to a nation with no stock file")
			_main._loader.unit_stock[_main._state.player().id] = _held_stock
			_main._windows.close_all()
		24:
			_main._windows.open("finances")
		25:
			if not _main._windows.tab_ids().has("register"):
				_fail("the register tab is missing once the stock file is back")
			# A new type is a data edit: the fixture's catalogue replaces the shipped one.
			UnitsLoader.load_units(_main._loader, FIXTURE)
			_panel.setup(_main._state, _main._loader)
			_main._windows.open("register")
		27:
			_check_types_come_from_the_catalogue()
			# The 2K card's A (the author, 2026-11-22) reverses #439 pass 2 T1: the table's sheet hugs its
			# rows and the map shows under it; the page itself still fills the band beside the bill's rail.
			root.size = Vector2i(1920, 1080)
			_main._windows.open("register")
		30:
			_check_fills_without_scrolling("register", "text 1.0")
			_check_table_hugs("text 1.0")
			_check_the_press_follows_its_sheet()
			_main._windows.open("programmes")
		32:
			_check_fills_without_scrolling("programmes", "text 1.0")
			_finish()
	return false


## Full to the foot of the dock (the sheet is the workspace), and no scroll bar for its own floor.
func _check_fills_without_scrolling(id: String, where: String) -> void:
	var page = _main._windows.frame(id)
	var scroll: ScrollContainer = page._scroll
	var content: Control = _main._windows.content(id)
	if scroll.get_v_scroll_bar().visible:
		_fail("%s at 1080, %s: the page scrolls (content %.0f in a %.0f px scroll)" % [id, where, content.get_combined_minimum_size().y, scroll.size.y])
	var dock: Rect2 = _main._windows.dock().get_global_rect()
	if page.get_global_rect().end.y < dock.end.y - 1.0 or dock.end.y < 1080.0 - WindowManager.DOCK_BOTTOM - 1.0:
		_fail("%s at 1080, %s: the page ends at %.0f, short of the dock's foot %.0f" % [id, where, page.get_global_rect().end.y, 1080.0 - WindowManager.DOCK_BOTTOM])


## The table's row (the regions' sheet and the programme's) is as tall as its content, not the band.
func _check_table_hugs(where: String) -> void:
	var rows: Array = _panel._body.get_children().filter(func(c): return c is HBoxContainer)
	if rows.size() != 1:
		_fail("register, %s: %d rows of sheets, not one" % [where, rows.size()])
		return
	var row: Control = rows[0]
	if row.size.y > row.get_combined_minimum_size().y + 1.0:
		_fail("register, %s: the table's row is %.0f px tall for %.0f of content: it stretches to the band" % [where, row.size.y, row.get_combined_minimum_size().y])


## Pass 2 T6 on #447: the programme's sheet is as tall as its own content, so its press never follows a long regions'
## table under the fold (Poland's 17 regions).
func _check_the_press_follows_its_sheet() -> void:
	var press = _with_meta("table")
	var sheet: Control = press.get_parent()
	while sheet != null and not (sheet is PanelContainer):
		sheet = sheet.get_parent()
	if sheet == null or absf(sheet.size.y - sheet.get_combined_minimum_size().y) > 1.0:
		_fail("the programme's sheet is %.0f px tall for %.0f of content: its press rides the table's height" % [sheet.size.y if sheet else -1.0, sheet.get_combined_minimum_size().y if sheet else -1.0])


func _offered() -> Array:
	var out: Array = []
	var ns = _main._state.player()
	for row in Units.catalogue(_main._loader):
		if String(row.get("payoff", "")) == "capacity" and Units.offered(_main._loader, ns.id, String(row["id"])):
			out.append(String(row["id"]))
	return out


func _check_types_come_from_the_catalogue() -> void:
	var chips := _all_with_meta("type_chip")
	var ids: Array = []
	for chip in chips:
		ids.append(String(chip.get_meta("type_chip")))
	if ids != _offered():
		_fail("type chips %s are not the catalogue's offered types %s" % [ids, _offered()])
		return
	for chip in chips:
		var row: Dictionary = Units.row(_main._loader, String(chip.get_meta("type_chip")))
		if not String(chip.text).begins_with(Strings.row_name("units", row)):
			_fail("chip '%s' does not carry its type's name" % chip.text)


func _type() -> String:
	return String(_panel.selected_type())


func _check_rows_are_filled_by_need() -> void:
	var ns = _main._state.player()
	var want: Array = Units.fill_by_need(ns, _main._loader, _type(), 1)
	if _panel.rows() != want:
		_fail("the sheet's rows %s are not by need %s" % [_panel.rows(), want])


func _check_the_dots_are_the_sims() -> void:
	var ns = _main._state.player()
	var dots = _with_meta("dots")
	if dots == null:
		_fail("no dot plot")
		return
	var placed := {}
	for r in _panel.rows():
		placed[String(r["region"])] = int(r["units"])
	var after: Dictionary = Units.preview(ns, _main._loader, _type(), placed)
	var drawn: Array = dots.data()
	var holding := 0
	for region in _main._loader.regions.get(ns.id, []):
		if Units.start_capacity(_main._loader, ns.id, _type(), region.id) > 0.0:
			holding += 1
	if drawn.size() != holding:
		_fail("the dot plot draws %d regions, %d hold the type" % [drawn.size(), holding])
	for d in drawn:
		var id := String(d["id"])
		if absf(float(d["before"]) - Units.shown_figure(ns, _main._loader, _type(), id)) > 1e-9 \
				or absf(float(d["after"]) - float(after[id])) > 1e-9:
			_fail("dot for %s is not the sim's before/after" % id)


func _check_the_money_is_the_quote() -> void:
	var ns = _main._state.player()
	var q: Dictionary = UnitPrice.quote(_main._state, ns, _main._loader, {"type": _type(), "op": "build", "rows": _panel.rows()})
	var money = _with_meta("money")
	if money == null:
		_fail("no money line")
		return
	for v in [float(q["lo_eur_m"]) / 1000.0, float(q["hi_eur_m"]) / 1000.0]:
		if not String(money.text).contains(Num.f(v, 2)):
			_fail("money line '%s' lacks the quote's %s" % [money.text, Num.f(v, 2)])
	if _with_meta("cash") == null or _with_meta("range") == null:
		_fail("the money has no range bar or no bars a year")
		return
	# Its three printed values carry their units (the chart takes them from the money formatter).
	var said := String((_with_meta("range").get_meta("chart") as Control)._get_tooltip(Vector2.ZERO))
	for v in [float(q["lo_eur_m"]) / 1000.0, float(q["hi_eur_m"]) / 1000.0]:
		if not said.contains(EffectsStrip.size_text(v, 2)):
			_fail("the price range reads '%s', not %s" % [said, EffectsStrip.size_text(v, 2)])


## Pass 2 T1 on #447: the programme never passes COUNT_MAX units, by "+" or by a stepper, and no region goes below 0.
func _check_the_ceiling() -> void:
	var regions: Array = []
	for region in _main._loader.regions.get(_main._state.player().id, []):
		if Units.start_capacity(_main._loader, _main._state.player().id, _type(), region.id) > 0.0:
			regions.append(String(region.id))
	var a := String(regions[0])
	var b := String(regions[1])
	_panel._placed = {a: _panel.COUNT_MAX - 1, b: 1}
	_panel._count = _panel.COUNT_MAX
	_panel._refresh()
	for add in _all_with_meta("region_add"):
		if not add.disabled:
			_fail("at the ceiling a '+' still adds a unit (%s)" % add.get_meta("region_add"))
			add.pressed.emit()
			break
	for st in _all_with_meta("region_units"):
		if String(st.get_meta("region_units")) == b:
			st.value = 2
	if _panel._sum() > _panel.COUNT_MAX or int(_panel._placed.get(b, 0)) < 0:
		_fail("past the ceiling: %d units, %s in %s" % [_panel._sum(), _panel._placed.get(b, 0), b])
	# An old save past the ceiling (the pre-#447 "+" could make one): a stepper edit never sends a region below 0.
	_panel._placed = {a: _panel.COUNT_MAX + 1, b: 1}
	_panel._refresh()
	for st in _all_with_meta("region_units"):
		if String(st.get_meta("region_units")) == b:
			st.value = 2
	if int(_panel._placed.get(b, 0)) < 0:
		_fail("a stepper edit past the ceiling put %d units in %s" % [_panel._placed.get(b, 0), b])


func _fill_button(mode: String) -> Button:
	for b in _all_with_meta("fill"):
		if String(b.get_meta("fill")) == mode:
			return b
	return null


## By population fills the same count by population and shows itself picked; By need takes it back.
func _check_by_population_and_back() -> void:
	_press(_fill_button("population"))
	if _panel.rows() != Units.fill_by_population(_main._state.player(), _main._loader, _type(), 3):
		_fail("By population did not fill the count by population: %s" % [_panel.rows()])
	# The picked fill shows itself (the page rebuilt at once here, as its next frame would).
	_panel._refresh()
	if not _fill_button("population").button_pressed or _fill_button("need").button_pressed:
		_fail("By population filled the rows but the toggles do not show it")
	_panel._fill(true)
	_panel._fill_mode = "need"
	# Nothing placed: no place for the programme in the bill's rail.
	var held: Dictionary = _panel._placed.duplicate()
	_panel._placed = {}
	_panel._refresh()
	if not _panel.landing().is_empty():
		_fail("with nothing placed the page still offers a landing: %s" % [_panel.landing()])
	# Pass 2 T2 on #447: the reason the press is greyed is said once.
	var said := 0
	for label in _panel.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree() and (label as Label).text == _panel.tr("Place at least one unit."):
			said += 1
	if said != 1:
		_fail("with nothing placed 'Place at least one unit.' is said %d times" % said)
	_check_the_ceiling()
	_panel._placed = held
	_panel._refresh()
	_check_the_before_after_hover()
	_panel.mark_dirty()


## QA on #604: the other regions' give-back left the page for the before/after line's hover.
func _check_the_before_after_hover() -> void:
	var lines: Array = _panel.find_children("*", "Label", true, false).filter(
		func(l): return (l as Label).is_visible_in_tree() and (l as Label).text.contains(" → "))
	var tipped := lines.filter(func(l): return (l as Label).tooltip_text.begins_with(_panel.tr("The other regions give back up to %s: the nation's figure moves only with the money on its line.").split("%s")[0]))
	if tipped.size() != 1:
		_fail("the before/after line carries the other regions' give-back on its hover: %d of %d lines" % [tipped.size(), lines.size()])
	elif (tipped[0] as Label).mouse_filter == Control.MOUSE_FILTER_IGNORE:
		_fail("and the hover can be reached")


## Diane's R4 on #443: the running cost lands on a spending line and wears that line's hue, never the accent.
func _check_running_cost_wears_its_line() -> void:
	var cash = _with_meta("cash")
	var want: Color = FinanceRowsUi.line_color(String(Units.row(_main._loader, _type())["line"]))
	if cash == null or not cash.running_color.is_equal_approx(want):
		_fail("the running cost is %s, not its line's %s" % [cash.running_color if cash != null else null, want])
	if cash != null and cash.running_color.is_equal_approx(UiTheme.accent()):
		_fail("the running cost wears the accent")


## Register in C: each region of the table holds its units on its row, in the plot's order: a stepper where the
## programme places units, a "+" where it places none; a "+" adds one unit there, by hand.
func _check_the_table_rows_hold_their_units() -> void:
	var dots = _with_meta("dots")
	var steppers := _all_with_meta("region_units")
	var adds := _all_with_meta("region_add")
	if dots == null or steppers.size() + adds.size() != dots.data().size():
		_fail("the table has %d unit controls for %d regions" % [steppers.size() + adds.size(), dots.data().size() if dots != null else -1])
		return
	var placed := {}
	for r in _panel.rows():
		placed[String(r["region"])] = true
	for st in steppers:
		if not placed.has(String(st.get_meta("region_units"))):
			_fail("a stepper on %s, where the programme places nothing" % st.get_meta("region_units"))
	# Row by row: each control's centre sits on its region's row of the plot.
	var h: float = dots.row_height()
	for i in dots.data().size():
		var id := String(dots.data()[i]["id"])
		for c in steppers + adds:
			if String(c.get_meta("region_units", c.get_meta("region_add", ""))) == id:
				var mid: float = dots.global_position.y + h * (i + 1.5)
				if absf(c.get_global_rect().get_center().y - mid) > h * 0.5:
					_fail("%s's unit control is not on its row (%.0f, row at %.0f)" % [id, c.get_global_rect().get_center().y, mid])
	var add = adds[0]
	var id := String(add.get_meta("region_add"))
	add.pressed.emit()
	if int(_panel._placed.get(id, 0)) != 1 or _panel._fill_mode != "":
		_fail("'+' on %s did not place one unit by hand (%s, %s)" % [id, _panel._placed, _panel._fill_mode])
	_panel._placed.erase(id)
	_panel._fill_mode = "need"
	_panel.mark_dirty()


func _check_count_refills(n: int) -> void:
	var total := 0
	for r in _panel.rows():
		total += int(r["units"])
	if total != n:
		_fail("count %d placed %d units" % [n, total])
	if _panel.rows() != Units.fill_by_need(_main._state.player(), _main._loader, _type(), n):
		_fail("a new count did not refill by need")


func _check_refused_before_the_press() -> void:
	var press = _with_meta("table")
	var why = _with_meta("refusal")
	if press == null or not press.disabled:
		_fail("the press is not greyed while a law holds the slot")
	if why == null or not why.visible or String(why.text) == "":
		_fail("the refusal is not said before the press")


func _check_tabled() -> void:
	var ns = _main._state.player()
	var units: Array = (ns.tabled_bill.get("finance", {}) as Dictionary).get(FinanceRows.UNITS, [])
	if units.size() != 1 or String(units[0]["type"]) != _type() or units[0]["rows"] != _panel.rows():
		_fail("the press did not table the programme: %s" % [units])
	if _with_meta("in_bill") == null:
		_fail("the sheet does not say the programme is in the finance bill")
	var press = _with_meta("table")
	if press == null or not press.disabled:
		_fail("the press stays live for a programme the bill already holds")



func _check_held_after_a_load() -> void:
	var press = _with_meta("table")
	if press == null or not press.disabled:
		_fail("after a load the press is live again for the programme the bill holds")
	var why = _with_meta("refusal")
	if why == null or not String(why.text).contains(tr("This programme is already in the finance bill.")):
		_fail("after a load the sheet does not say the programme is already held: '%s'" % ("" if why == null else why.text))
	var money = _with_meta("money")
	if money == null or String(money.text) != _money_before:
		_fail("after a load the quote counts the held programme as an earlier order: '%s' was '%s'" % ["" if money == null else money.text, _money_before])
	var line = _with_meta("in_bill")
	if line == null or String(line.text).contains(".0 "):
		_fail("the held count is printed as a float after a load")


## QA T-B (a): a DIFFERENT held order of the same type in the same regions is an earlier
## order, so the concentration surcharge rises with it.
func _check_another_held_order_counts() -> void:
	var ns = _main._state.player()
	var finance: Dictionary = ns.tabled_bill["finance"]
	var held: Array = finance[FinanceRows.UNITS]
	var alone: Dictionary = _panel._quote(ns)
	var more: Array = []
	for r in _panel.rows():
		more.append({"region": String(r["region"]), "units": int(r["units"]) + 5})
	held.append({"type": _type(), "op": "build", "rows": more})
	var with_other: Dictionary = _panel._quote(ns)
	held.pop_back()
	if alone.is_empty() or float(with_other.get("hi_eur_m", 0.0)) <= float(alone.get("hi_eur_m", 0.0)):
		_fail("another held order in the same regions does not raise the price: %s then %s" % [alone, with_other])

func _worst_region() -> String:
	var rows: Array = Units.fill_by_need(_main._state.player(), _main._loader, _offered()[0], 1)
	return String(rows[0]["region"]) if not rows.is_empty() else ""


func _other_region() -> String:
	var ns = _main._state.player()
	for region in _main._loader.regions.get(ns.id, []):
		if String(region.id) != _worst_region() and Units.start_capacity(_main._loader, ns.id, _offered()[0], region.id) > 0.0:
			return String(region.id)
	return ""


## The door opens the build sheet on that region, the register closed (V5.4 build model step 4);
## the register's own door to a region (open_for) is then pinned by hand.
func _check_door_opened(region_id: String) -> void:
	var build = _main.get_node("UnitBuildMode")
	var type_id: String = build._types_here(region_id)[0]  # no type asked: the first the region holds
	if not build.is_open() or build.region_id != region_id or build.type_id != type_id or _main._windows.is_open("register"):
		_fail("the door did not open the build sheet on %s: %s" % [region_id, build.region_id])
	build.close()
	_panel.open_for(region_id)
	_main._windows.open("register")
	if String(_panel.selected_region()) != region_id:
		_fail("the register opened on %s, not %s" % [_panel.selected_region(), region_id])
	var rows: Array = _panel.rows()
	if rows.size() != 1 or String(rows[0]["region"]) != region_id:
		_fail("open_for placed %s, not the count in %s" % [rows, region_id])


func _press(button) -> void:
	if button == null:
		_fail("button to press not found")
		return
	if button.disabled:
		_fail("button '%s' is disabled" % button.text)
		return
	button.pressed.emit()


func _all_with_meta(key: String, from: Node = null) -> Array:
	var out: Array = []
	var start: Node = from if from != null else _panel
	if start.has_meta(key) and start.is_visible_in_tree():
		out.append(start)
	for child in start.get_children():
		out.append_array(_all_with_meta(key, child))
	return out


func _with_meta(key: String):
	var found := _all_with_meta(key, _main)
	return found[0] if not found.is_empty() else null


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_register_panel: OK")
		quit(0)
	else:
		for f in _failures:
			push_error("FAIL " + f)
		quit(1)
