extends RefCounted

## The shared controls beyond a plain Button (the bureau audit, sections 3 and 7; restyled for
## G3, "Sheets on glass", 2026-11-21). Its own file beside option_check_style.gd so ui_theme.gd
## keeps one line per piece; the tokens are handed in, so this file preloads nothing back.
##   Primary  the one action a screen exists for, and the armed verb: the accent FILL with
##            its label (white, or dark where white fails), a soft glow of the fill under it.
##            No other button is filled;
##   Small    a verb at the caption size with a tight plate, beside a line it acts on;
##   Ghost    a quiet action ("Menu", the header's cross): no fill until hovered, a dim label.
##            Two looks for a click, a button and a ghost, never bare text;
##   Segment  one choice among a few, side by side on a tile ground (PanelKit.segmented):
##            the open one is a raised control, the others a dim label;
##   Chip     a pill: neutral on a control's surface, or a status tone as its GROUND at 17 %,
##            the words in the text tone and the glyph in the tone, so a state is never colour
##            alone.


## `box` is ui_theme's _button_box (bg, border) -> StyleBoxFlat; `t` the tokens
## {control, hover, pressed, line, text, dim, off, good, warn, bad, fill, on_fill, tile, ring};
## `small_px` the caption size scaled; `medium` the 500 cut (null when the font did not load).
## A figure that is a price: the text colour at the bold cut (decision 1). Its name lives here, beside the style it
## names, because ui_theme.gd sits at the size ratchet's ceiling.
const STRONG := "Strong"  # i18n: ok a variation name
## A verdict said first: the lead size in the state's tone, its glyph and its words saying it too.
const VERDICT_GOOD := "VerdictGood"  # i18n: ok a variation name
const VERDICT_BAD := "VerdictBad"  # i18n: ok a variation name
## A name that is a door inside a tile's row (the Overview's bottom): no side padding, so it starts at the tile's
## own inset, and the hover ground is drawn around it without taking room. FLUSH keeps the button's bold cut,
## FLUSH_PLAIN takes the body's.
const FLUSH := "Flush"  # i18n: ok a variation name
const FLUSH_PLAIN := "FlushPlain"  # i18n: ok a variation name
## FLUSH_PLAIN as a row of a scrolling list: its ground reaches left only as far as the scroll's ring room, so the
## scroll never cuts it.
const FLUSH_ROW := "FlushRow"  # i18n: ok a variation name
## A verb that opens its own section (Poll it, Address the nation): a button at rest, and while its section is
## open the CONTROL_HOVER ground with the text label -- never the accent fill, which stays on the armed verb
## (G3 S5, Design's T4 on #449).
const OPENER := "Opener"  # i18n: ok a variation name
## A glyph alone (PanelKit.icon_button; Design's T1 on #476): the ghost's grounds with 8 px sides, so a 20 px glyph
## makes the kit's 36 square. The glyph is baked white: a Button multiplies its icon by these state colours.
const GHOST_ICON := "GhostIcon"  # i18n: ok a variation name
## GHOST_ICON inside a table's row: 4 px all round, so a 20 px icon stands in a 30 px square.
const ROW_ICON := "RowIcon"  # i18n: ok a variation name
## A cause's points (approval_card.gd): bold tabular figures in the sign's tone, a zero dim; the glyph beside
## them says it too.
const POINTS_GOOD := "PointsGood"  # i18n: ok a variation name
const POINTS_BAD := "PointsBad"  # i18n: ok a variation name
const POINTS_FLAT := "PointsFlat"  # i18n: ok a variation name
## A door at the end of a cause's row: the caption size at the bold cut, FLUSH's grounds.
const DOOR := "Door"  # i18n: ok a variation name
## A screen's headline that marks a term (a RichTextLabel): the lead size at the bold cut.
const RICH_LEAD := "RichLead"  # i18n: ok a variation name
## Legend C (the map's plate). A layer on the plate is a row of words, not a button: dim at 400, and the picked one at
## the bold cut in the text tone with the accent bar at its left edge ("you are here"); no box either way.
const LAYER_ROW := "LayerRow"  # i18n: ok a variation name
const LAYER_ROW_ON := "LayerRowOn"  # i18n: ok a variation name
## The credit strip along the map's foot (map_credits.gd): the plate's dark at 80 %, its words at the micro size.
const CREDIT_PANEL := "CreditPanel"  # i18n: ok a variation name
const CREDIT_LINE := "CreditLine"  # i18n: ok a variation name
## The Finances page (the author's pick, 2026-12-15). DISPLAY is a page's one or two head figures, RATE the picked row's
## rate; DRAFTED the figure a draft moved (blue: yours and not voted yet, neither good nor bad). A row's name is a button
## with no box, its row being the box, bold while it is the picked one. RATE_BOX is the rate's own field: a bare figure at
## rest, a quiet ground behind it under the pointer (RATE_BOX_OVER) and the keyboard; RATE_UNIT the unit beside it.
const DISPLAY := "Display"  # i18n: ok a variation name
const RATE := "Rate"  # i18n: ok a variation name
const DRAFTED := "Drafted"  # i18n: ok a variation name
const DRAFTED_SMALL := "DraftedSmall"  # i18n: ok a variation name
const ROW_NAME := "RowNameButton"  # i18n: ok a variation name
const ROW_NAME_ON := "RowNameOn"  # i18n: ok a variation name
const ROW_FOLD := "RowFold"  # i18n: ok a variation name
const RATE_BOX := "RateBox"  # i18n: ok a variation name
const RATE_BOX_OVER := "RateBoxOver"  # i18n: ok a variation name
const RATE_UNIT := "RateUnit"  # i18n: ok a variation name
const DRAFT_TONE := Color("#8CC2FF")
const SIZE_DISPLAY := 44
const SIZE_RATE := 34
const RingScroll = preload("res://src/ui/ring_scroll.gd")


