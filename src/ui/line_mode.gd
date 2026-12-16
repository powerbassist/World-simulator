extends Node

## V5.4d card I2: drawing a line (flow B, the line follows you). It opens the draft, its map
## layer and its sheet, holds the screen stack's placement rank as station_mode.gd does,
## runs the search in its frame budget, and tables the finished line in the finance bill.
## Made by regions_shell.gd: main.gd is at its size ratchet.

const LineDraft = preload("res://src/ui/line_draft.gd")
const LineLayer = preload("res://src/ui/line_layer.gd")
const HintOnce = preload("res://src/ui/hint_once.gd")
const LineSheet = preload("res://src/ui/line_sheet.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const ConfirmCard = preload("res://src/ui/confirm_card.gd")
const DoorRefusal = preload("res://src/ui/door_refusal.gd")
const EffectsStrip = preload("res://src/ui/effects_strip.gd")
const Inbox = preload("res://src/ui/inbox.gd")
const Num = preload("res://src/ui/num.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const DateText = preload("res://src/ui/date_text.gd")
const RegisterLines = preload("res://src/ui/register_lines.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")

## The search's share of a frame (the parent's ruling, flow B).
const BUDGET_USEC := 8000

var draft  # LineDraft
var layer: Control
var sheet: PanelContainer

var _main
var _key: PanelContainer
var _confirm
## What a dropped draft goes on to (holds()); empty when Escape itself asked.
var _then := Callable()
var _drawn := -1
var _looked := -1
var _month := -1
var _covered := false
## The pointer, for the tag: its screen spot, the point it would make, the refusal if none.
var _at := Vector2.ZERO
var _next: Dictionary = {}
var _refused := ""
var _grabbed := -1
## Whether the pointer rests on the map's layer, so its line can be drawn again after an edit.
var _over := false


func setup(main) -> void:
	_main = main


func is_open() -> bool:
	return draft != null


func open() -> void:
	if is_open():
		# A draft waiting behind a tab (or the station sheet) comes back, its points kept.
		_main._station.close()
		_main._windows.close_all()
		return
	var errors: Array[String] = []
	var grid := LineDraft.load_grid(errors)
	if grid.is_empty():
		push_error("line_mode: %s" % [errors])
		return
	_main._station.close()
	_main._windows.close_all()
	draft = LineDraft.new(_main._loader, _main._state, grid)
	layer = LineLayer.new()
	layer.setup(_main._map_view, draft)
	_main._map_view.add_child(layer)
	sheet = LineSheet.new()
	sheet.setup(_main._loader, _main._state, draft)
	var area: Control = _main._hud.inbox.get_parent()
	area.add_child(sheet)
	layer.sheet = sheet
	sheet.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	sheet.offset_left = -Inbox.WIDTH
	_key = _map_key()
	area.add_child(_key)
	_wire()
	_main._stack.hold(ScreenStack.PLACEMENT, escape)
	_covered = false
	_drawn = -1


func close() -> void:
	if not is_open():
		return
	for node in [layer, sheet, _key]:
		node.get_parent().remove_child(node)
		node.queue_free()
	layer = null
	sheet = null
	_key = null
	draft = null
	_next = {}
	_grabbed = -1
	_over = false
	_main._stack.release(ScreenStack.PLACEMENT)
	_main._hud.inbox.visible = _main._windows.open_ids().is_empty()
	_main._hud.map_legend.visible = _main._windows.open_ids().is_empty()


## Escape: a drag goes back first; two points or more are worth asking about (words E7).
func escape() -> void:
	if layer.drop_grab():
		HintOnce.mark("line_drag")  # the player knows Escape puts the point back
		_let_go()
		return
	if draft.points.size() < 2:
		close()
		return
	_ask(Callable())


## Another placement wants the map. A draft worth asking about holds it (true) and runs `then`
## once dropped; a shorter one is closed at once, as Escape would.
func holds(then: Callable) -> bool:
	if not is_open():
		return false
	if draft.points.size() < 2:
		close()
		return false
	_ask(then)
	return true


func _ask(then: Callable) -> void:
	if _confirm == null:
		_confirm = ConfirmCard.on_stack(self)
		_confirm.confirmed.connect(_drop)
		# Asked from a tab, putting the card away gives the map back: Keep drawing, Escape, and Drop
		# the line too (it hides first), whose `then` closes the tabs anyway.
		_confirm.visibility_changed.connect(func() -> void:
			if not _confirm.visible and _then.is_valid():
				_main._windows.close_all())
	_then = then
	_confirm.ask(tr("Drop this line?"), tr("Drop the line"))
	(_confirm.find_child("Cancel", true, false) as Button).text = tr("Keep drawing")


func _drop() -> void:
	close()
	if _then.is_valid():
		_then.call()


## Nothing held any more: no drag, no pointer's line.
func _let_go() -> void:
	_grabbed = -1
	_over = false
	sheet.dragging = false
	_next = {}
	_refused = ""
	_look([])
	layer.show_tag(Vector2.ZERO, [])
	sheet.refresh()


func commit() -> void:
	var row: Dictionary = draft.row()
	if row.is_empty():
		return
	# The sheet's own word first (a line already in the bill is kept once, never added): the sheet stays open.
	var why: String = sheet.gate()
	if why != "":
		sheet.refusal = why
		sheet.refresh()
		return
	var answer: Dictionary = FinanceBill.table(_main._state, _main._loader, {FinanceRows.UNITS: [row]})
	if not bool(answer.get("tabled", false)):
		sheet.refusal = DoorRefusal.text(_main._state, _main._loader, answer)
		sheet.refresh()
		return
	_say_added(row, answer)
	close()
	_main._windows.mark_all_dirty()


## The mode closes on a yes, so the inbox says what went in and when the bill divides.
func _say_added(row: Dictionary, answer: Dictionary) -> void:
	var said := Strings.t("%s: it divides on %s.")
	if bool(_main._state.player().tabled_bill.get("forced", false)):
		said = Strings.t("%s: adopted without a vote on %s.")
	var when := DateText.day_long(int(answer["vote_day"]), int(answer["vote_month"]))
	_main._hud.inbox.push(Strings.t("In the finance bill"), said % [RegisterLines.drawn_name(_main._loader, row), when])


func _process(_delta: float) -> void:
	if not is_open():
		return
	# A tab opened while drawing takes the screen; the draft waits behind it.
	var covered: bool = not _main._windows.open_ids().is_empty()
	for node in [layer, sheet, _key]:
		node.visible = not covered
	# Hidden, the draft holds no rank: Escape and the letters are the tab's.
	if covered != _covered:
		_covered = covered
		if covered:
			_main._stack.release(ScreenStack.PLACEMENT)
			# A hidden layer never gets the release (a tab's hotkey mid-drag).
			layer.release()
			_let_go()
		else:
			_main._stack.hold(ScreenStack.PLACEMENT, escape)
	if covered:
		return
	_main._hud.inbox.visible = false
	_main._hud.map_legend.visible = false
	draft.step(BUDGET_USEC)
	# The price and the opening years are read against today, once its month has closed.
	var month: int = _main._state.year * 12 + _main._state.month
	if month != _month and not _main._month_runner.running():
		_month = month
		_drawn = -1
	if draft.revision != _drawn:
		_drawn = draft.revision
		sheet.refusal = ""
		_looked = draft.looked
		sheet.refresh()
		layer.rings = _ringed()
		layer.queue_redraw()
		_tag()
	elif draft.looked != _looked:
		# The pointer's line alone: a rebuilt sheet would drop the focus and the refusal.
		_looked = draft.looked
		layer.queue_redraw()
		_tag()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open() or not layer.visible or not event.pressed or event.is_echo():
		return
	# Not under the "Drop this line?" card, nor under a point in the hand (its index would move).
	if _main._stack.top() > ScreenStack.PLACEMENT or sheet.dragging:
		return
	if event.keycode == KEY_BACKSPACE and not draft.points.is_empty():
		_edit(func() -> void: draft.remove(draft.points.size() - 1))
	elif event.keycode == KEY_Z and event.is_command_or_control_pressed():
		_edit(draft.undo)
	else:
		return
	get_viewport().set_input_as_handled()


func _wire() -> void:
	sheet.mode_picked.connect(func(id: String) -> void: _edit(func() -> void: draft.set_mode(id)))
	sheet.remove_point.connect(func(i: int) -> void: _edit(func() -> void: draft.remove(i)))
	sheet.stop_set.connect(func(i: int, stop: bool) -> void: _edit(func() -> void: draft.set_stop(i, stop)))
	sheet.add_pressed.connect(commit)
	sheet.cancel_pressed.connect(escape)
	layer.hovered.connect(_on_hovered)
	layer.left.connect(func() -> void:
		if _grabbed < 0:
			_over = false
			_next = {}
			_refused = ""
			_look([])
			layer.show_tag(Vector2.ZERO, []))
	layer.clicked.connect(_on_clicked)
	layer.point_clicked.connect(_on_point_clicked)
	layer.dragged.connect(_on_dragged)
	layer.dropped.connect(_on_dropped)


## The city under the pointer ("" for none) and the lon/lat there: one answer for the tag, the click and the drag.
func _under(at: Vector2) -> Array:
	return [layer.city_under(at), _main._map_view._screen_to_lonlat(at)]


## The point a click at `at` would make, and the refusal when it would make none.
func _would_click(at: Vector2) -> void:
	_at = at
	_refused = ""
	var under := _under(at)
	var city: String = under[0]
	_next = {}
	var home: String = _main._loader.nation_name(_main._state.player_nation_id)
	if city != "" and draft.city(city) == null:
		_refused = tr("Start in a city of %s.") % home if draft.points.is_empty() else tr("For now a line stays inside %s.") % home
	elif draft.points.is_empty() and city == "":
		var near: bool = _main._map_view._zoom >= _main._map_view.CITY_MIN_ZOOM
		_refused = tr("Start in a city.") if near else tr("Zoom in to pick a city.")
	elif draft.index_of_city(city) >= 0:
		return  # a city already on the line is not a target
	else:
		_next = draft.point_at(under[1], city)
		if _next.is_empty():
			_refused = tr("For now a line stays inside %s.") % home


## An edit that is not the pointer's own (a key, a button of the sheet): the pointer's line and its tag are
## read again from where it rests, so they never show a point the draft no longer holds.
func _edit(change: Callable) -> void:
	change.call()
	if _over and _grabbed < 0:
		_on_hovered(_at)


func _on_hovered(at: Vector2) -> void:
	_over = true
	_would_click(at)
	var through: Array = []
	if not _next.is_empty() and not draft.points.is_empty():
		through = draft.points + [_next]
	_look(through)
	_tag()


func _on_clicked(at: Vector2) -> void:
	_would_click(at)
	if _next.is_empty():
		_tag()
		return
	# The point first: clearing the pointer's line first would drop the stretch just traced.
	if _next["city"] != "":
		draft.add_city(_next["city"])
	else:
		draft.add_point(_next["lonlat"])
	HintOnce.mark("line_first_point")
	_look([])
	_next = {}


## A click on a point already placed: its row takes the keyboard.
func _on_point_clicked(index: int) -> void:
	for node in sheet.find_children("*", "Button", true, false):  # i18n: ok a class name
		if int(node.get_meta("remove_point", -1)) == index:
			node.grab_focus()


func _on_dragged(index: int, at: Vector2) -> void:
	_grabbed = index
	_at = at
	if not sheet.dragging:
		sheet.dragging = true
		sheet.refresh()  # the drag's own prompt: a drag changes nothing the sheet rebuilds on
	var under := _under(at)
	var p: Dictionary = draft.moved(index, under[1], under[0])
	if p.is_empty():
		_look([])
	else:
		var through: Array = draft.points.duplicate()
		through[index] = p
		_look(through)
	_tag()


func _on_dropped(index: int, at: Vector2) -> void:
	_grabbed = -1
	sheet.dragging = false
	HintOnce.mark("line_drag")
	var under := _under(at)
	if not draft.preview.is_empty():
		draft.move(index, under[1], under[0])
	_look([])
	layer.show_tag(Vector2.ZERO, [])
	_drawn = -1


func _look(through: Array) -> void:
	draft.look(through)
	layer.queue_redraw()


## The pointer's tag (words 3.4): what the click is, then what it adds.
func _tag() -> void:
	if layer == null:
		return
	if _refused != "" and _grabbed < 0:
		layer.show_tag(_at, [_refused])
		return
	var through: Array = draft.preview
	var lines: Array = []
	if _grabbed < 0:
		if _next.is_empty():
			layer.show_tag(_at, [])
			return
		if _next["city"] == "":
			lines.append(tr("Free point"))
		else:
			var name := String(draft.city(_next["city"]).city_name)
			lines.append((tr("Start at %s") if draft.points.is_empty() else tr("Stop at %s")) % name)
	if not through.is_empty():
		lines.append_array(_added(through))
	layer.show_tag(_at, lines)


## What `through` adds to the line as it stands, or "Tracing…".
func _added(through: Array) -> Array:
	var after: Dictionary = draft.row_of(through)
	if after.is_empty():
		for i in range(1, through.size()):
			var r: Dictionary = draft.result_between(through[i - 1], through[i])
			if not r.is_empty() and not bool(r["ok"]):
				return []
		return [tr("Tracing…")]
	var now := _totals(draft.partial_row())
	var then := _totals(after)
	var signed := _grabbed >= 0
	var km: float = then["km"] - now["km"]
	var out: Array = [tr("%s km") % (Num.fs(km, 0) if signed else "+" + Num.f(km, 0))]
	var tunnels: int = then["tunnels"] - now["tunnels"]
	if tunnels != 0:
		out.append(tr_n("%d tunnel, %s km", "%d tunnels, %s km", absi(tunnels)) % [tunnels, Num.f(then["tunnel_km"] - now["tunnel_km"], 0)])
	var money: int = then["eur"] - now["eur"]
	var text := EffectsStrip.euros_text(money / 1e9)
	out.append("+" + text if money >= 0 else text)
	return out


func _totals(row: Dictionary) -> Dictionary:
	var out := {"km": 0.0, "tunnels": 0, "tunnel_km": 0.0, "eur": 0}
	if row.is_empty():
		return out
	var q: Dictionary = sheet.quote(row)
	out["eur"] = int(q["estimate_eur"])
	for section in row["sections"]:
		for c in section["km"]:
			out["km"] += float(section["km"][c])
		for item in section["items"]:
			if item["kind"] == "tunnel":
				out["tunnels"] += 1
				out["tunnel_km"] += float(item["km"])
	return out


## The cities a click would snap to: the played nation's, but those already on the line.
func _ringed() -> Array:
	var out: Array = []
	for region in _main._loader.regions.get(_main._state.player_nation_id, []):
		for city in region.cities:
			if draft.index_of_city(String(city.id)) < 0:
				out.append(city.lonlat)
	return out


## The map's key to the draft's signs (words L7), where the legend stands.
func _map_key() -> PanelContainer:
	var plate := PanelContainer.new()
	plate.theme_type_variation = UiTheme.PLATE
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	plate.add_child(line)
	for sign in [["open", tr("Open line")], ["tunnel", tr("Tunnel")]]:
		var mark := Control.new()
		mark.custom_minimum_size = Vector2(24, 12)
		var dashed: bool = sign[0] == "tunnel"
		mark.draw.connect(func() -> void:
			var y := mark.size.y * 0.5
			if dashed:
				mark.draw_dashed_line(Vector2(0, y), Vector2(mark.size.x, y), UiTheme.WARN, 3.0, 6.0)
			else:
				mark.draw_line(Vector2(0, y), Vector2(mark.size.x, y), UiTheme.WARN, 3.0))
		line.add_child(mark)
		var words := Label.new()
		words.text = sign[1]
		line.add_child(words)
	plate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return plate
