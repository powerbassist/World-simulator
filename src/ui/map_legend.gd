extends PanelContainer

## The layer switcher and its legend -- U5c; legend C (V5.4b) shrank it. One plate: the layers as a column of words, the
## picked one's ramp read out as swatch-and-label rows, one caption, a line naming whatever is under the cursor, and a
## "Map details" button that opens the sheet with the eight switches (map_details_sheet.gd). The credit left the plate for
## the strip along the map's foot (map_credits.gd).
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
const ControlStyle = preload("res://src/ui/control_style.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")
const MapCredits = preload("res://src/ui/map_credits.gd")
const MapDetailsSheet = preload("res://src/ui/map_details_sheet.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")

signal layer_selected(layer_id: String)
## V5.4b. One of the eight map switches (the sheet's): proposes, never commands, like layer_selected. The ground's
## own is "cover", which the map view's handler ignores: GroundCover holds it.
signal network_toggled(row_id: String, on: bool)

const SWATCH_SIZE := Vector2(22, 12)
## A layer's row on the plate, and the gap the credit strip keeps below it.
const ROW_H := 22.0
const CREDIT_GAP := 8

## Wide enough that the hover readout's longest form -- "NLD  11.1% of FRA's
## demand" -- does not resize the plate as the cursor crosses the map. A legend
## that changes width while being read is furniture moving under the player.
const MIN_WIDTH := 196

var _buttons := {}          ## layer id -> Button
var sheet: MapDetailsSheet
var credits: MapCredits
var _details: Button
var _count: Label
var _stops: VBoxContainer
var _caption: Label
var _readout: Label
var _layer := MapLayers.POLITICAL


func _ready() -> void:
	theme_type_variation = UiTheme.PLATE
	custom_minimum_size.x = MIN_WIDTH

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)

	var heading := Label.new()
	heading.theme_type_variation = UiTheme.MICRO
	heading.text = tr("MAP")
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
	toggles.add_theme_constant_override("separation", 0)
	column.add_child(toggles)

	for id in MapLayers.ids():
		var button := Button.new()
		button.theme_type_variation = ControlStyle.LAYER_ROW
		button.toggle_mode = true
		button.text = MapLayers.label(id)
		button.custom_minimum_size.y = ROW_H * UiTheme.text_scale()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var layer_id := String(id)
		button.pressed.connect(func(): layer_selected.emit(layer_id))
		toggles.add_child(button)
		_buttons[layer_id] = button

	_stops = VBoxContainer.new()
	_stops.add_theme_constant_override("separation", 2)
	column.add_child(_stops)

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
	column.add_child(_details_button())
	# The sheet is the plate's own child (top_level, laid out by nothing); the strip is the plate's sibling in its column,
	# which the column refuses while it is still adding the plate, so it comes a moment later.
	sheet = MapDetailsSheet.new()
	add_child(sheet)
	sheet.switched.connect(_on_switched)
	credits = MapCredits.new()
	_mount.call_deferred()
	visibility_changed.connect(func():
		if credits.is_inside_tree():
			credits.visible = visible and credits.has_text()
		if not visible:
			sheet.close()
	)

	# The re-show keeps whatever state the last caller handed in; without it the
	# trade stops would revert to the empty literal table on every hover.
	show_layer(_layer, _last_state, _last_viewer)
	_refresh()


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
		_buttons[id].theme_type_variation = ControlStyle.LAYER_ROW_ON if id == _layer else ControlStyle.LAYER_ROW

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


## The hairline, then the button that opens the sheet: "Map details" and, at its right, how many of the eight switches are on.
func _details_button() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.add_child(MapDetailsSheet.rule())
	_details = Button.new()
	_details.text = tr("Map details")
	_details.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_details.custom_minimum_size.y = 28.0 * UiTheme.text_scale()
	_details.pressed.connect(func(): sheet.toggle(self))
	box.add_child(_details)
	# A count is not "you are here": the caption tone, never the accent.
	_count = Label.new()
	_count.theme_type_variation = UiTheme.CAPTION
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_count.offset_right = -12
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_details.add_child(_count)
	return box


## The strip joins the column once it is built, and the sheet is watched by the screen stack (no stack, as in a bare
## test: Escape is then the caller's).
func _mount() -> void:
	var column := get_parent()
	if column == null or not is_inside_tree():  # a test frees its scene before the deferred call comes
		return
	# The strip's gap is its own slot's margin: the column is not the legend's to restyle.
	var slot := MarginContainer.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_theme_constant_override("margin_top", CREDIT_GAP - column.get_theme_constant("separation", "VBoxContainer"))
	slot.add_child(credits)
	column.add_child(slot)
	credits.visible = visible and credits.has_text()
	var stack = get_tree().get_first_node_in_group(ScreenStack.GROUP)
	if stack != null:
		stack.watch(ScreenStack.INBOX, sheet, sheet.close)
	_refresh()


## The strip is the plate's sibling (or, never mounted, nobody's child), so the plate takes it with it.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or not is_instance_valid(credits):
		return
	if credits.get_parent() == null:
		credits.free()
	else:
		credits.get_parent().queue_free()


func _on_switched(id: String, on: bool) -> void:
	if id == "cover":
		GroundCover.on = on
	network_toggled.emit(id, on)
	_refresh()


## The eight switches as the sheet holds them: id -> CheckBox.
func switches() -> Dictionary:
	return sheet.buttons


func switches_on() -> int:
	var n := 0
	for box: CheckBox in sheet.buttons.values():
		n += 1 if box.button_pressed else 0
	return n


func _refresh() -> void:
	_count.text = tr_n("%d on ›", "%d on ›", switches_on()) % switches_on()
	var on := {}
	for id in sheet.buttons:
		on[id] = (sheet.buttons[id] as CheckBox).button_pressed
	credits.show_for(on)
	credits.visible = visible and credits.has_text()  # no words, no backing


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