static func apply(theme: Theme, names: Dictionary, box: Callable, t: Dictionary, small_px: int, medium: Font) -> void:
	# G3 S4 (gate T4 on #443): a price -- a row's balance, a change's money -- is the text colour at the bold cut.
	theme.set_type_variation(STRONG, "Label")  # i18n: ok
	theme.set_font("font", STRONG, t["figures"])  # tabular: figures stand in columns (H1)
	theme.set_font_size("font_size", STRONG, int(t["base_px"]))
	theme.set_color("font_color", STRONG, t["text"])
	for verdict in [[VERDICT_GOOD, "good"], [VERDICT_BAD, "bad"]]:
		theme.set_type_variation(verdict[0], "Label")  # i18n: ok
		theme.set_font("font", verdict[0], t["bold"])
		theme.set_font_size("font_size", verdict[0], int(t["lead_px"]))
		theme.set_color("font_color", verdict[0], t[verdict[1]])
	theme.set_type_variation(RICH_LEAD, "RichTextLabel")  # i18n: ok
	theme.set_font("normal_font", RICH_LEAD, t["bold"])
	theme.set_font_size("normal_font_size", RICH_LEAD, int(t["lead_px"]))
	var around := (box.call(t["control"]) as StyleBoxFlat).duplicate() as StyleBoxFlat
	around.set_content_margin_all(0)
	around.expand_margin_left = 6
	around.expand_margin_right = 6
	var in_scroll := around.duplicate() as StyleBoxFlat
	in_scroll.expand_margin_left = RingScroll.ROOM
	for flush in [FLUSH, FLUSH_PLAIN, FLUSH_ROW]:
		theme.set_type_variation(flush, "Button")  # i18n: ok
		theme.set_stylebox("normal", flush, StyleBoxEmpty.new())
		for state in ["hover", "pressed", "hover_pressed"]:
			theme.set_stylebox(state, flush, in_scroll if flush == FLUSH_ROW else around)
	if theme.default_font != null:
		theme.set_font("font", FLUSH_PLAIN, theme.default_font)
		theme.set_font("font", FLUSH_ROW, theme.default_font)
	# A door ends its row, flush with the scroll area's edge: its ground reaches right only into the ring's room.
	var at_edge := around.duplicate() as StyleBoxFlat
	at_edge.expand_margin_right = RingScroll.ROOM
	theme.set_type_variation(DOOR, "Button")  # i18n: ok
	theme.set_stylebox("normal", DOOR, StyleBoxEmpty.new())
	for state in ["hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, DOOR, at_edge)
	theme.set_font_size("font_size", DOOR, small_px)
	for points in [[POINTS_GOOD, "good"], [POINTS_BAD, "bad"], [POINTS_FLAT, "dim"]]:
		theme.set_type_variation(points[0], "Label")  # i18n: ok
		theme.set_font("font", points[0], t["figures"])
		theme.set_font_size("font_size", points[0], int(t["base_px"]))
		theme.set_color("font_color", points[0], t[points[1]])
	_finances(theme, t, small_px, medium)
	theme.set_type_variation(OPENER, "Button")  # i18n: ok
	for state in {"normal": t["control"], "hover": t["hover"], "pressed": t["hover"], "hover_pressed": t["hover"]}:
		theme.set_stylebox(state, OPENER, box.call({"normal": t["control"], "hover": t["hover"], "pressed": t["hover"], "hover_pressed": t["hover"]}[state]))
	theme.set_stylebox("focus", OPENER, t["ring"])
	# A link button (a remove mark, a chart's fold row) has no box of its own, only the ring.
	theme.set_stylebox("focus", "LinkButton", t["ring"])
	# The room a ring needs inside a scroll area (ring_scroll.gd).
	var room := StyleBoxEmpty.new()
	room.set_content_margin_all(RingScroll.ROOM)
	theme.set_type_variation(RingScroll.VARIATION, "ScrollContainer")
	theme.set_stylebox("panel", RingScroll.VARIATION, room)
	theme.set_color("font_pressed_color", OPENER, t["text"])
	theme.set_color("font_hover_pressed_color", OPENER, t["text"])
	var fill := t["fill"] as Color
	var primary := String(names["primary"])
	theme.set_type_variation(primary, "Button")  # i18n: ok
	theme.set_stylebox("normal", primary, _glow(box.call(fill)))
	# Darker under the pointer and darker again when held: a white label's contrast rises,
	# never falls (a dark label on a yellow fill starts near 10:1 and keeps AA).
	theme.set_stylebox("hover", primary, _glow(box.call(fill.darkened(0.06))))
	theme.set_stylebox("pressed", primary, _glow(box.call(fill.darkened(0.12))))
	# The Books lever (finance_lever.gd) draws its bar, ring and dot itself: the slider's own track and grabber draw nothing.
	var lever := String(names["lever"])
	theme.set_type_variation(lever, "HSlider")  # i18n: ok
	for part in ["slider", "grabber_area", "grabber_area_highlight"]:
		theme.set_stylebox(part, lever, StyleBoxEmpty.new())
	var none := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for icon in ["grabber", "grabber_highlight", "grabber_disabled", "tick"]:
		theme.set_icon(icon, lever, none)
	# Held ON under the pointer (the armed "See them" is a Primary toggle): the fill still, never
	# the base Button's graphite (#439 pass 2 T2).
	theme.set_stylebox("hover_pressed", primary, _glow(box.call(fill.darkened(0.12))))
	theme.set_stylebox("focus", primary, t["ring"])
	theme.set_stylebox("disabled", primary, box.call(Color(0, 0, 0, 0), t["line"]))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		theme.set_color(state, primary, t["on_fill"])

	# PICKED, a toggle that is ON -- a picked chip, the clock's running speed, the map layer
	# shown: the accent FILL, kept under the pointer (#436 pass 2: an ON toggle lost its mark on
	# hover, and a picked chip at CONTROL_PRESSED was 1.14:1 from an unpicked one -- invisible).
	var picked := String(names["picked"])
	theme.set_type_variation(picked, "Button")  # i18n: ok
	theme.set_stylebox("normal", picked, box.call(t["control"]))
	theme.set_stylebox("hover", picked, box.call(t["hover"]))
	theme.set_stylebox("pressed", picked, box.call(fill))
	theme.set_stylebox("hover_pressed", picked, box.call(fill.darkened(0.06)))
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, picked, t["on_fill"])
	if medium != null:
		theme.set_font("font", picked, medium)  # the spec's chip: a label at 500, not a verb's bold (T9)
	# PICKED_ROW, a borderless toggle (a picked name, a fold; g3-spec section 2 "Borderless
	# toggle"): four grounds a step apart -- none at rest, TILE under the pointer, CONTROL while ON,
	# CONTROL_HOVER ON under it -- so a hovered row never looks picked; "picked in a list" is a
	# ground, never a hue (Design's rulings on #439 T7, T3b). A flat Button draws no box at all, so
	# toggle() unflattens it.
	var row := String(names["picked_row"])
	theme.set_type_variation(row, "Button")  # i18n: ok
	var row_states := {"normal": Color(0, 0, 0, 0), "hover": t["tile"], "pressed": t["control"], "hover_pressed": t["hover"]}
	for state in row_states:
		theme.set_stylebox(state, row, box.call(row_states[state]))
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, row, t["text"])

	# PICKED_NAME: a picked row's name, on the row's own ground: the ON state draws nothing (the
	# ground is the mark), the pointer still lifts it to CONTROL_HOVER, the base focus ring stays.
	var picked_name := String(names["picked_name"])
	theme.set_type_variation(picked_name, "Button")  # i18n: ok
	var name_states := {"normal": Color(0, 0, 0, 0), "hover": t["tile"], "pressed": Color(0, 0, 0, 0), "hover_pressed": t["hover"]}
	for state in name_states:
		theme.set_stylebox(state, picked_name, box.call(name_states[state]))
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, picked_name, t["text"])

	_legend_c(theme, box, t)
	var small := String(names["small"])
	theme.set_type_variation(small, "Button")  # i18n: ok
	var states := {"normal": [t["control"], Color(0, 0, 0, 0)], "hover": [t["hover"], Color(0, 0, 0, 0)],
		"pressed": [t["pressed"], Color(0, 0, 0, 0)], "hover_pressed": [t["pressed"], Color(0, 0, 0, 0)],
		"disabled": [Color(0, 0, 0, 0), t["line"]]}
	for state in states:
		theme.set_stylebox(state, small, _tight(box.call(states[state][0], states[state][1])))
	# Held down, as a Button: CONTROL_PRESSED, never the fill (#436 RECORD, the press flash). No
	# small verb is a toggle; one that becomes one takes PICKED.
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, small, t["text"])
	theme.set_stylebox("focus", small, t["ring"])
	theme.set_font_size("font_size", small, small_px)

	var ghost := String(names["ghost"])
	theme.set_type_variation(ghost, "Button")  # i18n: ok
	theme.set_stylebox("normal", ghost, box.call(Color(0, 0, 0, 0)))
	theme.set_stylebox("hover", ghost, box.call(t["control"]))
	theme.set_stylebox("pressed", ghost, box.call(t["pressed"]))
	theme.set_stylebox("focus", ghost, t["ring"])
	theme.set_stylebox("disabled", ghost, box.call(Color(0, 0, 0, 0), t["line"]))  # inert: the outline, as every disabled control
	theme.set_color("font_color", ghost, t["dim"])
	if medium != null:
		theme.set_font("font", ghost, medium)
	var tones := {"icon_normal_color": "dim", "icon_focus_color": "dim", "icon_hover_color": "text",
		"icon_pressed_color": "text", "icon_hover_pressed_color": "text", "icon_disabled_color": "off"}
	for glyph in [GHOST_ICON, ROW_ICON]:
		theme.set_type_variation(glyph, "Button")  # i18n: ok
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var narrow := theme.get_stylebox("pressed" if state == "hover_pressed" else state, ghost).duplicate() as StyleBoxFlat
			narrow.content_margin_left = 8
			narrow.content_margin_right = 8
			if glyph == ROW_ICON:
				narrow.set_content_margin_all(4)
			theme.set_stylebox(state, glyph, narrow)
		theme.set_stylebox("focus", glyph, t["ring"])
		for item in tones:
			theme.set_color(item, glyph, t[tones[item]])

	# A segment reads as a choice, not a verb: a dim label on the tile ground until it is
	# the open one, a raised control.
	var segment := String(names["segment"])
	theme.set_type_variation(segment, "Button")  # i18n: ok
	theme.set_stylebox("normal", segment, _segment(box.call(Color(0, 0, 0, 0))))
	theme.set_stylebox("hover", segment, _segment(box.call(Color(0, 0, 0, 0))))
	theme.set_stylebox("pressed", segment, _segment(box.call(t["hover"])))
	theme.set_stylebox("hover_pressed", segment, _segment(box.call(t["hover"])))
	theme.set_stylebox("focus", segment, t["ring"])
	theme.set_color("font_color", segment, t["dim"])
	if medium != null:
		theme.set_font("font", segment, medium)

	for pair in [[names["chip"], t["control"]], [names["chip_good"], Color(t["good"], 0.17)],
			[names["chip_warn"], Color(t["warn"], 0.17)], [names["chip_bad"], Color(t["bad"], 0.17)]]:
		theme.set_type_variation(String(pair[0]), "PanelContainer")  # i18n: ok
		var plate: StyleBoxFlat = box.call(pair[1])
		plate.content_margin_left = 10
		plate.content_margin_right = 10
		plate.content_margin_top = 3
		plate.content_margin_bottom = 3
		plate.set_corner_radius_all(99)  # a pill: half its height, whatever the text size
		theme.set_stylebox("panel", String(pair[0]), plate)


