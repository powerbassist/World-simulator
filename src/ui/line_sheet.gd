extends PanelContainer

## V5.4d card I2: the "New line" sheet, in the inbox's place while a line is drawn
## (docs/design/v5.4d-words.md section 3). It shows what LineDraft holds and what the quote
## returns, and asks line_mode.gd for everything else; no figure of its own.
##
## A block the sim cannot fill yet is absent, never empty (words section 4): stations,
## bridges and the partner's part wait on their sim cards. "What it changes" is the what-if
## (line_whatif.gd), run one unit a frame: the sheet holds the job and line_whatif_block.gd
## draws it.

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
const Changes = preload("res://src/ui/line_whatif_block.gd")
const LineWhatIf = preload("res://src/sim/line_whatif.gd")
const Lines = preload("res://src/sim/lines.gd")
const Projects = preload("res://src/sim/projects.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const DoorRefusal = preload("res://src/ui/door_refusal.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const TipOn = preload("res://src/ui/tip_on.gd")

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
## The drag how-to was on screen: released, it is told for good (HintOnce).
var _drag_hinted := false

var _loader
var _state
var _body: VBoxContainer
var _rows: ScrollContainer
var _row_count := 0
## The what-if's job and the [row, month, feeds] it answers, kept across a rebuild of the sheet.
var _job: Dictionary = {}
var _job_key: Array = []
## The last answer that landed, [result, its key]: shown while only the month differs from the one being asked, so a
## month turning does not blank the figures of an unchanged line.
var _landed: Array = []
var _quote: Dictionary = {}
var _changes: VBoxContainer
var _warning: Label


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
	_changes = null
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
			_start_job(row, q)
			_changes = VBoxContainer.new()
			_changes.add_theme_constant_override("separation", PanelKit.SECTION_SEPARATION)
			middle.add_child(_changes)
	_body.add_child(scroll)
	scroll.add_child(middle)
	_foot(row, q, failed)
	if _changes == null:
		# No block, no reader: the job stops with it.
		_job = {}
		_job_key = []
		_landed = []
	_fill_changes()


func _process(_delta: float) -> void:
	if _job.is_empty() or LineWhatIf.done(_job) or not is_visible_in_tree():
		return
	LineWhatIf.run_unit(_job)
	if LineWhatIf.done(_job):
		_fill_changes()


## Every unit at once, for a test and tools/screenshot.gd: the game spreads them a frame apart.
func finish_changes() -> void:
	while not _job.is_empty() and not LineWhatIf.done(_job):
		LineWhatIf.run_unit(_job)
	_fill_changes()


## A new job only when something the answer is read from has moved: a drag's prompt or a
## refusal rebuilds the sheet and must not start the answer over. Nor may a month turning
## alone under a job still running: at speed a long line's answer would never land.
func _start_job(row: Dictionary, q: Dictionary) -> void:
	var key := [row, _month(), _feeds()]
	_quote = q
	if key == _job_key or (not _job_key.is_empty() and key[0] == _job_key[0] and key[2] == _job_key[2]
			and not LineWhatIf.done(_job)):
		return
	_job_key = key
	_job = LineWhatIf.start(_state, _loader, _state.player(), row)


## What else line_whatif.start reads, as far as it tells two answers apart: the nation's line
## worth, its rail works and the register's lines. No months left: those turn with the month.
func _feeds() -> Array:
	var ns = _state.player()
	var out: Array = [ns.line_worth_pct]
	for work in Projects.rail_works(ns, _loader):
		out.append([work["id"], work["done"]])
	for id in _state.nations:
		for prog in _state.nations[id].unit_programmes:
			if Lines.is_line(prog):
				out.append([prog.get("id", ""), prog.get("sections", []).map(func(s): return s.get("state", ""))])
	return out


func _month() -> int:
	return int(_state.year) * 12 + int(_state.month) - 1


## The block and the line above the main action, alone: a whole rebuild here would drop the
## keyboard's place and the scroll.
func _fill_changes() -> void:
	if _changes == null or _job.is_empty():
		return
	for child in _changes.get_children():
		_changes.remove_child(child)
		child.queue_free()
	if LineWhatIf.done(_job):
		_landed = [_job["result"], _job_key]
	var same: bool = not _landed.is_empty() and _landed[1][0] == _job_key[0] and _landed[1][2] == _job_key[2]
	var answer: Dictionary = _landed[0] if same else {}
	# The player's own vote, as the time bar's "Next vote" reads it.
	var vote := Trends.vote_date(_state.player())
	# The month the answer's job was started in: its figures are that month's.
	var ctx := {"loader": _loader, "draft": draft, "quote": _quote, "answer": answer,
		"month": _landed[1][1] if same else _job_key[1],
		"vote": vote.x * 12 + vote.y - 1, "other_worth": float(_state.player().line_worth_pct)}
	Changes.fill(_changes, ctx)
	var said := Changes.warning(ctx)
	if said != "" and is_instance_valid(_warning) and _warning.text == "":
		_warning.text = said  # i18n: row-ok line_whatif_block.gd already shown text
		_warning.visible = true


func _header() -> void:
	var line := HBoxContainer.new()
	_body.add_child(line)
	var title := PanelKit.heading(line, tr("New line"))
	TipOn.put(title, _rule())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cross := PanelKit.icon_button("close", tr("Cancel"))  # i18n: ok an icon name
	cross.pressed.connect(func() -> void: cancel_pressed.emit())
	line.add_child(cross)
	var options: Array = []
	for id in MODES:
		options.append({"id": id, "label": tr(RegisterLines.MODE_WORDS[id])})
	PanelKit.segmented(_body, options, draft.mode, func(id: String) -> void: mode_picked.emit(id))


## The two how-tos a profile is told once (HintOnce): the first line it ever draws. The
## first point ends the first, a released drag the second; after that the sheet says nothing.
func _prompt() -> void:
	var text := ""
	if not draft.points.is_empty():
		HintOnce.mark("line_first_point")
	if dragging:
		_drag_hinted = true
		if not HintOnce.seen("line_drag"):
			text = tr("Escape puts the point back.")
	else:
		if _drag_hinted:
			HintOnce.mark("line_drag")
			_drag_hinted = false
		if draft.points.is_empty() and not HintOnce.seen("line_first_point"):
			text = tr("Click a city to start. Click along the way to steer.")
	if text != "":
		PanelKit.plain_line(_body, text, PanelKit.Tone.PLAIN)


## What a line is, on the sheet's title: where it starts and ends, and how the game finds the way.
func _rule() -> String:
	if draft.mode == "high_speed":
		return tr("A high-speed line starts and ends in a city. Between the two, click a ringed city to add a stop, or anywhere else to steer the line. The game finds the way: round water, along valleys, under mountains.")
	return tr("A railway starts and ends in a city. Between the two, click a ringed city to add a stop, or anywhere else to steer the line. The game finds the way: round water, along valleys, under mountains.")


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
	PanelKit.figure_unit(_body, tr("%s km") % Num.f(total, 0))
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
	PanelKit.figure_unit(_body, EffectsStrip.euros_text(float(q["estimate_eur"]) / 1e9), true).set_meta("cost_total", true)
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
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	into.add_child(line)
	var key := PanelKit.plain_line(line, what, PanelKit.Tone.PLAIN)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PanelKit.figure_unit(line, EffectsStrip.euros_text(eur / 1e9)).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.set_meta("cost_item", eur)


## Why the finished line could not be added now, "" when it can: the line already held (the bill keeps it once,
## by FinanceRows' own comparison), else the gate's own answer (FinanceBill.refusal, programmes at once included).
func gate() -> String:
	var row: Dictionary = draft.row()
	if row.is_empty():
		return ""
	var held: Array = (_state.player().tabled_bill.get("finance", {}) as Dictionary).get(FinanceRows.UNITS, [])
	for kept in held:
		if FinanceRows.same_units_row(kept, row):
			return tr("This line is already in the finance bill.")
	return DoorRefusal.text(_state, _loader, FinanceBill.refusal(_state, _loader, {FinanceRows.UNITS: [row]}))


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
	# Held even when empty: the what-if's own warning lands in it later.
	_warning = PanelKit.plain_line(_body, warning, PanelKit.Tone.PLAIN)
	_warning.visible = warning != ""
	_warning.set_meta("warning", true)
	var buttons := PanelKit.buttons(_body)
	var add := PanelKit.button(tr("Add to the finance bill"), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
	add.theme_type_variation = UiTheme.PRIMARY
	var gated := gate()
	add.disabled = row.is_empty() or not draft.ends_in_city() or gated != ""
	add.set_meta("add_to_bill", true)
	add.pressed.connect(func() -> void: add_pressed.emit())
	buttons.add_child(add)
	var cancel := PanelKit.button(tr("Cancel"), PanelKit.Size.L, PanelKit.BTN_H_MAIN)
	cancel.pressed.connect(func() -> void: cancel_pressed.emit())
	buttons.add_child(cancel)
	var said := refusal if refusal != "" else gated
	if said != "":
		PanelKit.plain_line(_body, said, PanelKit.Tone.BAD).set_meta("refusal", true)

