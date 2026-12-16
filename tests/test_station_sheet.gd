extends SceneTree

## V5.4d build sheet step 1: the power-station sheet. An order opens it, a click on the map
## places the pin and prices the place, and only its button orders. Driven a frame at a time.

const ScreenStack = preload("res://src/ui/screen_stack.gd")
const Energy = preload("res://src/sim/energy.gd")
const Num = preload("res://src/ui/num.gd")
const SaveManager = preload("res://src/core/save_manager.gd")
const MapRegions = preload("res://src/ui/map_regions.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const StationSheet = preload("res://src/ui/station_sheet.gd")

const PLACE_HINT := "Click the map to place it."

var _failures: Array[String] = []
var _main
var _frame := 0
var _station: Node
var _plants := 0
var _draws := 0
var _pin := Vector2.ZERO
var _phase := "station"
var _since := 0
var _quiet := 0
var _chip := ""
var _tint_draws := 0


func _init() -> void:
	# A profile that has been told nothing: the sheet's how-to is said once (HintOnce).
	HintOnce.config_path = "user://test_station_sheet_hints.cfg"
	DirAccess.remove_absolute(HintOnce.config_path)
	HintOnce.forget()
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		3:
			_station = _main._station
			_plants = _main._state.player().plants.size()
			_main._windows.open("energy")
		4:
			_main._energy_panel.order_armed.emit(_action_id())
		6:
			_check(_station.is_open(), "an order opens the station sheet")
			_check(_main._stack.top() == ScreenStack.PLACEMENT, "on the placement rank")
			_check(_main._map_view.is_placing(), "the map says it is placing")
			_check(_main._windows.open_ids().is_empty() and not _main._hud.inbox.visible, "the map is clear, the sheet in the inbox's place")
			_check(_order().disabled, "no order before a place is picked")
			_check(_hint_shown(), "the sheet says how to place, before any place is picked")
			_check(not HintOnce.seen("place_on_map"), "and the hint is not spent by being shown")
			_check_the_tint()
			_frame_on("Lyon")
		8:
			_hover("ITA", "Turin")
			_check(_station.layer.tag_text() == ["Not in France."], "foreign ground answers at the pointer: %s" % [_station.layer.tag_text()])
			_click("ITA", "Turin")
			_check(_station.pin == null, "and takes no pin")
			_check(_station.is_open() and _main._state.player().plants.size() == _plants, "and does not use up the order")
			_hover("FRA", "Lyon")
			var tag: Array = _station.layer.tag_text()
			_check(tag.size() == 3 and String(tag[1]).begins_with("Grid connection"), "the pointer prices the place before the click: %s" % [tag])
			# One figure for the region: its chip, the tag at the pointer and the sheet's line.
			_chip = _station.overlay.label_of(_station.place(_lonlat("FRA", "Lyon"))["id"])
			_check(_chip.ends_with("%") and String(tag[1]).contains(_chip), "the tag says the chip's figure: '%s' in '%s'" % [_chip, tag[1]])
			_click("FRA", "Lyon")
			_check(_station.pin != null, "a click at home sets the pin")
			_check(HintOnce.seen("place_on_map"), "the first place is the gesture that ends the hint")
			_check(_main._state.player().plants.size() == _plants, "the click orders nothing")
		9:
			_check(not _hint_shown(), "the hint is gone once a place is picked")
			_check(not _order().disabled, "the button orders now")
			_tag_stays_clear(_station.layer, _station.sheet, "the station's tag")
			_check(_says("connection").contains(_chip), "the sheet says the chip's figure: '%s' in '%s'" % [_chip, _says("connection")])
			for meta in ["place", "connection", "opposition", "opening"]:
				_check(_says(meta) != "", "the sheet says %s" % meta)
			# The figure is the sim's quote for the pinned place, never the UI's own product.
			var quote := Energy.build_pct_gdp_at(_main._loader, _station.sheet.source.id, _station._access, _station.place(_station.pin)["id"])
			_check(_says("build").begins_with(Num.f(quote, 3)), "the build figure is the place's quote: '%s', want %s" % [_says("build"), Num.f(quote, 3)])
			_pin = _station.pin
			_click("FRA", "Paris")
			_check(_station.pin != _pin, "another click moves the pin")
			_pin = _station.pin
			_click("ITA", "Turin")
			_check(_station.pin == _pin, "a refused click keeps the pin")
			# The sidebar answers: the tab opens and the sheet waits behind it.
			_main._hud.sidebar.navigate.emit("economy")
		11:
			_check(not _main._windows.open_ids().is_empty(), "a sidebar click opens its tab while a station is being placed")
			_check(not _station.sheet.visible and _main._stack.top() < ScreenStack.PLACEMENT, "the sheet waits behind the tab")
			_check(not _station.overlay.visible, "and so does its tint")
			_main._windows.open("region")
			_check(_shown_tints() == 1, "the Regions tab over a waiting station shows its own tint alone: %d" % _shown_tints())
			_main._windows.close_all()
		13:
			_check(_station.sheet.visible and _station.pin == _pin, "and comes back with its pin")
			_check(_station.overlay.visible and _shown_tints() == 1, "and its tint")
			_main._map_view.draw.connect(func() -> void: _draws += 1)
			_station.overlay.draw.connect(func() -> void: _tint_draws += 1)
			# What a pin move or a kind switch does: the same prices, so nothing to repaint.
			_station._refresh()
		23:
			# A redraw costs about 73 ms: standing by with the sheet up must not ask for one.
			_check(_draws <= 1, "the map is not redrawn every frame: %d draws in 10 frames" % _draws)
			_check(_tint_draws == 0, "a refresh with the same prices does not repaint the tint: %d draws" % _tint_draws)
			_refuse_then_recover()
			_nothing_to_order()
			_check_the_tag_follows_the_month()
			_order().pressed.emit()
		25:
			var plants: Dictionary = _main._state.player().plants
			_check(plants.size() == _plants + 1, "the button orders the station at once")
			_check(plants.values().any(func(p): return Vector2(p["lon"], p["lat"]).is_equal_approx(_pin)), "at the pin")
			_check(not _station.is_open() and _main._stack.top() == ScreenStack.MAP and not _main._map_view.is_placing(), "and the sheet goes")
			_check_no_tint("a placed order")
			_main._energy_panel.order_armed.emit(_action_id())
		27:
			_key(KEY_ESCAPE)
			_check(not _station.is_open(), "Escape closes the sheet")
			_check_no_tint("Escape")
			_main._energy_panel.order_armed.emit(_action_id())
			_station.sheet.cancel_pressed.emit()
			_check(not _station.is_open(), "Cancel closes the sheet")
			_check_no_tint("Cancel")
			_main._energy_panel.order_armed.emit(_action_id())
		29:
			_main._hud.sidebar.navigate.emit(_main._hud.sidebar.INBOX)
			_check(not _station.is_open(), "the Inbox entry gives the inbox its place back")
			_lines().open()
		31:
			_check(_lines().is_open(), "premise: a line is being drawn")
			# The sidebar's ruling is one guard, so the line draft gets it too.
			_main._hud.sidebar.navigate.emit("economy")
		33:
			_check(not _main._windows.open_ids().is_empty() and _lines().is_open(), "a sidebar click opens its tab over a line draft")
			_check(not _lines().sheet.visible and _main._stack.top() < ScreenStack.PLACEMENT, "the draft waits behind the tab")
			_main._windows.close_all()
		35:
			_check(_lines().sheet.visible and _main._stack.top() == ScreenStack.PLACEMENT, "and comes back")
			_tag_stays_clear(_lines().layer, _lines().sheet, "the line's tag")
			_check_a_draft_is_asked_about()
			_main._energy_panel.order_armed.emit(_action_id())
		37:
			_check(not _lines().is_open() and _station.is_open(), "an order closes the line draft")
			_check(_main._stack.top() == ScreenStack.PLACEMENT, "and holds the rank")
			_main._windows.open("energy")
		39:
			# A line opened while the station waits behind a tab.
			_lines().open()
		41:
			_check(_lines().is_open() and not _station.is_open(), "a new line closes the waiting station")
			_check(_main._stack.top() == ScreenStack.PLACEMENT, "and holds the rank")
			_main._hud.sidebar.navigate.emit(_main._hud.sidebar.INBOX)
			_check(not _lines().is_open(), "the Inbox entry puts a line draft away too")
			_main._energy_panel.order_armed.emit(_action_id())
		43:
			# One list answers the click and takes the charge: the state's.
			var state = _main._state
			var lonlat := _lonlat("FRA", "Lyon")
			var home: String = _station.place(lonlat)["id"]
			var regions: Dictionary = state.regions
			state.regions = regions.duplicate()
			state.regions[state.player_nation_id] = regions[state.player_nation_id].filter(func(r): return r.id != home)
			_check(_station.place(lonlat).is_empty(), "the place is read from the game's own regions")
			state.regions = regions
			# Closing a covered station must not drop the rank another mode holds.
			_main._windows.open("energy")
		45:
			_main._stack.hold(ScreenStack.PLACEMENT, func() -> void: pass)
			_station.close()
			_check(_main._stack.top() == ScreenStack.PLACEMENT, "closing a covered station leaves the rank to its holder")
			_main._stack.release(ScreenStack.PLACEMENT)
			_main._windows.close_all()
			_main._energy_panel.order_armed.emit(_action_id())
		47:
			_main._windows.open("energy")
		49:
			_main._hud.sidebar.navigate.emit(_main._hud.sidebar.INBOX)
		51:
			_check(not _station.is_open(), "the Inbox entry puts away a station waiting behind a tab")
			_check(_main._hud.inbox.visible and _main._hud.inbox.is_slid(), "and slides the inbox over that tab")
			_main._windows.close_all()
			_main._energy_panel.order_armed.emit(_action_id())
		53:
			# A month closing in real time: state.month moves at its start, the sim's figures
			# after. Every order is refused on the old figures; the new month's allow some.
			_main._state.player().deficit_pct_gdp = 99.0
			_start_month()
		_ when _frame > 54 and _phase == "station":
			if _closed():
				var offered: Array = _station.sheet.offered.map(func(a): return a.id)
				var open_now: Array = Energy.available(_main._state, _main._state.player(), _main._loader.energy_actions).filter(
					func(a): return a.effects.get("energy", {}).get("op", "") == "order").map(func(a): return a.id)
				_check(_station.sheet.visible and not open_now.is_empty(), "premise: the new month allows an order")
				_check(offered == open_now, "the sheet offers what the closed month allows: %s, sim %s" % [offered, open_now])
				_lines().open()
				_phase = "line"
				_since = _frame
		_ when _phase == "line" and _frame == _since + 3:
			_start_month()
		_ when _phase == "line" and _frame == _since + 5:
			_check(_main._month_runner.running(), "premise: the month is still closing")
			_check(_lines()._month != _today(), "the line sheet waits for the month to close")
			_phase = "line closing"
		_ when _phase == "line closing":
			if _closed():
				_check(_lines()._month == _today(), "and is rebuilt once it has")
				_main._energy_panel.order_armed.emit(_action_id())
				_phase = "load"
				_since = _frame
		_ when _phase == "load" and _frame == _since + 2:
			# A load builds a new main (game_reload.gd): no station of the old game survives it.
			_check(SaveManager.save_game(_main._state, _main._clock, "station_sheet_test") == "", "premise: saved")
			var old: Node = _station
			_main = _main._on_load_requested("station_sheet_test")
			_check(_main._station != old and not _main._station.is_open() and not old.is_inside_tree(), "a load leaves no station behind")
			_finish()
			return true
	return false


## Placing tints every own region by its connection price, and nothing else; a dearer place is
## a darker one; the sheet's legend gives the two ends.
func _check_the_tint() -> void:
	var overlay = _station.overlay
	_check(overlay != null and overlay.visible and _shown_tints() == 1, "placing tints the map")
	var home: Array = _main._state.regions[_main._state.player_nation_id]
	var cheap := ""
	var dear := ""
	for region in home:
		var id := String(region.id)
		_check(overlay.fill_of(id).a > 0.0 and overlay.label_of(id).ends_with("%"), "%s is tinted with its price: '%s'" % [id, overlay.label_of(id)])
		if cheap == "" or _multiplier(id) < _multiplier(cheap):
			cheap = id
		if dear == "" or _multiplier(id) > _multiplier(dear):
			dear = id
	_check(overlay.fill_of(dear).get_luminance() < overlay.fill_of(cheap).get_luminance(), "the dearer place is the darker one")
	_check(_shown("legend_low") == overlay.label_of(cheap) and _shown("legend_high") == overlay.label_of(dear),
		"the legend's ends are the cheapest and dearest chips: %s %s" % [_shown("legend_low"), _shown("legend_high")])


func _multiplier(region_id: String) -> float:
	return Energy.connection_multiplier(_station._access, region_id)


## Nothing to order: no tint over a map where no click does anything, and the pointer says why.
func _nothing_to_order() -> void:
	var ns = _main._state.player()
	var deficit: float = ns.deficit_pct_gdp
	ns.deficit_pct_gdp = 99.0
	_station._refresh()
	var home: String = _station.place(_pin).get("id", "")
	_check(_station.sheet.action == null, "premise: nothing can be ordered")
	_check(_station.overlay.label_of(home) == "" and _station.overlay.fill_of(home).a == 0.0, "no tint without an order")
	_hover("FRA", "Lyon")
	_check(_station.layer.tag_text() == ["Nothing can be ordered right now."],
		"the pointer still answers: %s" % [_station.layer.tag_text()])
	ns.deficit_pct_gdp = deficit
	_station._refresh()


## A month turns under a resting pointer: the tag reads the new figures, and a pointer that
## has left gets no tag back.
func _check_the_tag_follows_the_month() -> void:
	var ns = _main._state.player()
	var deficit: float = ns.deficit_pct_gdp
	_hover("FRA", "Lyon")
	_check(_station.layer.tag_text().size() == 3, "premise: the place is priced: %s" % [_station.layer.tag_text()])
	ns.deficit_pct_gdp = 99.0
	_next_month()
	_check(_station.layer.tag_text() == ["Nothing can be ordered right now."],
		"the resting pointer reads the new month: %s" % [_station.layer.tag_text()])
	_station.layer.left.emit()
	ns.deficit_pct_gdp = deficit
	_next_month()
	_check(_station.layer.tag_text().is_empty(), "a pointer that left gets no tag back: %s" % [_station.layer.tag_text()])


func _next_month() -> void:
	_main._state.month += 1
	_station._process(0.0)
	_main._state.month -= 1
	_station._month = _today()


## A line with two points is never dropped unasked: an order asks the line tool's own question.
func _check_a_draft_is_asked_about() -> void:
	_draw_two_points()
	_main._windows.open("energy")
	_main._energy_panel.order_armed.emit(_action_id())
	_check(not _station.is_open() and _lines().is_open() and _lines().draft.points.size() == 2, "an order over a line asks first")
	var card = _lines()._confirm
	_check(card != null and card.visible, "with the line tool's own card")
	_card_button("Cancel").pressed.emit()
	_check(not card.visible and not _station.is_open() and _lines().is_open() and _main._windows.open_ids().is_empty(),
		"Keep drawing gives the line its map back")
	# Escape and Cancel both put the card away, so both give the map back.
	_main._windows.open("energy")
	_main._energy_panel.order_armed.emit(_action_id())
	_key(KEY_ESCAPE)
	_check(not card.visible and not _station.is_open() and _lines().is_open() and _main._windows.open_ids().is_empty(),
		"Escape on the card gives the line its map back")
	# A later Escape asks again; dropping then must not open the order that was turned down.
	_lines().escape()
	_card_button("Confirm").pressed.emit()
	_check(not _lines().is_open() and not _station.is_open(), "and a later drop opens no order")
	_draw_two_points()
	_main._energy_panel.order_armed.emit(_action_id())
	_card_button("Confirm").pressed.emit()
	_check(not _lines().is_open() and _station.is_open(), "Drop the line goes on to the order")
	_station.close()
	_lines().open()


func _draw_two_points() -> void:
	_lines().open()
	for city_name in ["Lyon", "Paris"]:
		_lines().draft.add_city(_city_id(city_name))
	_check(_lines().draft.points.size() == 2, "premise: two points")


func _city_id(city_name: String) -> String:
	for region in _main._loader.regions["FRA"]:
		for city in region.cities:
			if String(city.city_name) == city_name:
				return String(city.id)
	_fail("no city %s" % city_name)
	return ""


func _card_button(which: String) -> Button:
	return _lines()._confirm.find_child(which, true, false)


## The station's tint overlay is gone from the map; the Regions tab's own stays, hidden.
func _check_no_tint(after: String) -> void:
	var overlays: Array = _main._map_view.get_children().filter(func(c): return c.get_script() == MapRegions)
	_check(overlays.size() == 1 and _shown_tints() == 0 and _station.overlay == null, "%s clears the tint: %d overlays, %d shown" % [after, overlays.size(), _shown_tints()])


func _shown_tints() -> int:
	return _main._map_view.get_children().filter(func(c): return c.get_script() == MapRegions and c.visible).size()


## The text a figure piece of the sheet was given (figure_unit.gd keeps it as "shown").
func _shown(meta: String) -> String:
	for node in _station.sheet.find_children("*", "", true, false):
		if node.has_meta(meta) and not node.is_queued_for_deletion():
			return String(node.get_meta("shown", ""))
	return ""


## An order the sim refuses (the deficit has passed the reactor's limit) uses nothing up.
func _refuse_then_recover() -> void:
	var ns = _main._state.player()
	var deficit: float = ns.deficit_pct_gdp
	var seq: int = ns.plant_seq
	var offsets: Dictionary = ns.bloc_offset.duplicate()
	ns.deficit_pct_gdp = 7.0
	_order().pressed.emit()
	_check(ns.plants.size() == _plants and ns.plant_seq == seq and ns.bloc_offset == offsets, "a refused order charges nothing")
	_check(_station.is_open() and _station.pin == _pin and _main._map_view.is_placing(), "and is still being placed")
	_check(_main._stack.top() == ScreenStack.PLACEMENT, "on the same rank")
	_check(_says("refusal") != "", "and the sheet says why")
	ns.deficit_pct_gdp = deficit
	_station._refresh()  # what a new month does
	_check(String(_station.sheet.action.id) == _action_id(), "and the picked order is still the one armed")


## Real time reaching the 1st: the month runner takes it over several frames.
func _start_month() -> void:
	var clock = _main._clock
	clock.set_process(false)
	clock.set_speed(1)
	while clock.day < clock._days_in_month(clock.month, clock.year):
		clock.advance_one_day()
	clock.paused = false
	clock._process(1.0 / clock.SPEED_DAYS_PER_SECOND[0])
	_check(_main._month_runner.running(), "premise: the month is sliced")
	_quiet = 0


## The month closed, and the sheets have had a frame to see it.
func _closed() -> bool:
	if _main._month_runner.running():
		return false
	_quiet += 1
	return _quiet >= 3


func _today() -> int:
	return _main._state.year * 12 + _main._state.month


## The pointer just left of the sheet: the tag flips to the pointer's left, never under it.
func _tag_stays_clear(layer: Control, sheet: Control, what: String) -> void:
	var edge := sheet.get_global_rect().position.x
	layer.show_tag(Vector2(edge - 30.0, 300.0) - layer.global_position, ["A tag wider than thirty pixels of room"])
	var right: float = layer._tag.get_global_rect().end.x
	_check(right <= edge, "%s ends at %d, the sheet starts at %d" % [what, right, edge])
	layer.show_tag(Vector2.ZERO, [])


func _action_id() -> String:
	return String(_main._loader.energy_actions[0].id)


func _lines() -> Node:
	return _main.get_node("LineMode")


func _order() -> Button:
	for node in _station.sheet.find_children("*", "Button", true, false):
		if node.has_meta("order") and not node.is_queued_for_deletion():
			return node
	_fail("the sheet has no order button")
	return Button.new()


func _says(meta: String) -> String:
	for node in _station.sheet.find_children("*", "Label", true, false):
		if node.has_meta(meta) and not node.is_queued_for_deletion():
			return node.text
	return ""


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
	map.pan_by(Vector2(map.size.x * 0.4, map.size.y * 0.6) - _screen("FRA", city_name))


func _hover(nation: String, city_name: String) -> void:
	var move := InputEventMouseMotion.new()
	move.position = _screen(nation, city_name)
	_station.layer._gui_input(move)


func _click(nation: String, city_name: String) -> void:
	_hover(nation, city_name)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = _screen(nation, city_name)
		_station.layer._gui_input(click)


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


func _hint_shown() -> bool:
	for node in _station.sheet.find_children("*", "Label", true, false):  # i18n: ok a class name
		if (node as Label).text == PLACE_HINT:
			return true
	return false


func _finish() -> void:
	_check_the_opposition_words()
	DirAccess.remove_absolute(HintOnce.config_path)
	for f in _failures:
		printerr("FAIL: ", f)
	print("test_station_sheet: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


## The local price is said as approval points (a bloc offset unit is APPROVAL_SPAN of them), and as little when it
## rounds to none.
func _check_the_opposition_words() -> void:
	var order := {"effects": {"bloc_offset": {"business": -0.02, "students": -0.01}}}
	var said := StationSheet.opposition_words(0.35, order)
	_check(said == "Against it locally: Business, Students (\u221214 approval in each group).", "0.35 of offset reads as '%s'" % said)
	var little := StationSheet.opposition_words(0.01, order)
	_check(little == "Little local opposition.", "under half a point reads as '%s'" % little)
	var welcome := StationSheet.opposition_words(-0.35, order)
	_check(welcome == "Little local opposition.", "a negative price reads as opposition: '%s'" % welcome)