## The engine's own tooltip: the popover with a small shadow. The tooltip is a window of its own, padded by that
## shadow and opened display/mouse_cursor/tooltip_position_offset (10 px, the engine's default) from the pointer,
## and a press under an embedded window never reaches the control. So size plus offset stays under it on every
## side: the popover's own 18 px covered the pointer and ate the next click.
static func tooltip(theme: Theme, popover: StyleBoxFlat) -> void:
	var box := popover.duplicate() as StyleBoxFlat
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	theme.set_stylebox("panel", "TooltipPanel", box)  # i18n: ok a class name


## The plate's layer rows and the credit strip. The bar is the row's own left border pulled 2 px in at the ends
## (a negative expand margin), so it stands 18 tall in a 22 row.
static func _legend_c(theme: Theme, box: Callable, t: Dictionary) -> void:
	for name in [LAYER_ROW, LAYER_ROW_ON]:
		var on: bool = name == LAYER_ROW_ON
		theme.set_type_variation(name, "Button")  # i18n: ok
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var row := box.call(t["control"] if state == "hover" and not on else Color(0, 0, 0, 0)) as StyleBoxFlat
			row.content_margin_left = 10
			row.content_margin_right = 4
			row.content_margin_top = 2
			row.content_margin_bottom = 2
			if on:
				row.set_corner_radius_all(0)
				row.border_width_left = 3
				row.border_color = t["accent"]
				row.expand_margin_top = -2
				row.expand_margin_bottom = -2
			theme.set_stylebox(state, name, row)
		theme.set_stylebox("focus", name, t["ring"])
		theme.set_color("font_color", name, t["text"] if on else t["dim"])
		for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			theme.set_color(state, name, t["text"])
		if t["bold"] != null:
			theme.set_font("font", name, t["bold"] if on else t["body"])
	theme.set_type_variation(CREDIT_PANEL, "PanelContainer")  # i18n: ok
	var strip := box.call(Color(15.0 / 255.0, 18.0 / 255.0, 20.0 / 255.0, 0.8)) as StyleBoxFlat
	strip.set_corner_radius_all(6)
	strip.set_content_margin_all(6)
	theme.set_stylebox("panel", CREDIT_PANEL, strip)
	theme.set_type_variation(CREDIT_LINE, "Label")  # i18n: ok
	theme.set_font_size("font_size", CREDIT_LINE, int(t["micro_px"]))
	theme.set_color("font_color", CREDIT_LINE, t["dim"])


