extends PanelContainer

## Territory -- V5.3-0 (b), the closing gate's R13 ("territory panel is useless ?")
## and the author's call 6, "Un onglet + où tombent tes décisions". The Regions and
## Cities tabs were two read-only tables of eight columns (502 words) that the map
## already drew. Now ONE tab says what the player can act on:
##   - the regions ranked by people, each row its output per head against the
##     nation's, its unemployment, and how many of the player's sites stand there;
##   - a click on a region centres the map there and opens it: its figures, the
##     player's sites each with a Go to the tab whose verbs act on it
##     (territory_sites.gd), and its three largest cities;
##   - a city (one of those, or a cross clicked on the map, any nation's) opens in
##     place (territory_city.gd), with a way back.
## The partition rows and the network line (what share of the nation the register
## names, the land and sea links) stay one click away, folded, not cut.
##
## No per-region history exists (state.history is national), so the spec's "the
## term's change" arrow is not drawn: a UI snapshot would die on a load.

signal closed

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const Regions = preload("res://src/sim/regions.gd")
const Migration = preload("res://src/sim/migration.gd")
const Num = preload("res://src/ui/num.gd")
const TerritorySites = preload("res://src/ui/territory_sites.gd")
const TerritoryCity = preload("res://src/ui/territory_city.gd")
const RegionSheet = preload("res://src/ui/region_sheet.gd")
const RegionTint = preload("res://src/ui/region_tint.gd")
const RegionState = preload("res://src/ui/region_state.gd")
const RegionAbout = preload("res://src/ui/region_about.gd")
const NeedLens = preload("res://src/ui/need_lens.gd")
const NeedLensList = preload("res://src/ui/need_lens_list.gd")

## The figure columns, px at text size 100 %: per head, jobless, sites.
const COLUMNS := [86.0, 76.0, 56.0]
const CITIES_SHOWN := 3

var _state
var _loader
var _dirty := true
var _scroll: ScrollContainer
var _pin_pending := false
var _pin_frames := 0
## main's window manager and map, for a site's Go and a region's centring (attach()).
var _windows
var _map
## What a load discards: the open region, the city, the fund's sums, the map's measure.
var _game = RegionState.new()
var _about_open := false

var _title: Label
## The toggle just pressed: its rebuild freed the focused button, so the new one
## with this key takes focus and the keyboard keeps its place.
var _refocus := ""
## Screen 6, slice 2: the map overlay this tab tints (map_regions.gd, set by regions_shell.gd).
var _overlay
## Opens the construction register on a region (regions_shell.gd sets it).
var open_register: Callable
## The need lens's Build here: the register on a unit type and a region (regions_shell.gd sets it).
var open_register_type: Callable
## Whether the warning for a type and a region still waits as a card, and the player's "Leave it" to it
## (regions_shell.gd sets both: the register's warning_left answer, from the lens's open row).
var need_warned: Callable
var leave_need: Callable
## V5.4d: opens the "New line" sheet (line_mode.gd), the same wiring.
var open_line: Callable
var _body: VBoxContainer
var _back_button: Button
var _close_button: Button


func _ready() -> void:
	# The dock is narrow for this tab (window_manager.gd DOCK_WIDTHS): the map is the screen.
	custom_minimum_size = Vector2(440, 0)  # the dock sets the height (tab_page.gd wanted_height)
	var root := PanelKit.padded(self, 16, 10)
	_title = Label.new()
	_title.theme_type_variation = UiTheme.LEAD
	root.add_child(_title)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 4)
	_scroll.add_child(_body)

	_back_button = PanelKit.sized(Button.new())
	_back_button.text = tr("All regions")
	_back_button.pressed.connect(_all_regions)
	_back_button.hide()
	root.add_child(_back_button)
	_close_button = Button.new()
	_close_button.text = tr("Close")
	_close_button.pressed.connect(func(): closed.emit())
	root.add_child(_close_button)


func setup(state, loader) -> void:
	_state = state
	_loader = loader
	_dirty = true


func attach(windows, map) -> void:
	_windows = windows
	_map = map


## Docked-tab mode: the docking frame's X is the real close (window_manager.gd's register()).
func hide_close_button() -> void:
	_close_button.hide()


## A city's detail in place, the tab already up (its "Largest cities" buttons).
func show_city(city_id: String) -> void:
	_game.city_id = city_id
	_dirty = true


