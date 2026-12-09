extends PanelContainer

## V5.4d card I2: the "New line" sheet, in the inbox's place while a line is drawn
## (docs/design/v5.4d-words.md section 3). It shows what LineDraft holds and what the quote
## returns, and asks line_mode.gd for everything else; no figure of its own.
##
## A block the sim cannot fill yet is absent, never empty (words section 4): stations,
## bridges, what the line changes and the partner's part wait on their sim cards.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const Inbox = preload("res://src/ui/inbox.gd")
const Num = preload("res://src/ui/num.gd")
const Region = preload("res://src/core/region.gd")
const LineLayer = preload("res://src/ui/line_layer.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const Trends = preload("res://src/ui/trends.gd")

signal mode_picked(id: String)
signal remove_point(index: int)
signal stop_set(index: int, stop: bool)
signal add_pressed
signal cancel_pressed

## The modes offered: the motorway only once card S4 finds it a payoff.
const MODES := ["rail", "high_speed"]
## The point rows' share of the sheet; past it they scroll, so the buttons never leave it.
const POINTS_H := 200.0
## The route bar's four steps, plain to tunnel.
const BAR := ["plain", "rolling", "hills", "tunnel"]
const BAR_ALPHA := [0.28, 0.46, 0.68, 1.0]

var draft  # LineDraft
## A line of DoorRefusal's, shown under the buttons until the next change.
var refusal := ""
## Whether a point is being dragged (words P5).
var dragging := false

var _loader
var _state
var _body: VBoxContainer
var _rows: ScrollContainer
var _row_count := 0


func setup(loader, state, line_draft) -> void:
	_loader = loader
	_state = state
	draft = line_draft


func _ready() -> void:
	name = "LineSheet"  # i18n: ok a node name, found by tests
	theme_type_variation = UiTheme.PLATE
	custom_minimum_size.x = Inbox.WIDTH
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	add_child(_body)
	refresh()


## The quote of the line as it stands, {} while none of it is traced.
func quote(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	return UnitPrice.quote(_state, _state.player(), _loader, row)


func refresh() -> void:
	if _body == null:
		return
	var at := _rows.scroll_vertical if is_instance_valid(_rows) else 0
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_header()
	_prompt()
	_points(at)
	var failed: int = draft.failed_stretch()
	var row: Dictionary = draft.partial_row()
	var q := quote(row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	_route(row, failed)
	if draft.tracing() and failed < 0:
		_pending()
	elif not q.is_empty():
		_cost(q, middle)
		if draft.ends_in_city():
			_opening(q, middle)
	_body.add_child(scroll)
	scroll.add_child(middle)
	_foot(row, q, failed)


func _header() -> void:
	var line := HBoxContainer.new()
	_body.add_child(line)
	var title := PanelKit.heading(line, tr("New line"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cross := PanelKit.icon_button("close", tr("Cancel"))  # i18n: ok an icon name
	cross.pressed.connect(func() -> void: cancel_pressed.emit())
	line.add_child(cross)
	var options: Array = []
	for id in MODES:
		options.append({"id": id, "label": tr(RegisterLines.MODE_WORDS[id])})
	PanelKit.segmented(_body, options, draft.mode, func(id: String) -> void: mode_picked.emit(id))


func _prompt() -> void:
	var text := tr("Click a ringed city to add a stop, or anywhere else to steer the line.")
	if dragging:
		text = tr("Release to move the point. Escape puts it back.")
	elif draft.points.is_empty():
		text = tr("Click the city where the line starts.")
	elif draft.ends_in_city():
		text = tr("The line can end here. Keep clicking to extend it, or add it to the finance bill.")
	PanelKit.plain_line(_body, text, PanelKit.Tone.PLAIN)
	if draft.points.is_empty():
		var rule := tr("A railway starts and ends in a city. Between the two, click a ringed city to add a stop, or anywhere else to steer the line. The game finds the way: round water, along valleys, under mountains.")
		if draft.mode == "high_speed":
			rule = tr("A high-speed line starts and ends in a city. Between the two, click a ringed city to add a stop, or anywhere else to steer the line. The game finds the way: round water, along valleys, under mountains.")
		PanelKit.plain_line(_body, rule, PanelKit.Tone.DIM)


## `scrolled` is where the rows were; a point just added is shown instead.
func _points(scrolled: int) -> void:
	var points: Array = draft.points
	var added := points.size() > _row_count
	_row_count = points.size()
	if points.is_empty():
		_rows = null
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_body.add_child(scroll)
	_rows = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
	list.minimum_size_changed.connect(func() -> void:
		scroll.custom_minimum_size.y = minf(list.get_combined_minimum_size().y, POINTS_H))
	scroll.add_child(list)
	scroll.set_deferred("scroll_vertical", 100000 if added else scrolled)
	for i in points.size():
		var p: Dictionary = points[i]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		list.add_child(line)
		var kind := "free" if p["city"] == "" else ("stop" if p["stop"] else "pass")
		var letter: String = LineLayer.letter(points, i)
		var mark := Control.new()
		mark.custom_minimum_size = Vector2(22, 22)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.draw.connect(func() -> void:
			LineLayer.draw_mark(mark, mark.size * 0.5, kind, letter, mark.get_theme_default_font()))
		line.add_child(mark)
		var words := Label.new()
		words.text = _point_name(p)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.autowrap_mode = TextServer.AUTOWRAP_WORD
		line.add_child(words)
		# Only the start has no switch, it is always a stop (words 3.5).
		if p["city"] != "" and i > 0:
			var options := [{"id": "stop", "label": tr("Stop")}, {"id": "pass", "label": tr("Pass")}]
			var index := i
			var toggle := PanelKit.segmented(line, options, "stop" if p["stop"] else "pass",  # i18n: ok option ids
				func(id: String) -> void: stop_set.emit(index, id == "stop"))
			toggle.get_child(0).tooltip_text = tr("Trains call here. A section of the line ends here.")
			toggle.get_child(1).tooltip_text = tr("The line goes by without a station. Nothing calls here and no section ends here.")
		var remove := PanelKit.icon_button("close", tr("Remove this point"), 16)  # i18n: ok an icon name
		var at := i
		remove.pressed.connect(func() -> void: remove_point.emit(at))
		remove.set_meta("remove_point", i)
		line.add_child(remove)


func _point_name(p: Dictionary) -> String:
	if p["city"] != "":
		return String(draft.city(p["city"]).city_name)
	var region := _region_name(p["region"])
	return tr("Free point") if region == "" else tr("Free point, %s") % region


func _region_name(region_id: String) -> String:
	for region in _loader.regions.get(_state.player_nation_id, []):
		if String(region.id) == region_id:
			return String(region.region_name)
	return ""


func _route(row: Dictionary, failed: int) -> void:
	if failed >= 0:
		PanelKit.heading(_body, tr("Route"))
		PanelKit.plain_line(_body, tr("No route inside %s for the marked stretch. Move one of its two points, or remove the last point.")
			% _loader.nation_name(_state.player_nation_id), PanelKit.Tone.PLAIN).set_meta("no_route", true)
		var out := PanelKit.button(tr("Remove the last point"), PanelKit.Size.L)
		out.pressed.connect(func() -> void: remove_point.emit(draft.points.size() - 1))
		out.set_meta("remove_last", true)
		PanelKit.buttons(_body).add_child(out)
		return
	if row.is_empty():
		return
	var km := {}
	for section in row["sections"]:
		for c in section["km"]:
			km[c] = float(km.get(c, 0.0)) + float(section["km"][c])
	var total := 0.0
	for c in km:
		total += float(km[c])
	PanelKit.heading(_body, tr("Route"))
	PanelKit.plain_line(_body, tr("%s km") % Num.f(total, 0), PanelKit.Tone.PLAIN)
	var bar := Control.new()
	bar.custom_minimum_size.y = 8
	bar.draw.connect(func() -> void:
		var x := 0.0
		for i in BAR.size():
			var w := bar.size.x * float(km.get(BAR[i], 0.0)) / maxf(total, 1.0)
			if w > 0.0:
				bar.draw_rect(Rect2(x, 0, maxf(w - 2.0, 1.0), bar.size.y), Color(UiTheme.TEXT, BAR_ALPHA[i]))
			x += w)
	_body.add_child(bar)
	var steps := {"plain": tr("Plain %s km"), "rolling": tr("Rolling %s km"), "hills": tr("Hills %s km"), "tunnel": tr("Tunnel %s km")}
	var said: Array = []
	for c in BAR:
		if float(km.get(c, 0.0)) >= 0.5:
			said.append(String(steps[c]) % Num.f(float(km[c]), 0))
	PanelKit.plain_line(_body, " · ".join(said), PanelKit.Tone.DIM)


## The route and cost rows while a stretch is traced: same heights, no stale figure (words 4).
func _pending() -> void:
	PanelKit.heading(_body, tr("Route"))
	PanelKit.plain_line(_body, tr("Tracing…"), PanelKit.Tone.PLAIN)
	var bar := Control.new()
	bar.custom_minimum_size.y = 8
	_body.add_child(bar)
	PanelKit.plain_line(_body, " ", PanelKit.Tone.DIM)
	PanelKit.heading(_body, tr("Cost"))
	PanelKit.plain_line(_body, tr("Tracing…"), PanelKit.Tone.PLAIN).theme_type_variation = UiTheme.FIGURE


## The figure fixed above, its items in the scroll (words 4: the figure stays in view).
func _cost(q: Dictionary, items: VBoxContainer) -> void:
	PanelKit.heading(_body, tr("Cost"))
	var figure := PanelKit.plain_line(_body, EffectsStrip.euros_text(float(q["estimate_eur"]) / 1e9), PanelKit.Tone.PLAIN)
	figure.theme_type_variation = UiTheme.FIGURE
	figure.set_meta("cost_total", true)
	var open_km := 0.0
	var open_eur := 0
	# One row a region for its tunnels: a mountain line has dozens, and the Opening block
	# stays in view. Filled in the order the line meets the regions.
	var tunnels := {}
	var water: Array = []
	for section in q["sections"]:
		for item in section["items"]:
			match String(item["kind"]):
				"open":
					open_km += float(item["km"])
					open_eur += int(item["eur"])
				"tunnel":
					var at := String(item.get("at", ""))
					var t: Dictionary = tunnels.get(at, {"n": 0, "km": 0.0, "longest": 0.0, "eur": 0})
					t["n"] += 1
					t["km"] += float(item["km"])
					t["longest"] = maxf(t["longest"], float(item["km"]))
					t["eur"] += int(item["eur"])
					tunnels[at] = t
				"water":
					water.append(item)
	if open_km > 0.0:
		_item(items, tr("Open line, %s km") % Num.f(open_km, 0), open_eur)
	for at in tunnels:
		_item(items, _tunnel_words(tunnels[at], _region_name(at)), int(tunnels[at]["eur"]))
	for item in water:
		_item(items, tr("Water crossing, %s km") % Num.f(float(item["km"]), 0), int(item["eur"]))
	var months := int(q["build_months"])
	var years := ceili(months / 12.0)
	PanelKit.plain_line(items, tr_n("Up to %s a year, for %d year.", "Up to %s a year, for %d years.", years)
		% [EffectsStrip.euros_text(float(q["estimate_eur"]) / maxi(months, 1) * 12.0 / 1e9), years], PanelKit.Tone.DIM)
	PanelKit.plain_line(items, tr("%s%% chance of one overrun ask during the build") % Num.f(100.0 * float(q["odds"]), 0), PanelKit.Tone.DIM)


## One region's tunnels in words; `region` is "" where the tunnel's middle is on no region's ring.
func _tunnel_words(t: Dictionary, region: String) -> String:
	var km := Num.f(float(t["km"]), 0)
	var n := int(t["n"])
	if n == 1:
		return tr("Tunnel, %s km, %s") % [km, region] if region != "" else tr("Tunnel %s km") % km
	var longest := Num.f(float(t["longest"]), 0)
	if region == "":
		return tr_n("%d tunnel, %s km, the longest %s km", "%d tunnels, %s km, the longest %s km", n) % [n, km, longest]
	return tr_n("%d tunnel, %s km, the longest %s km, %s", "%d tunnels, %s km, the longest %s km, %s", n) % [n, km, longest, region]


func _item(into: VBoxContainer, what: String, eur: int) -> void:
	var line := PanelKit.row(into, what, EffectsStrip.euros_text(eur / 1e9), PanelKit.Tone.PLAIN, 0.0)
	var key := line.get_child(0) as Label
	key.autowrap_mode = TextServer.AUTOWRAP_WORD
	(line.get_child(1) as Label).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.set_meta("cost_item", eur)


func _opening(q: Dictionary, into: VBoxContainer) -> void:
	var sections: Array = q["sections"]
	PanelKit.heading(into, tr("Opening"))
	PanelKit.plain_line(into, tr("The works advance from %s.") % String(draft.city(sections[0]["from"]).city_name), PanelKit.Tone.DIM)
	# The player's own vote, as the time bar's "Next vote" reads it.
	var vote := Trends.vote_date(_state.player())
	var election := vote.x * 12 + vote.y - 1
	for section in sections:
		var from = draft.city(section["from"])
		var to = draft.city(section["to"])
		var month := int(_state.year) * 12 + int(_state.month) - 1 + int(section["build_months"])
		var year := str(month / 12)
		var inside: String = draft.region_of_city(section["from"])
		var text := ""
		# The path may swing into a neighbour between two cities of one region. A line wholly
		# in one region says it once, above the main action.
		if _one_region(q) == "" and inside != "" and section["km_region"].keys() == [inside] \
				and inside == draft.region_of_city(section["to"]):
			text = tr("%s – %s opens in %s. Both ends are in %s, so no trip between regions changes.") % [from.city_name, to.city_name, year, _region_name(inside)]
		elif month < election:
			text = tr("%s – %s opens in %s, before the election.") % [from.city_name, to.city_name, year]
		else:
			text = tr("%s – %s opens in %s, after the election.") % [from.city_name, to.city_name, year]
		PanelKit.plain_line(into, text, PanelKit.Tone.PLAIN).set_meta("opening", true)


## One line above the main action, the first that applies (words 3.8), then the buttons.
func _foot(row: Dictionary, q: Dictionary, failed: int) -> void:
	var warning := ""
	if draft.tracing():
		warning = tr("Tracing…")
	elif failed >= 0:
		warning = ""  # the no-route block above says it, with its way out
	elif draft.points.is_empty():
		warning = ""  # the empty sheet is the prompt and the rule alone (words 4)
	elif not draft.ends_in_city():
		warning = tr("The line must end in a city. Click a ringed city.")
	elif _one_region(q) != "":
		warning = tr("This line stays inside %s: no trip between regions gets faster. The works still bring jobs.") \
			% _region_name(_one_region(q))
	if warning != "":
		PanelKit.plain_line(_body, warning, PanelKit.Tone.PLAIN).set_meta("warning", true)
	var buttons := PanelKit.buttons(_body)
	var add := PanelKit.button(tr("Add to the finance bill"), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
	add.theme_type_variation = UiTheme.PRIMARY
	add.disabled = row.is_empty() or not draft.ends_in_city()
	add.set_meta("add_to_bill", true)
	add.pressed.connect(func() -> void: add_pressed.emit())
	buttons.add_child(add)
	var cancel := PanelKit.button(tr("Cancel"), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
	cancel.pressed.connect(func() -> void: cancel_pressed.emit())
	buttons.add_child(cancel)
	if refusal != "":
		PanelKit.plain_line(_body, refusal, PanelKit.Tone.BAD).set_meta("refusal", true)


## The one region the quoted line runs through, "" for none or several: read from its path,
## never from its points.
func _one_region(q: Dictionary) -> String:
	var through := {}
	for section in q.get("sections", []):
		through.merge(section["km_region"])
	return String(through.keys()[0]) if through.size() == 1 else ""