static func _tight(b: StyleBoxFlat) -> StyleBoxFlat:
	b.content_margin_left = 8
	b.content_margin_right = 8
	b.content_margin_top = 2
	b.content_margin_bottom = 2
	return b


## A segment's own radius, 9, inside the tile ground's 12 and its 3px padding.
static func _segment(b: StyleBoxFlat) -> StyleBoxFlat:
	b.set_corner_radius_all(9)
	return b


## ACCENT_GLOW: the fill at 35 % under the armed button, and under nothing else.
static func _glow(b: StyleBoxFlat) -> StyleBoxFlat:
	b.shadow_color = Color(b.bg_color, 0.35)
	b.shadow_size = 6  # a halo, centred: 6 is the gap between two buttons of a row, so a neighbour never cuts it
	b.shadow_offset = Vector2.ZERO
	return b


## TILE_PANEL with a 1px outline in `edge`: the tile whose step kills the law wears BAD, so the red hurdle is
## the loudest thing on the sheet (G3 S5, Design's T1). Lives here, not in ui_theme.gd, which is at the size ratchet.
const TILE_FAILS := "TileFails"  # i18n: ok a variation name
static func fails_tile(theme: Theme, tile: StyleBoxFlat, edge: Color) -> void:
	tile.set_border_width_all(1)
	tile.border_color = edge
	theme.set_type_variation(TILE_FAILS, "PanelContainer")  # i18n: ok
	theme.set_stylebox("panel", TILE_FAILS, tile)