## The tab's two ways in from outside it. The city's cross on the map (main.gd): the city's
## detail, the map left where the player clicked -- framing the nation would jump it away
## from the cross (the retro review's item 12). The city is set before the open, so the
## content settles before the window sizes itself, and put back if the open is refused (a
## scene holds the screen). The open's queued fit is cancelled AFTER it (map_regions.gd).
func open_city(city_id: String) -> bool:
	var before := String(_game.city_id)
	show_city(city_id)
	if not _open():
		_game.city_id = before
		return false
	if _overlay != null:
		_overlay.cancel_fit()
	return true


## A region's sheet from outside the tab (the arrival card's Open): out of any city, the sheet
## open (never toggled shut), its row in view, the map on its largest city.
func open_region_at(region_id: String) -> bool:
	_game.city_id = ""  # a hidden tab already holds none (_notification): nothing to put back
	if not _open():
		return false
	_game.open_region = region_id
	_game.fund_refusal = ""
	_refocus = region_id
	_centre_on(region_id)
	_dirty = true
	return true


func _open() -> bool:
	_windows.open("region")
	return _windows.is_open("region")


## Back from a city to the list: the open region's city centred again, else the nation framed.
func _all_regions() -> void:
	_game.city_id = ""
	_dirty = true
	if _game.open_region != "":
		_centre_on(_game.open_region)
	elif _overlay != null:
		_overlay.request_fit()


## A city opened from the map is a visit: the tab comes back on the regions, not
## on the last city clicked (a Berlin cross would otherwise answer "Territory").
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _overlay != null:
		_overlay.visible = is_visible_in_tree()
		# The map is the screen: the nation framed beside the dock each time the tab opens,
		# unless what opened it centres the map itself (map_regions.gd's request_fit()).
		if _overlay.visible:
			_overlay.request_fit()
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and _game.city_id != "":
		_game.city_id = ""
		_dirty = true


func _process(_delta: float) -> void:
	if _pin_pending:
		_pin_pending = false
		_pin_frames = 2
	if _pin_frames > 0 and _scroll != null:
		# Two frames after the refresh: the rebuilt body's minimum size lands a
		# frame after the rebuild, and a scroll set before it is undone by it.
		_pin_frames -= 1
		if _pin_frames == 0:
			_scroll.scroll_vertical = int(_body.size.y)
	if not _dirty or not is_visible_in_tree() or _state == null:
		return
	_dirty = false
	_refresh()


func mark_dirty() -> void:
	_dirty = true


## The screenshot tool's route to the bottom of the list.
func scroll_to_bottom() -> void:
	_pin_pending = true
	_dirty = true


func _refresh() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var found: Dictionary = TerritoryCity.find(_loader, _game.city_id) if _game.city_id != "" else {}
	var title := TerritoryCity.build(_body, _state, _loader, found) if not found.is_empty() else ""
	if title != "":
		_title.text = title
		_back_button.show()
		return
	_game.city_id = ""
	_back_button.hide()
	var ns = _state.player()
	var nation = _loader.nations.get(ns.id) if ns != null else null
	if nation == null:
		return
	_title.text = tr("Regions of %s") % nation.nation_name
	var regions: Array = _loader.regions.get(ns.id, [])
	var access: Dictionary = Regions.accessibility_for(ns, regions, _state.region_graph)
	var sites: Dictionary = TerritorySites.by_region(ns, _loader)
	# A lens the nation no longer offers (a load swaps the nation) gives way to the default.
	if NeedLens.is_lens(_game.measure) and not NeedLens.types(_loader, ns.id).has(NeedLens.type_of(_game.measure)):
		_game.measure = "jobless"
	_chips(ns)
	var type_id := NeedLens.type_of(_game.measure)
	# One pass over the sim's figures for the list, the tint and the hatch (need_lens.gd).
	var lens: Dictionary = NeedLens.read(ns, _loader, regions, type_id) if NeedLens.is_lens(_game.measure) else {}
	if not lens.is_empty():
		NeedLensList.build(_body, _loader, regions, lens, type_id, _game.open_region, _refocus, _pick, open_register_type, need_warned, _leave)
		if _refocus != "about":
			_refocus = ""
	else:
		_body.add_child(_column_heads())
		for region in worst_first(_state, ns, regions, access):
			_body.add_child(_region_line(ns, regions, region, access, (sites.get(region.id, []) as Array).size()))
			if region.id == _game.open_region:
				_body.add_child(_opened(ns, regions, region, access, sites.get(region.id, [])))
	_about(ns, regions)
	if _overlay != null:
		_overlay.set_tint(NeedLens.tint(lens, regions) if not lens.is_empty() else RegionTint.rows(_state, ns, regions, access, _game.measure))
		_overlay.set_hatch(NeedLens.hatched(lens) if not lens.is_empty() else [])
		_overlay.select(_game.open_region)


