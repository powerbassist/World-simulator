extends SceneTree

## V5.4 build model step 4: "Build here" for hospitals and schools opens the build sheet with
## the map free, and tables in the finance bill what the register would. Driven a frame at a time.

const DateText = preload("res://src/ui/date_text.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const MapRegions = preload("res://src/ui/map_regions.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const Units = preload("res://src/sim/units.gd")
const RegisterPanel = preload("res://src/ui/register_panel.gd")
const NeedLens = preload("res://src/ui/need_lens.gd")
const Num = preload("res://src/ui/num.gd")
const UK = preload("res://src/sim/units_constants.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")

var _failures: Array[String] = []
var _main
var _frame := 0
var _mode: Node
var _home := ""
var _other := ""
var _quote: Dictionary = {}


func _init() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_mode = _main.get_node("UnitBuildMode")
			_home = _region("Lyon")
			_other = _region("Paris")
			_main._windows.open("region")
			_main._windows.content("region").open_region_at(_home)
		5:
			_door().pressed.emit()
		7:
			_check(_mode.is_open(), "Build here opens the build sheet")
			_check(_main._windows.open_ids().is_empty() and not _main._hud.inbox.visible, "the map is free, the register closed, the sheet in the inbox's place")
			_check(_main._stack.top() == ScreenStack.PLACEMENT and _main._map_view.is_placing(), "on the placement rank")
			_check(_mode.region_id == _home and _mode.count == 1 and _mode.type_id != "", "on that region, one unit: %s %d" % [_mode.region_id, _mode.count])
			_check(_mode.overlay.selected == _home, "the region is ringed")
			for meta in ["place", "opening", "estimate", "range", "odds", "now", "after", "legend"]:
				_check(_node(meta) != null, "the sheet shows %s" % meta)
			_check(_node("in_bill") == null, "nothing in the bill yet, nothing said of it")
			var key_line := _node("legend") as Control
			_check(key_line != null and key_line.tooltip_text == NeedLens.legend_tip()
				and key_line.tooltip_text.contains(Num.f(UK.UNIT_REGION_BAND * 100.0, 0)) and key_line.mouse_filter != Control.MOUSE_FILTER_IGNORE,
				"the legend's threshold rides its hover, and the hover can be reached: '%s'" % (key_line.tooltip_text if key_line != null else "-"))
			_check_tint()
			# One money unit, the smallest sum's: a single hospital reads in millions throughout.
			var money := _words(_mode.sheet).replace("\u00a0", " ")
			_check(_words(_node("estimate")).replace("\u00a0", " ").contains("m €") and not money.contains("bn €"),
				"one unit's sums share millions: %s" % money)
			_frame_on("Lyon")
		9:
			_hover("ITA", "Turin")
			_check(_mode.layer.tag_text() == ["Not in France."], "foreign ground answers: %s" % [_mode.layer.tag_text()])
			_click("ITA", "Turin")
			_check(_mode.is_open() and _mode.region_id == _home and _order_button() != null and not _order_button().disabled,
				"a refused click moves nothing and uses nothing up")
			_hover("FRA", "Lyon")
			_check_tag(_home, "The region you picked.")
			_hover("FRA", "Paris")
			_check_tag(_other, "Click to move it here.")
			_click("FRA", "Paris")
			_check(_mode.region_id == _other and _mode.overlay.selected == _other, "a click moves the programme")
			_check(_mode.layer.tag_text().back() == "The region you picked.", "and the tag under the pointer says so: %s" % [_mode.layer.tag_text()])
			_click("FRA", "Lyon")
			# A click no motion came before (a tab just closed): the tag stays with that spot.
			_hover("FRA", "Lyon")
			for pressed in [true, false]:
				_button_at(_screen("FRA", "Paris"), pressed)
			var unmoved: Array = _mode.layer.tag_text()
			_check(unmoved.back() == "The region you picked." and _mode.region_id == _other, "a click with no motion before it: %s" % [unmoved])
			# A pan ends under a still pointer: a month turn then reads that place.
			_button_at(_screen("FRA", "Paris"), true)
			var move := InputEventMouseMotion.new()
			move.position = _screen("FRA", "Paris") + Vector2(40, 0)
			var end: Vector2 = move.position
			_mode.layer._gui_input(move)
			_button_at(end, false)
			_mode._refresh()
			_check(_mode._at == end and _mode.layer.tag_text().back() == "The region you picked.", "a pan leaves the tag under the pointer: %s %s" % [_mode._at, end])
			_main._map_view.pan_by(Vector2(-40, 0))
			_click("FRA", "Lyon")
			_plus().grab_focus()
			_step(1)
		11:
			_check(_mode.count == 2, "+ adds a unit")
			_check(_main.get_viewport().gui_get_focus_owner() == _plus(), "and the rebuilt + keeps the keyboard")
			# The sheet's figures are the register's own quote for the same order.
			var register = _main._windows.content("register")
			register.open_for_type(_mode.type_id, _home)
			register.place(_home, 2)
			_quote = register._quote(_main._state.player())
			_check(not _quote.is_empty() and _mode.sheet.quote["estimate_eur_m"] == _quote["estimate_eur_m"] and _mode.sheet.quote["odds"] == _quote["odds"],
				"the sheet quotes what the register would: %s / %s" % [_mode.sheet.quote, _quote])
			var now: float = _mode.sheet.now
			_check(_mode.sheet.after != now, "the figure once it opens differs from today's")
			_check(is_equal_approx(_mode.sheet.after, float(Units.preview(_main._state.player(), _main._loader, _mode.type_id, {_home: 2})[_home])),
				"and is the sim's preview")
			_check_need()
			_check_no_need()
		12:
			# QA on #593: a mouse click leaves no keyboard on the rebuilt "+", so Space is the clock's alone.
			_main.get_viewport().gui_release_focus()
			_mouse_click(_plus())
			_check(_mode.count == 3, "premise: a real click on + adds a unit: %d" % _mode.count)
			_main._holds.release("programme")
			var paused: bool = _main._clock.paused
			_key_through_the_viewport(KEY_SPACE)
			_check(_mode.count == 3 and _main._clock.paused != paused, "after a click Space is the clock alone: %d units, paused %s" % [_mode.count, _main._clock.paused])
			_key_through_the_viewport(KEY_SPACE)
			_step(-1)
			_order_button().pressed.emit()
		14:
			_check(_held() == [{"region": _home, "units": 2}], "the bill holds the programme: %s" % [_held()])
			_check_closed("a tabled programme")
			_mode.open_units(_type_held(), _home)
			_step(1)
		16:
			# The same count again is a fresh order: it adds, and the sheet prices the whole of it.
			_check(_mode.count == 2 and not _order_button().disabled and _says("refusal") == "", "the same count again is live: '%s'" % _says("refusal"))
			_check(_says("in_bill").contains("2 units"),
				"a reopened sheet says what the bill holds here: '%s'" % _says("in_bill"))
			_check_summed(2, 4)
			_step(1)
			_check(_says("in_bill").contains("units here"), "a live order says what the bill holds: '%s'" % _says("in_bill"))
			# Two in the bill and three ordered open five.
			_check_after(5)
			_check_summed(3, 5)
			_check_under_way()
			# The tag reads the region under the pointer: its own bill units and this order's.
			for at in [["Paris", _other, 3], ["Lyon", _home, 5]]:
				_hover("FRA", at[0])
				_check(_mode.layer.tag_text().has(_once_open(at[1], at[2])), "the tag over %s: %s" % [at[0], _mode.layer.tag_text()])
			_hover("FRA", "Lyon")
			_step(-1)
			_check(_mode.layer.tag_text().has(_once_open(_home, 4)), "a step under a resting pointer re-reads the tag: %s" % [_mode.layer.tag_text()])
			_step(1)
			_check_the_tag_follows_the_month()
			_step(-1)
			# A refused order closes nothing and leaves the bill as it was.
			# (A law holds the slot, so the bill itself refuses; the greyed button cannot be pressed.)
			var ns = _main._state.player()
			var bill: Dictionary = ns.tabled_bill
			var law := {"law_id": String(_main._loader.laws[0].id), "referendum": false, "vote_year": 2026, "vote_month": 1, "vote_day": 31}
			ns.tabled_bill = law.duplicate()
			_mode.order()
			_check(_mode.is_open() and _says("refusal") != "" and ns.tabled_bill == law,
				"a refused order keeps the sheet and the bill: '%s' %s" % [_says("refusal"), ns.tabled_bill])
			ns.tabled_bill = bill
			_key(KEY_ESCAPE)
			_check_closed("Escape")
			_mode.open_units(_type_held(), _home, 3)
			_check(_mode.sheet.warning_month == 3, "premise: opened from a warning")
			_click("FRA", "Paris")
			_check(_mode.sheet.warning_month == -1 and _node("leave") == null, "moving to another region drops the warning's line")
			_click("FRA", "Lyon")
			_mode.sheet.kind_picked.emit(_mode.type_id)
			_check(_mode.sheet.warning_month == 3 and _node("leave") != null, "back on the warned region, and its own pill, the warning still shows")
			_mode.close()
			_mode.open_units("", _home)
			# The regions furthest behind and furthest ahead read so, in the lens's direction.
			var gaps: Dictionary = Units.gaps(_main._state.player(), _main._loader, _mode.type_id)
			var ids: Array = gaps.keys()
			ids.sort_custom(func(a, b): return gaps[a] > gaps[b])
			for pair in [[ids.front(), "behind the nation"], [ids.back(), "ahead of the nation"]]:
				_mode.region_id = String(pair[0])
				_mode._refresh()
				var words := " ".join(_node("now").find_children("*", "Label", true, false).map(func(l): return l.text))
				_check(words.contains(pair[1]), "Here today on %s says '%s', not '%s'" % [pair[0], words, pair[1]])
			_mode.region_id = _home
			_mode._refresh()
			# An empty quote draws the place and no price, without an error.
			_mode.sheet.quote = {}
			_mode.sheet.refresh()
			_check(_node("estimate") == null and _node("now") != null, "no quote, no cost block")
			# Ten lycees: the estimate passes 0.1 bn, the running cost does not, and all read in millions.
			var held_type: String = _mode.type_id
			_mode.type_id = "upper_secondary_school"
			_mode.count = 10
			_mode._refresh()
			_check(_mode.type_id == "upper_secondary_school", "premise: the region builds a lycee: %s" % _mode.type_id)
			var union := _words(_node("union")).replace("\u00a0", " ")
			_check(float(_mode.sheet.quote["estimate_eur_m"]) >= 200.0 and union.contains("m \u20ac") and not union.contains("bn"),
				"the Union's part shares the sheet's money unit: %s / %s" % [union, _mode.sheet.quote["estimate_eur_m"]])
			# No running cost sets no unit: the other sums keep theirs.
			_mode.sheet.quote = _mode.sheet.quote.duplicate()
			_mode.sheet.quote["running_eur_m_year"] = 0.0
			_mode.sheet.quote["estimate_eur_m"] = 3.0
			_mode.sheet.refresh()
			var price := _words(_node("estimate")).replace("\u00a0", " ")
			_check(price.contains("m \u20ac") and not price.contains("bn"), "no running cost, the estimate still in millions: %s" % price)
			_mode.type_id = held_type
			_mode._refresh()
			# The picked region: the lens's red when marked, else the accent, its figure kept.
			var ns_now = _main._state.player()
			var band: Dictionary = Units.band(ns_now, _main._loader, _mode.type_id)
			for id in Units.gaps(ns_now, _main._loader, _mode.type_id):
				_mode.region_id = String(id)
				_mode._refresh()
				var fill: Color = _mode.overlay.fill_of(id)
				var tone: Color = UiTheme.BAD if band.has(id) else UiTheme.accent()
				_check(fill == Color(tone.r, tone.g, tone.b, MapRegions.FILL_ALPHA) and _mode.overlay.label_of(id) != "",
					"picked %s, %s: %s '%s'" % [id, "marked" if band.has(id) else "not marked", fill, _mode.overlay.label_of(id)])
			# The ceiling and the floor: the button goes off and the keyboard stays on the sheet.
			_mode.count = RegisterPanel.COUNT_MAX - 1
			_mode._refresh()
			_plus().grab_focus()
			_step(1)
			_check(_plus().disabled, "+ is off at the programme's ceiling")
			_check(_focused_step() == -1, "the keyboard moves to - when + goes off: %d" % _focused_step())
			_mode.count = 2
			_mode._refresh()
			_minus().grab_focus()
			_step(-1)
			_check(_focused_step() == 1, "the keyboard moves to + when - goes off: %d" % _focused_step())
			# A region holding no type leaves nothing of the last one behind.
			var home: String = _mode.region_id
			_mode.sheet.refusal = "stale"
			_mode.region_id = "nowhere"
			_mode._refresh()
			_check(_mode.sheet.refusal == "" and _mode.sheet.quote.is_empty() and _node("refusal") == null, "an empty sheet says nothing of the last one")
			_mode.region_id = home
			_mode.close()
			_mode.open_units("", _home)
			_mode.sheet.cancel_pressed.emit()
			_check_closed("Cancel")
			# One placement at a time: a station closes it, and it closes a station.
			_mode.open_units("", _home)
			_main._station.open(String(_main._loader.energy_actions[0].id))
			_check(not _mode.is_open() and _main._station.is_open(), "an order for a station closes the build sheet")
			_mode.open_units("", _home)
			_check(_mode.is_open() and not _main._station.is_open(), "and Build here closes the station sheet")
			_main.get_node("LineMode").open()
			_check(not _mode.is_open(), "a new line closes it too")
			# A line of two points is asked about, and the sheet then opens as it was asked for.
			var lines = _main.get_node("LineMode")
			for city_name in ["Lyon", "Paris"]:
				lines.draft.add_city(_city_id(city_name))
			_mode.open_units(_mode.type_id, _home, 3)
			_check(not _mode.is_open() and lines.is_open() and lines.draft.points.size() == 2, "Build here over a line asks first")
			lines._confirm.find_child("Confirm", true, false).pressed.emit()
			_check(not lines.is_open() and _mode.is_open() and _mode.region_id == _home and _mode.sheet.warning_month == 3,
				"Drop the line opens the sheet that was asked for")
			# A second order adds to the held row, one row of five, priced once for five.
			var ns_kept = _main._state.player()
			var kept: Dictionary = ns_kept.tabled_bill.duplicate(true)
			_mode.open_units(_type_held(), _home)
			_step(1)
			_step(1)
			var ordered: int = _mode.count
			_order_button().pressed.emit()
			var divides := "it divides on %s." % DateText.day_long(int(ns_kept.tabled_bill["vote_day"]), int(ns_kept.tabled_bill["vote_month"]))
			var cards: Array = _main._hud.inbox._notes.values().map(func(c): return String(c["body"]))
			_check(cards.any(func(b: String) -> bool: return b.begins_with("%d units of " % ordered) and b.ends_with(divides)),
				"the sheet closed without a word on what went into the bill: %s" % [cards])
			var rows: Array = ns_kept.tabled_bill["finance"][FinanceRows.UNITS]
			_check(rows.size() == 1 and rows[0]["rows"] == [{"region": _home, "units": 5}] and not _mode.is_open(),
				"a second order adds to the held row: %s" % [rows.map(func(r): return r["rows"])])
			var five: Dictionary = UnitPrice.quote(_main._state, ns_kept, _main._loader, {"type": _type_held(), "op": UK.OP_BUILD, "rows": [{"region": _home, "units": 5}]})
			_check(float(rows[0]["quote"]["estimate_eur_m"]) == float(five["estimate_eur_m"]), "and is quoted once for the five: %s / %s" % [rows[0]["quote"]["estimate_eur_m"], five["estimate_eur_m"]])
			ns_kept.tabled_bill = kept
			_check_other_places(kept)
			_mode.open_units("", _home)
			_main._hud.sidebar.navigate.emit("economy")
		17:
			_check(_mode.is_open() and not _mode.sheet.visible and _main._stack.top() < ScreenStack.PLACEMENT, "it waits behind a tab")
			_check(_node("in_bill") != null, "premise: the bill holds units here")
			_main._state.player().tabled_bill = {}
			_main._windows.close_all()
		18:
			_check(_mode.sheet.visible and _node("in_bill") == null, "uncovered, the sheet reads the bill again")
			_main._windows.open("economy")
		19:
			_main._hud.sidebar.navigate.emit(_main._hud.sidebar.INBOX)
		21:
			_check_closed("the Inbox entry")
			_finish()
			return true
	return false


## The bill holds `held` units here and `count` are ordered: the sheet's quote and its figure
## once open both read the sum, and it says so.
func _check_summed(count: int, whole: int) -> void:
	var alone := {"type": _mode.type_id, "op": UK.OP_BUILD, "rows": [{"region": _home, "units": whole}]}
	var want: Dictionary = UnitPrice.quote(_main._state, _main._state.player(), _main._loader, alone)
	_check(_mode.count == count and _mode.sheet.priced == whole, "premise: the sheet prices %d: %d / %d" % [whole, _mode.sheet.count, _mode.sheet.priced])
	_check(float(_mode.sheet.quote["estimate_eur_m"]) == float(want["estimate_eur_m"]), "the quote is the whole order's: %s / %s" % [_mode.sheet.quote["estimate_eur_m"], want["estimate_eur_m"]])
	_check(_tip("covers").contains(str(whole)), "and the Cost heading says on hover it covers all %d: '%s'" % [whole, _tip("covers")])
	# The blocs and the Union line read the whole order too, not this order alone.
	_check(int(_mode.sheet._programme()["rows"][0]["units"]) == whole, "the sheet's blocs and Union read all %d units" % whole)
	_check_after(whole)


## Two units already BUILDING here count like the bill's two: the figure once it opens does not fall when the bill
## passes and its programme goes to building, and the tag reads the same figure as the sheet.
func _check_under_way() -> void:
	var ns = _main._state.player()
	var bill: Dictionary = ns.tabled_bill
	ns.tabled_bill = {}
	UnitBuild.open(_main._state, ns, _main._loader, {"type": _mode.type_id, "op": UK.OP_BUILD, "rows": [{"region": _home, "units": 2}]})
	_mode._refresh()
	_check_after(_mode.count + 2)
	_hover("FRA", "Lyon")
	_check(_mode.layer.tag_text().has(_once_open(_home, _mode.count + 2)), "the tag counts the builds under way: %s" % [_mode.layer.tag_text()])
	# QA: a build under way in ANOTHER region, and a CLOSURE under way here, count for nothing here.
	ns.unit_programmes.pop_back()
	UnitBuild.open(_main._state, ns, _main._loader, {"type": _mode.type_id, "op": UK.OP_BUILD, "rows": [{"region": _other, "units": 2}]})
	_mode._refresh()
	_check_after(_mode.count)
	ns.unit_programmes.pop_back()
	var cap := float(Units.unit_capacity(_main._loader, _main._state.player_nation_id, _mode.type_id))
	var closing := UnitBuild.open(_main._state, ns, _main._loader, {"type": _mode.type_id, "op": UK.OP_DEMOLISH, "rows": [{"region": _home, "capacity": cap}]})
	_check(closing.get("op") == UK.OP_DEMOLISH, "QA premise: a closure under way: %s" % [closing.get("op")])
	_mode._refresh()
	_check_after(_mode.count)
	ns.unit_programmes.pop_back()
	ns.tabled_bill = bill
	_mode._refresh()


## A held row over two regions is not this place: the order is a second row, priced alone. An
## empty bill is the first order, unchanged.
func _check_other_places(kept: Dictionary) -> void:
	var ns = _main._state.player()
	var type := _type_held()
	ns.tabled_bill = {}
	_mode.open_units(type, _home)
	_check(_node("in_bill") == null and _node("covers") == null and _mode.sheet.priced == 0, "an empty bill: nothing held, nothing summed")
	_order_button().pressed.emit()
	_check(_held() == [{"region": _home, "units": 1}], "the first order is the row itself: %s" % [_held()])
	ns.tabled_bill = {}
	var two := {"type": type, "op": UK.OP_BUILD, "rows": [{"region": _home, "units": 1}, {"region": _other, "units": 1}]}
	_check(bool(FinanceBill.table(_main._state, _main._loader, {FinanceRows.UNITS: [two]}).get("tabled", false)), "premise: a row over two regions is tabled")
	_mode.open_units(type, _home)
	_check(_mode.sheet.priced == 0 and _node("covers") == null, "a row over two regions is not summed into: %s" % _mode.sheet.priced)
	var alone1: Dictionary = UnitPrice.quote(_main._state, ns, _main._loader, {"type": type, "op": UK.OP_BUILD, "rows": [{"region": _home, "units": 1}]})
	_check(float(_mode.sheet.quote["estimate_eur_m"]) == float(alone1["estimate_eur_m"]), "QA2 two-region: quote is the order alone: %s / %s" % [_mode.sheet.quote["estimate_eur_m"], alone1["estimate_eur_m"]])
	ns.tabled_bill = {}
	var oth := {"type": type, "op": UK.OP_BUILD, "rows": [{"region": _other, "units": 3}]}
	_check(bool(FinanceBill.table(_main._state, _main._loader, {FinanceRows.UNITS: [oth]}).get("tabled", false)), "premise: other region tabled")
	_mode.open_units(type, _home)
	_check(_mode.sheet.priced == 0 and float(_mode.sheet.quote["estimate_eur_m"]) == float(alone1["estimate_eur_m"]), "QA2 other region held: quote alone: %s / %s priced %s" % [_mode.sheet.quote["estimate_eur_m"], alone1["estimate_eur_m"], _mode.sheet.priced])
	ns.tabled_bill = {}
	FinanceBill.table(_main._state, _main._loader, {FinanceRows.UNITS: [two]})
	_mode.open_units(type, _home)
	_order_button().pressed.emit()
	var rows: Array = ns.tabled_bill["finance"][FinanceRows.UNITS]
	_check(rows.size() == 2 and rows[0]["rows"].size() == 2 and rows[1]["rows"] == [{"region": _home, "units": 1}],
		"it stays a second row: %s" % [rows.map(func(r): return r["rows"])])
	ns.tabled_bill = kept


## Once it opens is better than today whichever way the figure reads, beds and pupils per teacher
## alike, and no units is today.
func _check_need() -> void:
	var held: String = _mode.type_id
	var seen: Array = []
	for type in _mode._types_here(_home):
		_mode.type_id = type
		_mode._refresh()
		var better: String = String(_main._loader.unit_types[type]["figure"]["better"])
		seen.append(better)
		_check((_mode.sheet.after < _mode.sheet.now) == (better == "lower") and _mode.sheet.after != _mode.sheet.now,
			"%s, %s is better: %s then %s" % [type, better, _mode.sheet.now, _mode.sheet.after])
		_check(_mode.sheet.gap_after < _mode.sheet.gap, "%s: the gap closes, %s then %s" % [type, _mode.sheet.gap, _mode.sheet.gap_after])
		var words := " ".join(_node("after").find_children("*", "Label", true, false).map(func(l): return l.text))
		_check(words.contains(NeedLens.gap_words(_mode.sheet.gap_after)), "%s says the gap once it opens: '%s'" % [type, words])
		var none: Dictionary = Units.need(_main._state.player(), _main._loader, type, _home, 0)
		_check(none["figure_after"] == none["figure"] and none["gap_after"] == none["gap"], "%s, no units is today: %s" % [type, none])
	_check(seen.has("higher") and seen.has("lower"), "premise: both ways round: %s" % [seen])
	_mode.type_id = held
	_mode._refresh()


## A month turns under a resting pointer: the tag reads what the month brought.
func _check_the_tag_follows_the_month() -> void:
	var ns = _main._state.player()
	_hover("FRA", "Lyon")
	ns.unit_programmes.append({"type": _mode.type_id, "state": UK.STATE_BUILDING, "voted": 0, "months_left": 12, "rows": [{"region": _home, "units": 1}]})
	_main._state.month += 1
	_mode._process(0.0)
	var said: Array = _mode.layer.tag_text()
	_check(said.any(func(l): return String(l).begins_with("A build under way opens in")), "the resting pointer reads the new month: %s" % [said])
	_main._state.month -= 1
	ns.unit_programmes.pop_back()
	_mode._refresh()


func _city_id(city_name: String) -> String:
	for region in _main._loader.regions["FRA"]:
		for city in region.cities:
			if String(city.city_name) == city_name:
				return String(city.id)
	_fail("no city %s" % city_name)
	return ""


## The tag's line for a region once `units` are open there.
func _once_open(region_id: String, units: int) -> String:
	var need: Dictionary = Units.need(_main._state.player(), _main._loader, _mode.type_id, region_id, units)
	return "Once it opens: %s · %s" % [Num.f(float(need["figure_after"]), 2), NeedLens.gap_words(float(need["gap_after"]))]


## No read from the sim: no figure row on the sheet and none under the pointer, never a zero.
func _check_no_need() -> void:
	_mode._needs[_home] = {}
	_hover("FRA", "Lyon")
	var said: Array = _mode.layer.tag_text()
	_check(said.size() > 2 and not said.any(func(l): return String(l).begins_with("Once it opens")),
		"no read, the tag keeps today's alone: %s" % [said])
	var national: Dictionary = _main._loader.unit_national[_main._state.player_nation_id]
	var held: float = float(national[_mode.type_id])
	national[_mode.type_id] = 0.0
	_mode._refresh()
	_hover("FRA", "Lyon")
	_check(_node("now") == null and _node("after") == null and _node("place") != null, "no read, the sheet hides its figure rows")
	national[_mode.type_id] = held
	_mode._refresh()


func _check_after(units: int) -> void:
	var want := float(Units.preview(_main._state.player(), _main._loader, _mode.type_id, {_home: units})[_home])
	_check(is_equal_approx(_mode.sheet.after, want), "once it opens counts %d units: %s / %s" % [units, _mode.sheet.after, want])


## The lens's tint behind the sheet: the sim's band marked, every holding region figured.
func _check_tint() -> void:
	var ns = _main._state.player()
	var band: Dictionary = Units.band(ns, _main._loader, _mode.type_id)
	var figures: Dictionary = Units.preview(ns, _main._loader, _mode.type_id, {})
	_check(not band.is_empty() and band.size() < figures.size(), "premise: some regions are behind, not all: %d" % band.size())
	for id in Units.gaps(ns, _main._loader, _mode.type_id):
		_check(_mode.overlay.label_of(id).ends_with(Num.f(float(figures[id]), 2)), "a figure on %s: '%s'" % [id, _mode.overlay.label_of(id)])
		_check((_mode.overlay.fill_of(id).a > 0.0) == (band.has(id) or id == _mode.region_id), "%s tinted only when behind or picked" % id)
	var at: String = band.keys()[0]
	ns.unit_programmes.append({"type": _mode.type_id, "state": UK.STATE_BUILDING, "voted": 0, "months_left": 12, "rows": [{"region": at, "units": 1}]})
	_mode._refresh()
	_check(_mode.overlay.is_hatched(at), "a build under way is striped")
	_hover_region(at)
	var said: Array = _mode.layer.tag_text()
	_check(said.has("A build under way opens in %d." % NeedLens.opens_year(int(_mode._lens["by_id"][at]["opens"]))),
		"the tag says when the build under way opens: %s" % [said])
	ns.unit_programmes.pop_back()
	_mode._refresh()
	_check(not _mode.overlay.is_hatched(at), "and only while it is under way")


func _hover_region(region_id: String) -> void:
	for region in _main._loader.regions["FRA"]:
		if String(region.id) == region_id:
			_hover("FRA", String(region.cities[0].city_name))


## The tag: the region, its figure, how far from the nation, what a click does.
func _check_tag(region_id: String, act: String) -> void:
	var ns = _main._state.player()
	var figure := float(Units.preview(ns, _main._loader, _mode.type_id, {})[region_id])
	var words: String = NeedLens.gap_words(float(Units.gaps(ns, _main._loader, _mode.type_id)[region_id]))
	var lines: Array = _mode.layer.tag_text()
	_check(lines[1] == "%s %s" % [Num.f(figure, 2), _mode.sheet.unit_text] and lines[2] == words and lines.has(_once_open(region_id, _mode.count)) and lines.back() == act,
		"the tag over %s: %s" % [region_id, lines])


func _words(node: Node) -> String:
	var out := []
	if node is Label:
		out.append(node.text)
	for label in node.find_children("*", "Label", true, false):
		out.append(label.text)
	return " ".join(out)


func _check_closed(after: String) -> void:
	var overlays: Array = _main._map_view.get_children().filter(func(c): return c.get_script() == MapRegions)
	_check(not _mode.is_open() and overlays.size() == 1 and not _main._map_view.is_placing() and _main._stack.top() < ScreenStack.PLACEMENT,
		"%s clears the sheet, the ring and the rank" % after)


func _held() -> Array:
	var rows: Array = (_main._state.player().tabled_bill.get("finance", {}) as Dictionary).get(FinanceRows.UNITS, [])
	return [] if rows.is_empty() else rows[0]["rows"]


func _type_held() -> String:
	return String(_main._state.player().tabled_bill["finance"][FinanceRows.UNITS][0]["type"])


func _region(city_name: String) -> String:
	for region in _main._loader.regions["FRA"]:
		for city in region.cities:
			if String(city.city_name) == city_name:
				return String(region.id)
	_fail("no city %s" % city_name)
	return ""


func _door() -> Button:
	for node in _main._windows.content("region").find_children("*", "Button", true, false):
		if node.has_meta("register_door") and not node.is_queued_for_deletion():
			return node
	_fail("the region sheet has no Build here")
	return Button.new()


func _node(meta: String) -> Node:
	for node in _mode.sheet.find_children("*", "", true, false):
		if node.has_meta(meta) and not node.is_queued_for_deletion():
			return node
	return null


## A removed standing sentence now rides a tooltip: its host must be hoverable.
func _tip(meta: String) -> String:
	var node := _node(meta) as Control
	return node.tooltip_text if node != null and node.mouse_filter != Control.MOUSE_FILTER_IGNORE else ""


func _says(meta: String) -> String:
	var node := _node(meta)
	return node.text if node is Label else ""


func _order_button() -> Button:
	return _node("order") as Button


func _step(by: int) -> void:
	for node in _mode.sheet.find_children("*", "Button", true, false):
		if not node.is_queued_for_deletion() and int(node.get_meta("step", 0)) == by:
			node.pressed.emit()
			return
	_fail("no step button %d" % by)


func _plus() -> Button:
	return _stepper(1)


func _minus() -> Button:
	return _stepper(-1)


func _stepper(by: int) -> Button:
	for node in _mode.sheet.find_children("*", "Button", true, false):
		if not node.is_queued_for_deletion() and int(node.get_meta("step", 0)) == by:
			return node
	_fail("no step button %d" % by)
	return Button.new()


func _focused_step() -> int:
	var focused: Control = _main.get_viewport().gui_get_focus_owner()
	return 0 if focused == null else int(focused.get_meta("step", 0))


func _lonlat(nation: String, city_name: String) -> Vector2:
	for region in _main._loader.regions[nation]:
		for city in region.cities:
			if String(city.city_name) == city_name:
				return city.lonlat
	_fail("no city %s" % city_name)
	return Vector2.ZERO


func _screen(nation: String, city_name: String) -> Vector2:
	var at := _lonlat(nation, city_name)
	return _main._map_view.lonlat_to_screen(at.x, at.y)


func _frame_on(city_name: String) -> void:
	var map = _main._map_view
	map.zoom_by(5.0 / map._zoom, _screen("FRA", city_name))
	map.pan_by(Vector2(map.size.x * 0.4, map.size.y * 0.5) - _screen("FRA", city_name))


func _hover(nation: String, city_name: String) -> void:
	var move := InputEventMouseMotion.new()
	move.position = _screen(nation, city_name)
	_mode.layer._gui_input(move)


func _button_at(at: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = at
	_mode.layer._gui_input(click)


func _click(nation: String, city_name: String) -> void:
	_hover(nation, city_name)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = _screen(nation, city_name)
		_mode.layer._gui_input(click)


func _mouse_click(button: Button) -> void:
	var point: Vector2 = button.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = point
		click.global_position = point
		_main.get_viewport().push_input(click, true)


func _key_through_the_viewport(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		_main.get_viewport().push_input(key, true)


func _key(keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = true
	_main._unhandled_input(key)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fail(what)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	for f in _failures:
		printerr("FAIL: ", f)
	print("test_unit_build_sheet: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)