static func _finances(theme: Theme, t: Dictionary, small_px: int, medium: Font) -> void:
	var scale := float(t["base_px"]) / 15.0
	for figure in [[DISPLAY, SIZE_DISPLAY * scale, t["text"]], [RATE, SIZE_RATE * scale, t["text"]],
			[DRAFTED, float(t["base_px"]), DRAFT_TONE], [DRAFTED_SMALL, float(small_px), DRAFT_TONE]]:
		theme.set_type_variation(figure[0], "Label")  # i18n: ok
		theme.set_font("font", figure[0], t["figures"])
		theme.set_font_size("font_size", figure[0], roundi(figure[1]))
		theme.set_color("font_color", figure[0], figure[2])
	for row in [[ROW_NAME, medium], [ROW_NAME_ON, t["bold"]], [ROW_FOLD, null]]:
		theme.set_type_variation(row[0], "Button")  # i18n: ok
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			theme.set_stylebox(state, row[0], StyleBoxEmpty.new())
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			theme.set_color(state, row[0], t["text"])
		theme.set_color("font_disabled_color", row[0], t["dim"])
		if row[1] != null:
			theme.set_font("font", row[0], row[1])
	if t["body"] != null:
		theme.set_font("font", ROW_FOLD, t["body"])  # the list's quietest line, never a verb's bold
	theme.set_font_size("font_size", ROW_FOLD, small_px)
	theme.set_color("font_color", ROW_FOLD, t["dim"])
	theme.set_type_variation(RATE_UNIT, "Label")  # i18n: ok
	theme.set_font_size("font_size", RATE_UNIT, int(t["lead_px"]))
	theme.set_color("font_color", RATE_UNIT, t["dim"])
	# The ground is drawn around the figure and takes no room, so the figure stands still when it comes.
	var ground := StyleBoxFlat.new()
	ground.bg_color = Color(1, 1, 1, 0.06)
	ground.set_corner_radius_all(10)
	ground.set_content_margin_all(0)
	ground.expand_margin_left = 8
	ground.expand_margin_right = 3
	var held := ground.duplicate() as StyleBoxFlat
	held.set_border_width_all(2)
	held.border_color = t["accent"]
	for field in [RATE_BOX, RATE_BOX_OVER]:
		theme.set_type_variation(field, "LineEdit")  # i18n: ok
		theme.set_font("font", field, t["figures"])
		theme.set_font_size("font_size", field, roundi(SIZE_RATE * scale))
		theme.set_stylebox("normal", field, ground if field == RATE_BOX_OVER else StyleBoxEmpty.new())
		theme.set_stylebox("focus", field, held)
		theme.set_constant("minimum_character_width", field, 1)