## The map's measure, one chip each; the 12-month chip waits until the sample holds two months.
func _chips(ns) -> void:
	var row := PanelKit.buttons(_body)
	PanelKit.plain_line(row, tr("Map"), PanelKit.Tone.DIM).autowrap_mode = TextServer.AUTOWRAP_OFF
	var held := not (RegionTint.changes(_state.player(), _loader.regions.get(_state.player().id, []))["here"] as Dictionary).is_empty()
	for measure in RegionTint.MEASURES:
		var chip := PanelKit.sized(Button.new())
		chip.text = RegionTint.label(measure)
		PanelKit.toggle(chip)
		chip.button_pressed = measure == _game.measure
		chip.set_meta("measure", measure)
		chip.disabled = measure == "change" and not held
		chip.tooltip_text = tr("No change yet: the regions are sampled once a month.") if chip.disabled else ""
		chip.pressed.connect(func() -> void: _game.measure = measure; _dirty = true)
		row.add_child(chip)
	# One lens per unit type the nation's data offers (need_lens.gd): never a fixed list.
	for type_id: String in NeedLens.types(_loader, ns.id):
		var chip := PanelKit.sized(Button.new())
		var measure := NeedLens.measure_of(type_id)
		chip.text = NeedLens.label(_loader, type_id)
		PanelKit.toggle(chip)
		chip.button_pressed = measure == _game.measure
		chip.set_meta("measure", measure)
		chip.tooltip_text = tr("Where the %s figure is furthest behind the nation's: %s.") % [chip.text, NeedLens.unit_text(_loader, type_id)]
		chip.pressed.connect(func() -> void: _game.measure = measure; _dirty = true)
		row.add_child(chip)


func _leave(type_id: String, region_id: String) -> void:
	if leave_need.is_valid():
		leave_need.call(type_id, region_id)
	_dirty = true


## The warning card's Open (register_warning.gd): the Regions tab on that type's lens, the region open
## and centred on the map. False when the tab will not open (a scene holds the screen).
func open_lens_at(type_id: String, region_id: String) -> bool:
	if not NeedLens.types(_loader, _state.player().id).has(type_id):
		return false
	# A refused open leaves the tab as it was: open_region_at clears the city and the fund's refusal first.
	var before: Array = [_game.measure, _game.city_id, _game.fund_refusal]
	_game.measure = NeedLens.measure_of(type_id)
	if open_region_at(region_id):
		return true
	_game.measure = before[0]
	_game.city_id = before[1]
	_game.fund_refusal = before[2]
	return false


## The map's click (regions_shell.gd): open the region's sheet without moving the map.
func open_region(region_id: String) -> void:
	_game.city_id = ""
	_game.open_region = region_id
	_game.fund_refusal = ""
	_dirty = true


