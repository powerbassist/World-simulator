extends PanelContainer

## The layer switcher and its legend -- U5c. One plate: three toggles, the active
## layer's ramp read out as swatch-and-label rows, and a line naming whatever is
## under the cursor.
##
## Placed bottom-left above the portrait card rather than in the clock cluster
## next to the minimap, which is where it spatially belongs. The cluster reserved
## its box at a fixed size a session early and tests/test_minimap.gd asserts that
## nothing grows it; putting a switcher in there would mean deliberately
## re-reserving that box and rewriting the one assertion whose whole purpose is
## to catch exactly that. Not worth a corner.
##
## Not a floating window either: a layer switcher you have to open a window to
## reach is a mode the player forgets they are in, and the legend has to be on
## screen while the colours are being read or it is not a legend.
##
## Proposes, never commands -- the same shape clock_cluster.gd states. The active
## layer lives on map_view.gd; this file emits an id and is told what to show.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const MapLayers = preload("res://src/ui/map_layers.gd")
const MapNet = preload("res://src/ui/map_net.gd")
const Roster = preload("res://src/core/roster.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")

signal layer_selected(layer_id: String)
## V5.4b. A network row's switch: proposes, never commands, like layer_selected.
signal network_toggled(row_id: String, on: bool)

const SWATCH_SIZE := Vector2(22, 12)
## The land-cover row's strip of the five classes' colours, in place of a line sample.
const COVER_STRIP := Vector2(44, 12)

const SAMPLE_SIZE := Vector2(22, 12)

## Wide enough that the hover readout's longest form -- "NLD  11.1% of FRA's
## demand" -- does not resize the plate as the cursor crosses the map. A legend
## that changes width while being read is furniture moving under the player.
const MIN_WIDTH := 196

var _buttons := {}          ## layer id -> Button
var _network_buttons := {}  ## network row id -> CheckBox
var _stops: VBoxContainer
var _network: VBoxContainer
var _cover_check: CheckBox
var _cover_label: Label
var _caption: Label
var _readout: Label
var _layer := MapLayers.POLITICAL


