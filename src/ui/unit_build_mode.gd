extends "res://src/ui/station_mode.gd"

## V5.4 build model step 4: "Build here" for a hospital or a school. The station's placement
## screen (station_mode.gd: rank, cover, one exit), the region ringed where the pin would be,
## and at the end the finance bill exactly as the register tables it. Read the register panel
## for its refusal; never open it.

const UnitBuildSheet = preload("res://src/ui/unit_build_sheet.gd")
const NeedLens = preload("res://src/ui/need_lens.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Num = preload("res://src/ui/num.gd")
const RegisterPanel = preload("res://src/ui/register_panel.gd")
const DoorRefusal = preload("res://src/ui/door_refusal.gd")
const Units = preload("res://src/sim/units.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UK = preload("res://src/sim/units_constants.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const FinanceRows = preload("res://src/sim/finance_rows.gd")
const DateText = preload("res://src/ui/date_text.gd")

var type_id := ""
var region_id := ""
var count := 1
## {type, region, month} of the warning card waiting when the sheet opened, {} without one.
var _warned := {}
## NeedLens.read() of the sheet's type, {} without one: the map's tint.
var _lens := {}
## Units.need() by region for the sheet's type and count: two previews a call, and the pointer
## asks on every motion. _refresh clears it.
var _needs := {}


## The name is how station_mode.gd finds this node to close it.
func setup(main) -> void:
	name = "UnitBuildMode"  # i18n: ok a node name, station_mode.gd finds it
	super(main)


func _make_sheet() -> PanelContainer:
	return UnitBuildSheet.new()


## `type` "" picks the first the region holds; `warning_month` >= 0 is a region warning's card
## waiting, which starts at the type's band_units as the register's warning door does.
func open_units(type: String, region: String, warning_month := -1) -> void:
	if _draft_holds(open_units.bind(type, region, warning_month)):
		return
	_main._station.close()  # either build sheet: one placement at a time
	region_id = region
	type_id = type
	_pick_type()
	count = 1
	_warned = {}
	if warning_month >= 0 and type_id != "":
		count = int(_main._loader.unit_types[type_id]["band_units"])
		_warned = {"type": type, "region": region, "month": warning_month}
	_show()


func _types_here(region: String) -> Array:
	var loader = _main._loader
	var nation: String = _main._state.player_nation_id
	return RegisterPanel.offered_types(loader, nation).filter(
		func(id: String) -> bool: return Units.start_capacity(loader, nation, id, region) > 0.0)


func _pick_type() -> void:
	var here := _types_here(region_id)
	if not here.has(type_id):
		type_id = "" if here.is_empty() else String(here[0])


## The sheet's order, in its own region or the one the pointer is on.
func _programme(region: String = "") -> Dictionary:
	return {"type": type_id, "op": UK.OP_BUILD, "rows": [{"region": region if region != "" else region_id, "units": count}]}


func _register():
	return _main._windows.content("register")


## The region under a lonlat among the player's own, {} off their ground.
func place(lonlat: Vector2) -> Dictionary:
	var id := Region.region_at_lonlat(_main._loader.region_rings, lonlat.x, lonlat.y)
	for region in _main._state.regions.get(_main._state.player_nation_id, []):
		if String(region.id) == id:
			return {"id": id, "region": String(region.region_name)}
	return {}


func order() -> void:
	if type_id == "":
		return
	# A fresh order: it adds to what the bill holds here (FinanceRows.merge's `add`).
	var answer: Dictionary = FinanceBill.table(_main._state, _main._loader, {FinanceRows.UNITS: [_programme()]}, false, true)
	if not bool(answer.get("tabled", false)):
		sheet.refusal = DoorRefusal.text(_main._state, _main._loader, answer)
		sheet.refresh()
		return
	_say_added(answer)
	close()
	_main._windows.mark_all_dirty()


## The sheet closes on a yes, so the inbox says what went in and when the bill divides.
func _say_added(answer: Dictionary) -> void:
	var said := Strings.tn("%d unit of %s: it divides on %s.", "%d units of %s: it divides on %s.", count)
	if bool(_main._state.player().tabled_bill.get("forced", false)):
		said = Strings.tn("%d unit of %s: adopted without a vote on %s.", "%d units of %s: adopted without a vote on %s.", count)
	var name := Strings.row_name("units", Units.row(_main._loader, type_id))
	_main._hud.inbox.push(Strings.t("In the finance bill"), said % [count, name, DateText.day_long(int(answer["vote_day"]), int(answer["vote_month"]))])


func _refresh() -> void:
	_month = _today()
	var state = _main._state
	var loader = _main._loader
	var ns = state.player()
	_pick_type()
	_needs = {}
	# V5.4 C1: the need lens's tint behind the sheet, the picked region ringed.
	var regions: Array = state.regions.get(ns.id, [])
	_lens = {} if type_id == "" else NeedLens.read(ns, loader, regions, type_id)
	overlay.select(region_id)
	overlay.fill_alpha = MapRegions.FILL_ALPHA
	var tint := {} if _lens.is_empty() else NeedLens.tint(_lens, regions)
	# A marked region keeps the lens's red under the ring; any other picked one is filled in the accent,
	# since the ring alone reads as the home outline, the same accent.
	if not (_lens.get("band", {}) as Dictionary).has(region_id):
		tint[region_id] = {"tone": UiTheme.accent(), "label": String((tint.get(region_id, {}) as Dictionary).get("label", ""))}  # i18n: row-ok the lens's own figure, built through Num
	overlay.set_tint(tint)
	overlay.set_hatch([] if _lens.is_empty() else NeedLens.hatched(_lens))
	sheet.in_bill = _in_bill(region_id)
	sheet.types = _types_here(region_id).map(
		func(id: String) -> Dictionary: return {"id": id, "name": Strings.row_name("units", Units.row(loader, id))})
	sheet.type_id = type_id
	sheet.region_id = region_id
	sheet.count = count
	# The warning's line and its Leave it show on the warned type and region only, as the register's bar did.
	var warned: bool = _warned.get("type") == type_id and _warned.get("region") == region_id
	sheet.warning_month = int(_warned["month"]) if warned else -1
	for region in regions:
		if String(region.id) == region_id:
			sheet.region_name = String(region.region_name)
	if type_id == "":
		sheet.why = ""
		sheet.refusal = ""
		sheet.quote = {}
		sheet.priced = 0
		sheet.refresh()
		_retag()
		return
	var programme := _programme()
	sheet.unit_text = Strings.row("units", type_id, "figure.unit", String((Units.row(loader, type_id).get("figure", {}) as Dictionary).get("unit", "")))
	var need := _need(region_id)
	# No read (the sim gives {}): the sheet draws no figure rows.
	sheet.has_need = not need.is_empty()
	sheet.now = float(need.get("figure", 0.0))
	sheet.gap = float(need.get("gap", 0.0))
	sheet.after = float(need.get("figure_after", 0.0))
	sheet.gap_after = float(need.get("gap_after", 0.0))
	sheet.nation = Units.national_figure(ns, loader, type_id)
	# The gate's own words for an order that adds (the register's dedup is for its re-tabled text).
	sheet.why = DoorRefusal.text(state, loader, FinanceBill.refusal(state, loader, {FinanceRows.UNITS: [programme]}, false, false, true))
	sheet.refusal = sheet.why
	var folded := _folded(programme)
	if folded.is_empty():
		sheet.quote = UnitPrice.quote(state, ns, loader, programme)
		sheet.priced = 0
	else:
		sheet.quote = folded["quote"]
		var units := int(folded["rows"][0]["units"])
		sheet.priced = units if units != count else 0
	sheet.refresh()
	_retag()


## The units rows of the tabled finance bill.
func _tabled() -> Array:
	return (_main._state.player().tabled_bill.get("finance", {}) as Dictionary).get(FinanceRows.UNITS, [])


## The sim's read of the region, today and once the units building here, the bill's and this order's are open.
func _need(region: String) -> Dictionary:
	if not _needs.has(region):
		_needs[region] = Units.need(_main._state.player(), _main._loader, type_id, region, _building(region) + _in_bill(region) + count)
	return _needs[region]


## Units of the sheet's type already BUILDING in a region (voted, not open yet): the sim's preview counts only the
## open ones, so without them "Once it opens" would fall when the bill passes. No sim helper counts them.
func _building(region: String) -> int:
	var units := 0
	for p in _main._state.player().unit_programmes:
		if String(p.get("state", "")) == UK.STATE_BUILDING and String(p.get("type", "")) == type_id and String(p.get("op", "")) == UK.OP_BUILD:
			for r in p.get("rows", []):
				if String(r.get("region", "")) == region:
					units += int(r.get("units", 0))
	return units


## Units of the sheet's type the tabled finance bill already holds for a region.
func _in_bill(region: String) -> int:
	var units := 0
	for p in _tabled():
		if String(p.get("type", "")) == type_id and String(p.get("op", "")) == UK.OP_BUILD:
			for r in p.get("rows", []):
				if String(r.get("region", "")) == region:
					units += int(r.get("units", 0))
	return units


## The row the bill would hold for this place once the order is added: the order folded into a
## held row of the same type and region, so its quote prices the region's whole order, the units
## already there included. {} when the sim refuses the text (no quote): the order is then priced
## alone, for the sheet to show beside the reason.
func _folded(programme: Dictionary) -> Dictionary:
	var drafted: Dictionary = FinanceBill.drafted(_main._state, _main._loader, {FinanceRows.UNITS: [programme]}, true)
	for row in drafted.get(FinanceRows.UNITS, []):
		var rows: Array = row.get("rows", [])
		if row.has("quote") and String(row.get("type", "")) == type_id and String(row.get("op", "")) == UK.OP_BUILD \
				and rows.size() == 1 and String(rows[0].get("region", "")) == region_id:
			return row
	return {}


func _wire() -> void:
	sheet.kind_picked.connect(func(id: String) -> void:
		type_id = id
		_refresh())
	sheet.count_stepped.connect(func(by: int) -> void:
		count = clampi(count + by, 1, RegisterPanel.COUNT_MAX)
		_refresh())
	sheet.leave_pressed.connect(func() -> void:
		_register().warning_left.emit(type_id, region_id)
		close())
	sheet.order_pressed.connect(order)
	sheet.cancel_pressed.connect(close)
	layer.hovered.connect(_on_hovered)
	layer.left.connect(func() -> void: layer.show_tag(Vector2.ZERO, []))
	layer.clicked.connect(_on_clicked)


## The pointer always answers: what a click would do there, or why it would do nothing.
func _on_hovered(at: Vector2) -> void:
	_at = at  # here, not on `hovered` alone: a click is a pointer position too
	var there := place(_main._map_view._screen_to_lonlat(at))
	if there.is_empty():
		layer.show_tag(at, [tr("Not in %s.") % _main._loader.nation_name(_main._state.player_nation_id)])
		return
	var lines: Array = [there["region"]]
	var row: Dictionary = _lens.get("by_id", {}).get(String(there["id"]), {})
	if not row.is_empty():
		lines.append("%s %s" % [Num.f(float(row["figure"]), 2), sheet.unit_text])
		lines.append(NeedLens.gap_words(float(row["gap"])))
		var need := _need(String(there["id"]))
		if not need.is_empty():
			lines.append(tr("Once it opens: %s · %s") % [Num.f(float(need["figure_after"]), 2), NeedLens.gap_words(float(need["gap_after"]))])
		if int(row["opens"]) >= 0:
			lines.append(tr("A build under way opens in %d.") % NeedLens.opens_year(int(row["opens"])))
	var act := tr("The region you picked.")
	if String(there["id"]) != region_id:
		act = tr("Click to move it here.") if _types_here(there["id"]).has(type_id) else tr("This region has none of these to build on or close.")
	lines.append(act)
	layer.show_tag(at, lines)


## A click moves the programme. A refused one leaves the order as it was.
func _on_clicked(at: Vector2) -> void:
	_on_hovered(at)
	var there := place(_main._map_view._screen_to_lonlat(at))
	if there.is_empty() or not _types_here(there["id"]).has(type_id):
		return
	region_id = String(there["id"])
	_refresh()