## Screen 6: the regions worst first, by the problem's own ratio (Regions.problem, the worse
## of jobless and output per head against the nation); ties keep the data's order. The
## map's rail reads the same order, so the worst region is named first wherever it is read.
static func worst_first(state, ns, regions: Array, access: Dictionary) -> Array:
	var sited: Dictionary = state.project_sited_pct.get(ns.id, {})
	var keyed: Array = []
	for i in regions.size():
		var region = regions[i]
		var ratio := float(Regions.problem(ns, regions, region.id, access, sited, Migration.region_share(ns, region.id))["ratio"])
		keyed.append([ratio, i, region])
	keyed.sort_custom(func(a, b) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for k in keyed:
		out.append(k[2])
	return out


func _column_heads() -> HBoxContainer:
	var row := HBoxContainer.new()
	var name := _cell(tr("Region"), UiTheme.MICRO, 0.0)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	var tips := [tr("Output per head, against the nation's."), tr("Unemployment."),
		tr("Your public works, plants and campaign sites here.")]
	var words := [tr("Per head"), tr("Jobless"), tr("Sites")]
	for i in COLUMNS.size():
		var cell := _cell(words[i], UiTheme.MICRO, COLUMNS[i])
		cell.tooltip_text = tips[i]
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(cell)
	return row


## One region: its name a button that opens it, then its figures. The output per
## head is said against the nation's (+62 %, -19 %), so the laggards read as minus
## signs down one column. A region with no site of the player's shows a blank.
func _region_line(ns, regions: Array, region, access: Dictionary, site_count: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	var pick := Button.new()
	pick.text = String(region.region_name)
	pick.theme_type_variation = UiTheme.SUBROW_BUTTON
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.toggle_mode = true
	pick.button_pressed = region.id == _game.open_region
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.clip_text = true
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pick.tooltip_text = pick.text
	pick.pressed.connect(_pick.bind(String(region.id)))
	if _refocus == String(region.id):
		_refocus = ""
		pick.call_deferred("grab_focus")
	row.add_child(pick)
	var index: float = Regions.gdp_per_head_index(ns, regions, region.id, Migration.region_share(ns, region.id))
	var sited: Dictionary = _state.project_sited_pct.get(ns.id, {})
	# A region within half a point of the nation reads "0%", never "-0%" or "+0%".
	var against := (index - 1.0) * 100.0
	row.add_child(_cell("%s%%" % (Num.fs(against, 0) if absf(against) >= 0.5 else "0"), "", COLUMNS[0]))
	row.add_child(_cell("%s%%" % Num.f(Regions.unemployment_pct(ns, regions, region.id, access, sited), 1), "", COLUMNS[1]))
	row.add_child(_cell(str(site_count) if site_count > 0 else "", "", COLUMNS[2]))
	return row


## A region opened: the map centred on its largest city; its figures; the player's
## sites there, each with a Go; its largest cities, each opening in place.
func _pick(region_id: String) -> void:
	_game.open_region = "" if _game.open_region == region_id else region_id
	_game.fund_refusal = ""
	_refocus = region_id
	if _game.open_region != "":
		_centre_on(region_id)
	_dirty = true


## The map on the region's largest city; a framing queued this frame is dropped.
func _centre_on(region_id: String) -> void:
	var city = _largest_city(region_id) if _map != null else null
	if city == null:
		return
	if _overlay != null:
		_overlay.cancel_fit()
	_map.center_on_lonlat(city.lonlat.x, city.lonlat.y)


func _opened(ns, regions: Array, region, access: Dictionary, sites: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	# Screen 6: one sheet -- what is wrong, who speaks for it, what is happening, the fund.
	RegionSheet.build(self, box, ns, region, regions, access)
	if not sites.is_empty():
		PanelKit.heading(box, tr("Your sites here"))
		for site in sites:
			var row := HBoxContainer.new()
			row.name = "Site_%d" % box.get_child_count()  # i18n: ok a node name, found by tests
			row.add_theme_constant_override("separation", PanelKit.BUTTON_SEPARATION)
			box.add_child(row)
			# The words take the row and wrap there. In a buttons() flow a wrapping label is a letter wide, and the
			# button was drawn over it.
			var words := PanelKit.plain_line(row, String(site["label"]), PanelKit.Tone.PLAIN)  # i18n: row-ok built through Strings in territory_sites.gd
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var go := PanelKit.button(tr("Go"), PanelKit.Size.S)
			go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			go.disabled = _windows == null
			go.pressed.connect(func() -> void: _windows.open(String(site["tab"])))
			row.add_child(go)
	PanelKit.heading(box, tr("Largest cities"))
	var row := PanelKit.buttons(box)
	for city in _cities_by_size(ns, region).slice(0, CITIES_SHOWN):
		var open := PanelKit.sized(Button.new())
		open.text = String(city.city_name)
		open.pressed.connect(show_city.bind(String(city.id)))
		row.add_child(open)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_child(box)
	return margin


## The partition and the network, folded (region_about.gd draws the rows).
func _about(ns, regions: Array) -> void:
	var toggle := PanelKit.sized(Button.new())
	toggle.text = tr("About these figures")
	PanelKit.toggle(toggle)
	toggle.button_pressed = _about_open
	toggle.pressed.connect(func() -> void: _about_open = not _about_open; _refocus = "about"; _dirty = true)
	PanelKit.buttons(_body).add_child(toggle)
	if _refocus == "about":
		_refocus = ""
		toggle.call_deferred("grab_focus")
	if not _about_open:
		return
	RegionAbout.rows(_body, _state, ns, regions)


func _cities_by_size(ns, region) -> Array:
	var cities: Array = region.cities.duplicate()
	cities.sort_custom(func(a, b) -> bool:
		return Migration.city_population(ns, region.id, a.id) > Migration.city_population(ns, region.id, b.id))
	return cities


func _largest_city(region_id: String):
	var ns = _state.player()
	for region in _loader.regions.get(ns.id, []):
		if region.id == region_id and not region.cities.is_empty():
			return _cities_by_size(ns, region)[0]
	return null


func _cell(text: String, variation: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size.x = width * UiTheme.text_scale()
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label