func _ready() -> void:
	theme_type_variation = UiTheme.PLATE
	custom_minimum_size.x = MIN_WIDTH

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)

	var heading := Label.new()
	heading.theme_type_variation = UiTheme.MICRO
	heading.text = tr("MAP LAYER")
	column.add_child(heading)

	# Built from MapLayers.ids() and from nothing else, so adding a layer to the
	# registry adds its toggle here with no edit in this file. That is the
	# session's stated contract; tests/test_map_layers.gd asserts the count.
	# One column, not one row (gate 3, G3-20): the six-wide row made a 614 px plate that
	# sat over Spain and Portugal at the opening camera, so a click aimed at Iberia
	# switched the layer. Two columns still reached Portugal at the former 130 % text size. Narrow, the
	# plate stays on the Atlantic at every text size (tests/test_legend_clear.gd); its
	# rows wrap rather than widen it.
	var toggles := VBoxContainer.new()
	toggles.add_theme_constant_override("separation", 2)
	column.add_child(toggles)

	for id in MapLayers.ids():
		var button := Button.new()
		button.theme_type_variation = UiTheme.SUBROW_BUTTON
		button.toggle_mode = true
		button.text = MapLayers.label(id).to_upper()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var layer_id := String(id)
		button.pressed.connect(func(): layer_selected.emit(layer_id))
		toggles.add_child(button)
		_buttons[layer_id] = button

	_stops = VBoxContainer.new()
	_stops.add_theme_constant_override("separation", 2)
	column.add_child(_stops)

	# V5.4b. The network, on every layer because it is geography rather than a view of
	# it, with one switch per row (all on): a map that cannot be stripped of its roads
	# is a map some players cannot read. The credit line is the licences' (L3).
	_network = VBoxContainer.new()
	_network.add_theme_constant_override("separation", 1)
	column.add_child(_network)
	var net_heading := Label.new()
	net_heading.theme_type_variation = UiTheme.MICRO
	net_heading.text = tr("NETWORK")
	_network.add_child(net_heading)
	for row in MapNet.ROWS:
		_network.add_child(_network_row(String(row["id"]), tr(String(row["label"])), String(row["kind"])))  # i18n: row-ok MapNet.ROWS is a const table of msgids, not a data row
	_network.add_child(_land_cover_row())

	_caption = Label.new()
	_caption.theme_type_variation = UiTheme.CAPTION
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(_caption)

	_readout = Label.new()
	_readout.theme_type_variation = UiTheme.FIGURE_LABEL
	# Wraps inside the plate rather than widening it (gate 3, G3-20): the plate's width is
	# what keeps it off the land, and a hover must not move it there.
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(_readout)
	# The credit last, apart from the roster sentence above (gate: one paragraph in one tone).
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 2)
	column.add_child(gap)
	column.add_child(_row_label(tr("© EuroGeographics,
Natural Earth")))

	# The re-show keeps whatever state the last caller handed in; without it the
	# trade stops would revert to the empty literal table on every hover.
	show_layer(_layer, _last_state, _last_viewer)


## Told, not asked. main.gd sets the map view's layer and then this, so the two
## cannot disagree about which one is up -- the panel never reads back from the
## control it just addressed.
var _last_state = null
var _last_viewer := ""
var _last_viewer_name := ""


func show_layer(layer_id: String, state = null, viewer_id := "", viewer_name := "") -> void:
	_layer = String(MapLayers.layer(layer_id)["id"])
	if state != null:
		_last_state = state
		_last_viewer = viewer_id
	if viewer_name != "":
		_last_viewer_name = viewer_name

	for id in _buttons.keys():
		_buttons[id].button_pressed = (id == _layer)

	for child in _stops.get_children():
		_stops.remove_child(child)
		child.queue_free()

	# The trade layer's scale is the viewer's own partner count, so its stops --
	# and the swatch colours beside them -- derive from the same even share the
	# ramp draws with; a literal here is how the legend promised "an even ninth"
	# on a twenty-eight-partner roster.
	var stops: Array = MapLayers.stops(_layer)
	var even := -1.0
	var prod_even := -1.0
	if _layer == MapLayers.TRADE and state != null:
		even = MapLayers.trade_even_share(state, viewer_id)
		stops = MapLayers.trade_stops(even)
	# The production layer's break is the ROSTER'S OWN SIZE, so its stops derive
	# the same way the trade layer's do -- a literal here is exactly how the trade
	# legend came to promise "an even ninth" on a twenty-eight-partner roster.
	elif _layer == MapLayers.PRODUCTION and state != null:
		prod_even = MapLayers.production_even_share(state)
		stops = MapLayers.production_stops(prod_even)
	for stop in stops:
		_stops.add_child(_stop_row(float(stop["at"]), String(stop["text"]), even, prod_even))
	# G3-21: a pair layer fills the player's own nation with NO_VALUE (a nation has no pair
	# with itself), and nothing on the plate said what that navy meant.
	if MapLayers.is_pair_layer(_layer) and _last_viewer != "":
		_stops.add_child(_you_row(_last_viewer_name if _last_viewer_name != "" else _last_viewer))

	_caption.text = MapLayers.caption(_layer)
	show_hover("", null, "")


## V5.1-d1a (G6): arming a placement puts the energy tab away, and its status
## line with it, so the caption is where the armed order says what it waits for.
func show_placing(on: bool) -> void:
	_caption.text = tr("Click a point in your own country to build there. Escape cancels.") if on else MapLayers.caption(_layer)


## One row per legend stop. The swatch is MapLayers.ramp() at that stop's value
## rather than a colour typed here, so a ramp edit cannot leave the legend
## showing the old one.
func _stop_row(at: float, text: String, trade_even := -1.0, prod_even := -1.0) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var swatch := ColorRect.new()
	# The trade layer colours through ramp_trade at the same derived even share
	# the stops were computed with; a plain ramp() call here is what left every
	# trade swatch at the ramp's low colour after the trade branch moved. The
	# production layer takes the same route for the same reason -- its anchor is
	# the roster's size rather than a constant.
	swatch.color = MapLayers.ramp_trade(at, trade_even) if trade_even > 0.0 \
		else MapLayers.ramp_production(at, prod_even) if prod_even > 0.0 \
		else MapLayers.ramp(_layer, at)
	swatch.custom_minimum_size = SWATCH_SIZE
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)

	row.add_child(_row_label(text))
	return row


## The player's own NO_VALUE fill, named: the swatch is MapLayers.NO_VALUE itself.
func _you_row(nation: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var swatch := ColorRect.new()
	swatch.color = MapLayers.NO_VALUE
	swatch.custom_minimum_size = SWATCH_SIZE
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	row.add_child(_row_label(tr("%s (you): no value on this layer") % nation))
	return row


## A stop's words wrap in the plate's width rather than set it (G3-20: the plate's width
## is what keeps it off the land).
func _row_label(text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = UiTheme.CAPTION
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## One network row: the sample of the line it draws, and its switch. The sample is
## the map's own colour (MapNet) at the legend's size, dimmed when the row is off.
func _network_row(id: String, text: String, kind: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	# The kit's option control, not a layer pill: seven pills in the layer list's own
	# pressed look read as seven chosen layers (gate), and cost 30 px a row. The box
	# first, then the sample, then the words: a solid box beside the sample read as a
	# colour swatch.
	var button := CheckBox.new()
	button.theme_type_variation = UiTheme.OPTION_CHECK_ID
	button.button_pressed = true
	row.add_child(button)
	_network_buttons[id] = button

	var sample := Control.new()
	sample.custom_minimum_size = SAMPLE_SIZE
	sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sample.draw.connect(func(): _draw_sample(sample, kind))
	row.add_child(sample)

	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			button.button_pressed = not button.button_pressed
	)
	row.add_child(label)
	button.toggled.connect(func(on: bool):
		sample.modulate.a = 1.0 if on else 0.35
		label.theme_type_variation = "" if on else UiTheme.CAPTION  # off: the dim tone
		network_toggled.emit(id, on)
	)
	return row


## V5.4b. The land-cover wash's row, in the network's list and built like its rows: the switch
## (on by default), then a strip of the five classes' own colours in place of a line sample,
## then the words. The class names are the row's tooltip, and the licence's credit line joins
## them while the wash is on. One row because the plate is bottom-anchored
## and has no height to spare: the opening camera needs its top clear of Iceland on every layer
## (tests/test_legend_clear.gd), and a section of classes and credit pushed it over.
## The state is GroundCover.on, a view setting the ground reads every frame; the switch signal
## the network rows use is what makes the map draw again (the map view is at its size ceiling).
func _land_cover_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_cover_check = CheckBox.new()
	_cover_check.theme_type_variation = UiTheme.OPTION_CHECK_ID
	_cover_check.button_pressed = GroundCover.on
	row.add_child(_cover_check)
	var names := PackedStringArray()
	for cls: Dictionary in GroundCover.CLASSES:
		names.append(tr(String(cls["label"])))  # i18n: row-ok GroundCover.CLASSES is a const table of msgids, not a data row
	var sample := Control.new()
	sample.custom_minimum_size = COVER_STRIP
	sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tip := func(on: bool) -> String:
		# The class names, and the licence's credit line while the wash is on.
		return "\n".join(names) + ("\n\n" + GroundCover.credit() if on else "")  # i18n: ok the licence's own credit line, from the class map's sidecar
	sample.tooltip_text = tip.call(GroundCover.on)
	sample.mouse_filter = Control.MOUSE_FILTER_PASS
	sample.draw.connect(func():
		var w := (COVER_STRIP.x - float(GroundCover.CLASSES.size() - 1)) / float(GroundCover.CLASSES.size())
		for i in GroundCover.CLASSES.size():
			sample.draw_rect(Rect2(Vector2(float(i) * (w + 1.0), 0.0), Vector2(w, COVER_STRIP.y)), GroundCover.CLASSES[i]["swatch"])
	)
	row.add_child(sample)
	var label := Label.new()
	label.text = tr("Land cover")
	label.tooltip_text = sample.tooltip_text
	_cover_label = label
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_cover_check.button_pressed = not _cover_check.button_pressed
	)
	row.add_child(label)
	_cover_check.toggled.connect(func(on: bool):
		GroundCover.on = on
		sample.modulate.a = 1.0 if on else 0.35
		label.theme_type_variation = "" if on else UiTheme.CAPTION
		sample.tooltip_text = tip.call(on)
		label.tooltip_text = sample.tooltip_text
		network_toggled.emit("land_cover", on)
	)
	sample.modulate.a = 1.0 if GroundCover.on else 0.35
	label.theme_type_variation = "" if GroundCover.on else UiTheme.CAPTION
	return row


func _draw_sample(sample: Control, kind: String) -> void:
	var mid := SAMPLE_SIZE / 2.0
	var land := MapNet.land_color(0.0)
	var water := MapNet.water_color(0.0)
	match kind:
		"land":
			sample.draw_line(Vector2(0, mid.y), Vector2(SAMPLE_SIZE.x, mid.y), land, 2.0)
		"rail":
			sample.draw_line(Vector2(0, mid.y), Vector2(SAMPLE_SIZE.x, mid.y), land, 3.0)
			var x := 1.0
			while x < SAMPLE_SIZE.x:
				sample.draw_line(Vector2(x, mid.y - 1.5), Vector2(x, mid.y + 1.5), MapNet.TIE_PHOTO, 1.5)
				x += 6.0
		"water":
			sample.draw_line(Vector2(0, mid.y), Vector2(SAMPLE_SIZE.x, mid.y), water, 2.0)
		"river":
			sample.draw_line(Vector2(0, mid.y), Vector2(SAMPLE_SIZE.x, mid.y), water, 1.6)
		"lake":
			sample.draw_rect(Rect2(Vector2(2, 2), SAMPLE_SIZE - Vector2(4, 4)), Color(water, water.a * MapNet.LAKE_SHARE))
		_:
			MapNet.badge(sample, mid, 5.0, kind)


## The value under the cursor, spelled out. This is what makes a ramp readable
## to better than the nearest stop, and it is where the symmetric/directed split
## becomes visible to the player -- see MapLayers.value_text().
##
## An empty id keeps the line present and blank rather than removing it, so the
## plate does not change height every time the cursor leaves a country.
func show_hover(nation_id: String, state, viewer_id: String) -> void:
	if nation_id == "" or state == null:
		_readout.text = " "
		return
	_readout.text = MapLayers.value_text(_layer, state, viewer_id, nation_id)
