extends Node

## V5.4d build sheet step 1: placing a power station. An order button opens it; a click on
## the map moves the pin and prices the place; the sheet's button orders, at once. It holds
## the screen stack's placement rank as line_mode.gd does, and a tab covers it the same way.
## While it holds it, the own regions are tinted by their connection price (station_tint.gd).

const StationLayer = preload("res://src/ui/station_layer.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const StationSheet = preload("res://src/ui/station_sheet.gd")
const StationTint = preload("res://src/ui/station_tint.gd")
const MapRegions = preload("res://src/ui/map_regions.gd")
const RegionsShell = preload("res://src/ui/regions_shell.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const Inbox = preload("res://src/ui/inbox.gd")
const Strings = preload("res://src/ui/strings.gd")
const Trends = preload("res://src/ui/trends.gd")
const Energy = preload("res://src/sim/energy.gd")
const Siting = preload("res://src/sim/siting.gd")
const Regions = preload("res://src/sim/regions.gd")
const Migration = preload("res://src/sim/migration.gd")
const Region = preload("res://src/core/region.gd")

var layer: Control
var sheet: PanelContainer
## Its own overlay, not the Regions tab's: that one's tint and visibility are the tab's to keep.
var overlay: MapRegions
## Vector2 lonlat of the picked place, null before the first click.
var pin = null

var _main
var _picked := ""
var _access: Dictionary = {}
var _weights: Dictionary = {}
var _month := -1
var _covered := false
## The pointer on the map, null once it has left: what it reads is answered again on a refresh.
var _at: Variant = null


func setup(main) -> void:
	_main = main
	main.add_child(self)


func is_open() -> bool:
	return sheet != null


func open(action_id: String) -> void:
	if _draft_holds(open.bind(action_id)):
		return
	_close_build()
	_picked = action_id
	_show()


## A line draft is asked about before a placement takes its map (line_mode.gd holds()).
func _draft_holds(then: Callable) -> bool:
	var lines = _main.get_node_or_null("LineMode")
	return lines != null and lines.holds(then)


## The placement's screen, shared with unit_build_mode.gd: the map free, the sheet on the right.
func _show() -> void:
	_main._windows.close_all()
	if not is_open():
		overlay = MapRegions.new()
		overlay.fill_alpha = StationTint.ALPHA
		_main._map_view.add_child(overlay)
		# Under the reticle, which was there first and must not be covered by a price chip.
		var reticle: Node = _main._map_view.get_node_or_null("Reticle")
		if reticle != null:
			_main._map_view.move_child(overlay, reticle.get_index())
		RegionsShell.bind(_main, overlay)
		layer = StationLayer.new()
		layer.setup(_main._map_view, null)
		_main._map_view.add_child(layer)
		sheet = _make_sheet()
		sheet.setup(_main._loader, _main._state)
		var area: Control = _main._hud.inbox.get_parent()
		area.add_child(sheet)
		layer.sheet = sheet
		sheet.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		sheet.offset_left = -Inbox.WIDTH
		_wire()
		layer.left.connect(func() -> void: _at = null)
	_covered = true  # so that the next line arms the map and takes the rank
	_cover(false)
	_clear_hud()
	_refresh()


func _make_sheet() -> PanelContainer:
	return StationSheet.new()


## The unit build sheet (unit_build_mode.gd) holds the same rank and place: closing the station
## closes it too, so every "close the station" site (main.gd, programme_file.gd, line_mode.gd)
## closes both.
func _close_build() -> void:
	var build: Node = _main.get_node_or_null("UnitBuildMode")
	if build != null and build != self:
		build.close()


func close() -> void:
	_close_build()
	if not is_open():
		return
	for node in [overlay, layer, sheet]:
		node.get_parent().remove_child(node)
		node.queue_free()
	overlay = null
	layer = null
	sheet = null
	pin = null
	_at = null
	_main._map_view.end_placement()
	# Covered, it gave the rank up already: whoever holds it now keeps it.
	if not _covered:
		_main._stack.release(ScreenStack.PLACEMENT)
	_main._hud.inbox.visible = _main._windows.open_ids().is_empty()
	_main._hud.map_legend.visible = _main._windows.open_ids().is_empty()


## What a station at `lonlat` would pay for its place; {} off the player's own ground.
func place(lonlat: Vector2) -> Dictionary:
	var id := Region.region_at_lonlat(_main._loader.region_rings, lonlat.x, lonlat.y)
	for region in _main._state.regions.get(_main._state.player_nation_id, []):
		if String(region.id) == id and sheet.source != null:
			return {"id": id, "region": String(region.region_name),
				"build": Energy.build_pct_gdp_at(_main._loader, sheet.source.id, _access, id),
				"connection": Energy.connection_multiplier(_access, id),
				"opposition": Energy.opposition_points(Siting.concentration(_weights, id), sheet.source.opposition)}
	return {}


func order() -> void:
	if pin == null or sheet.action == null:
		return
	_read_geography()
	var at := place(pin)
	var state = _main._state
	var loader = _main._loader
	# The snapshot is taken BEFORE execute(), which is what a decision delta is.
	var before := Trends.snapshot_now(state)
	var result := Energy.execute(state, state.player(), loader, loader.energy_actions, sheet.action,
		pin, String(at.get("id", "")), "", _access, _weights)
	var label := Strings.row_name("energy-actions", sheet.action)
	_main._windows.mark_all_dirty()
	if not bool(result.get("applied", false)):
		_refresh()  # what is on offer has moved
		sheet.refusal = tr("%s refused -- it is no longer on offer.") % label
		sheet.refresh()
		return
	close()
	_main._queue_effect(label, before)
	_main._map_view.queue_redraw()
	_main._update_top_bar()


func _process(_delta: float) -> void:
	if not is_open():
		return
	_cover(not _main._windows.open_ids().is_empty())
	if _covered:
		return
	_clear_hud()
	# The price and the opening are read against today, once its month has closed: a sliced month
	# moves state.month first and the sim's figures after (month_runner.gd).
	if _today() != _month and not _main._month_runner.running():
		_refresh()


## A tab opened meanwhile takes the screen; the station waits behind it. On the change only:
## begin_placement() redraws the whole map.
func _cover(covered: bool) -> void:
	if covered == _covered:
		return
	_covered = covered
	layer.visible = not covered
	sheet.visible = not covered
	overlay.visible = not covered
	if covered:
		_main._stack.release(ScreenStack.PLACEMENT)
		_main._map_view.end_placement()
		layer.release()
		layer.show_tag(Vector2.ZERO, [])
		_at = null
	else:
		_main._map_view.begin_placement()
		_main._stack.hold(ScreenStack.PLACEMENT, close)
		_month = -1  # what the tab changed is read again (_process)


func _clear_hud() -> void:
	_main._hud.inbox.visible = false
	_main._hud.map_legend.visible = false


func _today() -> int:
	return _main._state.year * 12 + _main._state.month


func _read_geography() -> void:
	var state = _main._state
	var ns = state.player()
	_access = Regions.accessibility_for(ns, state.regions.get(ns.id, []), state.region_graph)
	_weights = {}
	for region in state.regions.get(ns.id, []):
		_weights[region.id] = Migration.region_share(ns, region.id)


func _refresh() -> void:
	_month = _today()
	_read_geography()
	var loader = _main._loader
	var offered: Array = []
	var action = null
	for a in Energy.available(_main._state, _main._state.player(), loader.energy_actions):
		var terms: Dictionary = a.effects.get("energy", {})
		if String(terms.get("op", "")) == "order" and loader.energy_sources.has(String(terms.get("source_id", ""))):
			offered.append(a)
			if String(a.id) == _picked:
				action = a
	if action == null and not offered.is_empty():
		action = offered[0]
	sheet.offered = offered
	sheet.action = action
	sheet.source = null if action == null else loader.energy_sources[String(action.effects["energy"]["source_id"])]
	sheet.place = {} if pin == null else place(pin)
	# Nothing to order, nothing to tint: no click on the map would do anything.
	var ns = _main._state.player()
	var prices := {} if action == null else StationTint.read(_main._state.regions.get(ns.id, []), _access)
	# set_tint() lays the chips out and repaints; a pin move or a kind switch prices the same map.
	if prices != sheet.prices:
		sheet.prices = prices
		overlay.set_tint(StationTint.tint(prices))
	sheet.refusal = ""
	sheet.refresh()
	_retag()


## A month or a pick changes what is under a pointer that has not moved.
func _retag() -> void:
	if _at != null:
		_on_hovered(_at)


func _wire() -> void:
	sheet.kind_picked.connect(func(id: String) -> void:
		_picked = id
		_refresh())
	sheet.order_pressed.connect(order)
	sheet.cancel_pressed.connect(close)
	layer.hovered.connect(_on_hovered)
	layer.left.connect(func() -> void: layer.show_tag(Vector2.ZERO, []))
	layer.clicked.connect(_on_clicked)


## The pointer always answers: what the place costs, or why a click would do nothing.
func _on_hovered(at: Vector2) -> void:
	_at = at  # here, not on `hovered` alone: a click is a pointer position too
	if sheet.action == null:
		layer.show_tag(at, [tr("Nothing can be ordered right now.")])
		return
	var there := place(_main._map_view._screen_to_lonlat(at))
	if there.is_empty():
		layer.show_tag(at, [tr("Not in %s.") % _main._loader.nation_name(_main._state.player_nation_id)])
		return
	layer.show_tag(at, [there["region"], StationSheet.connection_words(there["connection"]),
		StationSheet.opposition_words(there["opposition"], sheet.action)])


## A click moves the pin. A refused one leaves the pin and the order as they were.
func _on_clicked(at: Vector2) -> void:
	_on_hovered(at)
	var lonlat: Vector2 = _main._map_view._screen_to_lonlat(at)
	if place(lonlat).is_empty():
		return
	pin = lonlat
	HintOnce.mark("place_on_map")
	layer.set_pin(pin)
	_refresh()
