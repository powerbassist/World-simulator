extends SceneTree

## V5.3 c' slice C (docs/design/v5.3-c-register.md section 9, "The regional warning"): a
## region whose shown figure stands far enough behind the nation's arrives as a warning.
## At most one a month, the worst region not warned in the last twelve months; the
## month's stamp ends the quiet month; a region ahead of the nation never warns; a build
## that closes the gap takes the region out of the band; the stamps survive a save.
## Reads tests/fixtures/units/ (round numbers, never a source): half the regions sit at
## the bad level of each type, so the band always has candidates.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const UnitsLoader = preload("res://src/core/loaders/units_loader.gd")
const Units = preload("res://src/sim/units.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const UnitWarnings = preload("res://src/sim/unit_warnings.gd")
const UK = preload("res://src/sim/units_constants.gd")
const QuietMonth = preload("res://src/sim/quiet_month.gd")
const EventDraw = preload("res://src/sim/event_draw.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")

const FIXTURE := "res://tests/fixtures/units"
const KIND := "region_warning"

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	UnitsLoader.load_units(_loader, FIXTURE)
	if not _loader.errors.is_empty():
		_failures.append("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_test_the_worst_region_arrives_first()
	_test_one_a_month_and_none_again_within_a_year()
	_test_a_region_ahead_never_warns()
	_test_nothing_in_band_nothing_arrives()
	_test_the_band_is_the_worst_few()
	_test_the_fourth_worst_waits()
	_test_the_band_needs_the_gap()
	_test_the_answers_are_the_registers_numbers()
	_test_a_dull_warning_is_stamped_dull()
	_test_a_build_under_way_is_not_warned_again()
	_test_a_closure_under_way_is_not_warned_either()
	_test_warned_again_after_exactly_a_year()
	_test_the_warning_ends_the_quiet_month()
	_test_a_build_that_closes_the_gap_leaves_the_band()
	_test_the_stamps_survive_a_save()
	_test_a_nation_with_no_stock_gets_none()
	_test_the_band_reads_the_gaps()
	_finish()


func _state(nation := "FRA"):
	var state = GameState.new_game(_loader, nation)
	state.year = 2026
	state.month = 1
	return state


## How far the region's shown figure stands behind the nation's, as a share of it,
## + when worse, computed here from the figures the screen shows (not through UnitWarnings).
func _behind(ns, type_id: String, region: String) -> float:
	var sign := 1.0 if String(_loader.unit_types[type_id]["figure"]["better"]) == "lower" else -1.0
	return sign * (Units.shown_figure(ns, _loader, type_id, region) / Units.national_figure(ns, _loader, type_id) - 1.0)


func _warnings(notes: Array) -> Array:
	var out: Array = []
	for n in notes:
		if String(n.get("kind", "")) == KIND:
			out.append(n)
	return out


func _tick(state) -> Array:
	state.month += 1
	if state.month > 12:
		state.month = 1
		state.year += 1
	return _warnings(UnitBuild.tick_month(state, _loader))


func _now(state) -> int:
	return int(state.year) * 12 + int(state.month)


func _test_the_worst_region_arrives_first() -> void:
	var state = _state()
	var ns = state.player()
	var worst := -INF
	var expected := ""
	var types: Array = _loader.unit_types.keys()
	types.sort()
	for type_id in types:
		for r in _loader.regions[ns.id]:
			if Units.start_capacity(_loader, ns.id, type_id, r.id) <= 0.0:
				continue
			var b := _behind(ns, type_id, r.id)
			if b > worst:
				worst = b
				expected = "%s|%s" % [type_id, r.id]
	var got := _tick(state)
	if got.size() != 1:
		_fail("the first month brings %d warnings, not one: %s" % [got.size(), got])
		return
	var w: Dictionary = got[0]
	if "%s|%s" % [w["type"], w["region"]] != expected:
		_fail("the first warning is %s|%s, not the worst region %s (%.4f behind)" % [w["type"], w["region"], expected, worst])
	var type_id := String(w["type"])
	if absf(float(w["figure"]) - Units.shown_figure(ns, _loader, type_id, String(w["region"]))) > 1e-9 \
			or absf(float(w["national"]) - Units.national_figure(ns, _loader, type_id)) > 1e-9:
		_fail("the warning's figures are not the screen's: %s" % [w])
	if not Units.in_band(ns, _loader, type_id, String(w["region"])):
		_fail("the warned region is not in the band")


func _test_one_a_month_and_none_again_within_a_year() -> void:
	var state = _state()
	var last := {}
	var count := 0
	for i in 36:
		var got := _tick(state)
		if got.size() > 1:
			_fail("month %d brings %d warnings" % [i, got.size()])
		for w in got:
			count += 1
			var key := "%s|%s" % [w["type"], w["region"]]
			if last.has(key) and _now(state) - int(last[key]) < UK.UNIT_WARN_REARM_MONTHS:
				_fail("%s warned again after %d months" % [key, _now(state) - int(last[key])])
			last[key] = _now(state)
	if count < 2:
		_fail("three years bring %d warnings: the band never re-arms" % count)


func _test_a_region_ahead_never_warns() -> void:
	var state = _state()
	var ns = state.player()
	for i in 36:
		for w in _tick(state):
			if _behind(ns, String(w["type"]), String(w["region"])) <= 0.0:
				_fail("%s warned while ahead of the nation" % [w])


## Every region behind the nation was warned this year: the regions left are ahead or
## level, out of the band, and the month brings nothing rather than the least bad of them.
func _test_nothing_in_band_nothing_arrives() -> void:
	var state = _state()
	var ns = state.player()
	var stamped := 0
	for type_id in _loader.unit_types:
		for r in _loader.regions[ns.id]:
			if _behind(ns, type_id, r.id) > 0.0:
				ns.unit_warned["%s|%s" % [type_id, r.id]] = {"month": _now(state), "differs": true}
				stamped += 1
	if stamped == 0:
		_fail("the fixture has no region behind the nation")
	var got := _tick(state)
	if not got.is_empty():
		_fail("a month with no region in band brings %s" % [got])


## The rank rule (the parent's ruling, call 1): a region is in band when it is among the
## nation's UNIT_REGION_WORST worst for the type AND at least UNIT_REGION_BAND behind. The
## fixture holds six or seven tied bad regions a type: ties go to the regions' file order.
func _test_the_band_is_the_worst_few() -> void:
	var state = _state()
	var ns = state.player()
	for type_id in _loader.unit_types:
		var bad: Array = []
		var inside: Array = []
		for r in _loader.regions[ns.id]:
			if _behind(ns, type_id, r.id) >= UK.UNIT_REGION_BAND:
				bad.append(r.id)
			if Units.in_band(ns, _loader, type_id, r.id):
				inside.append(r.id)
		if bad.size() <= UK.UNIT_REGION_WORST:
			_fail("the fixture has %d regions behind for %s: the rank is not tested" % [bad.size(), type_id])
		if inside != bad.slice(0, UK.UNIT_REGION_WORST):
			_fail("%s in band: %s, not the first %d of %s" % [type_id, inside, UK.UNIT_REGION_WORST, bad])
	if Units.in_band(ns, _loader, "no_such_type", "FR1"):
		_fail("an unknown type is in band")


## Built past the nation everywhere but one bad region: the band holds that one alone, not
## the next-worst regions that stand ahead of the nation (the UNIT_REGION_BAND floor).
func _test_the_band_needs_the_gap() -> void:
	var state = _state()
	var ns = state.player()
	var type_id := "fixture_school"
	var bad: Array = []
	for r in _loader.regions[ns.id]:
		if _behind(ns, type_id, r.id) >= UK.UNIT_REGION_BAND:
			bad.append(r.id)
	var rows: Array = []
	for id in bad.slice(1):
		rows.append({"region": id, "units": 3})
	ns.unit_programmes.append({"id": "%s:1" % type_id, "type": type_id, "op": UK.OP_BUILD,
		"state": UK.STATE_DONE, "rows": rows})
	var band := Units.band(ns, _loader, type_id)
	if band.keys() != [bad[0]]:
		_fail("with one region left behind the band is %s, not [%s]" % [band, bad[0]])


## The few in band warned this year, the month brings nothing, though a fourth region
## stands as far behind: it is not among the worst few.
func _test_the_fourth_worst_waits() -> void:
	var state = _state()
	var ns = state.player()
	for type_id in _loader.unit_types:
		for r in _loader.regions[ns.id]:
			if Units.in_band(ns, _loader, type_id, r.id):
				ns.unit_warned["%s|%s" % [type_id, r.id]] = {"month": _now(state), "differs": true}
	var got := _tick(state)
	if not got.is_empty():
		_fail("a region outside the worst few is warned: %s" % [got])


## Re-armed at exactly UNIT_WARN_REARM_MONTHS, not a month before.
func _test_warned_again_after_exactly_a_year() -> void:
	var state = _state()
	var ns = state.player()
	var first := _tick(state)
	if first.is_empty():
		_fail("no first warning")
		return
	var key := "%s|%s" % [first[0]["type"], first[0]["region"]]
	var at := _now(state)
	# Every other region in band was warned just now: only the first can come back.
	for type_id in _loader.unit_types:
		for r in _loader.regions[ns.id]:
			var other := "%s|%s" % [type_id, r.id]
			if other != key:
				ns.unit_warned[other] = {"month": at + UK.UNIT_WARN_REARM_MONTHS, "differs": true}
	while _now(state) < at + UK.UNIT_WARN_REARM_MONTHS - 2:
		_tick(state)
	if not _tick(state).is_empty():
		_fail("warned again %d months after" % (_now(state) - at))
	var again := _tick(state)
	if again.size() != 1 or "%s|%s" % [again[0]["type"], again[0]["region"]] != key:
		_fail("not warned again at exactly %d months: %s" % [UK.UNIT_WARN_REARM_MONTHS, again])


func _test_the_warning_ends_the_quiet_month() -> void:
	var state = _state()
	var ns = state.player()
	ns.in_government = true
	if _tick(state).is_empty():
		_fail("no warning to test the quiet month with")
		return
	var key: String = ns.unit_warned.keys()[0]
	var parts := key.split("|")
	# The stamp is QuietMonth's filter over the warning's own answers, as for any arrival.
	var decides := EventDraw.answers_differ(ns, UnitWarnings.answers(state, ns, _loader, parts[0], parts[1]))
	if bool(ns.unit_warned[key]["differs"]) != decides:
		_fail("the stamp says differs %s, its answers say %s" % [ns.unit_warned[key]["differs"], decides])
	ns.unit_warned[key]["differs"] = true
	if QuietMonth.quiet(state, ns, _loader, _now(state)):
		_fail("a regional warning that is a decision leaves the month quiet")
	ns.unit_warned[key]["differs"] = false
	if not QuietMonth.quiet(state, ns, _loader, _now(state)):
		_fail("a regional warning that is no decision ends the quiet month")
	ns.unit_warned = {}
	if not QuietMonth.quiet(state, ns, _loader, _now(state)):
		_fail("the fixture month is not quiet without the warning: the test reads nothing")


## Pass 1 on #425: a region where a build of the type is already under way has had its
## answer; it is not told to build there again until the build opens.
func _test_a_build_under_way_is_not_warned_again() -> void:
	var state = _state()
	var ns = state.player()
	var first := _tick(state)
	if first.is_empty():
		_fail("no warning to build against")
		return
	var type_id := String(first[0]["type"])
	var region := String(first[0]["region"])
	# A real programme, opened as the vote opens it (36 to 60 months: building all the while).
	var p := UnitBuild.open(state, ns, _loader, {"type": type_id, "op": UK.OP_BUILD, "rows": [{"region": region, "units": 1}]})
	# Every other pair warned just now: only the region being built could come back.
	for t in _loader.unit_types:
		for r in _loader.regions[ns.id]:
			var key := "%s|%s" % [t, r.id]
			if key != "%s|%s" % [type_id, region]:
				ns.unit_warned[key] = {"month": _now(state) + UK.UNIT_WARN_REARM_MONTHS, "differs": true}
	for i in UK.UNIT_WARN_REARM_MONTHS + 2:
		for w in _tick(state):
			if String(w["type"]) == type_id and String(w["region"]) == region:
				_fail("%s warned again while a build is under way there" % region)
	if String(p["state"]) != UK.STATE_BUILDING:
		_fail("the programme opened inside the test's window: it reads nothing")
	# Control: with the programme gone, the region comes back at once (it is still in band).
	ns.unit_programmes.clear()
	var back := _tick(state)
	if back.size() != 1 or String(back[0]["region"]) != region:
		_fail("without the build the region does not come back: %s" % [back])


## A type so cheap that building its band moves no money past the bar and no bloc past an
## arrow: its warning still arrives, stamped as no decision, and the month stays quiet.
## The fixture's own costs are lowered for this test and put back.
func _test_a_dull_warning_is_stamped_dull() -> void:
	var saved: Dictionary = _loader.unit_types.duplicate(true)
	for type_id in _loader.unit_types:
		var t: Dictionary = _loader.unit_types[type_id]
		t["cost_eur_m"]["FRA"] = 0.001
		t["running_eur_m"]["FRA"] = 0.0
		for bloc in t["bloc_offset_per_pop_share"]:
			t["bloc_offset_per_pop_share"][bloc] = 0.0
	var state = _state()
	var ns = state.player()
	ns.in_government = true
	if _tick(state).is_empty():
		_fail("no warning from the cheap types")
	else:
		var key: String = ns.unit_warned.keys()[0]
		if bool(ns.unit_warned[key]["differs"]):
			_fail("a warning whose build moves nothing is stamped as a decision")
		if not QuietMonth.quiet(state, ns, _loader, _now(state)):
			_fail("a warning that is no decision ends the quiet month")
	_loader.unit_types = saved


## The build answer: the band's units there, the estimate as debt, the running cost a year
## on the line, the vote's blocs; leaving it is nothing. A build big enough on money decides.
func _test_the_answers_are_the_registers_numbers() -> void:
	# Pass 2 on #425 (TAKEs 6 and 7): the build is what the player would pay -- the quote's
	# capital net of the Union's share a real vote would reserve, the quote's running cost
	# keyed to the type's SECTOR as a standing unit's is -- and its blocs are the vote's.
	# The school (36 months) opens inside the fixture's period, so the Union pays a share.
	for type_id in ["fixture_school", "fixture_hospital"]:
		var state = _state()
		var ns = state.player()
		var t: Dictionary = _loader.unit_types[type_id]
		var a := UnitWarnings.answers(state, ns, _loader, type_id, "FRB")
		var row := {"type": type_id, "op": UK.OP_BUILD, "rows": [{"region": "FRB", "units": int(t["band_units"])}]}
		if a.size() != 2 or not (a[0] as Dictionary).is_empty():
			_fail("the answers are not leave, build: %s" % [a])
			continue
		var q := UnitPrice.quote(state, ns, _loader, row)
		# The vote's own reservation, on a copy of the game that votes the row.
		var voted = _state()
		var p := UnitBuild.open(voted, voted.player(), _loader, row)
		var union := float(p.get("union", {}).get("reserved_eur_m", 0.0))
		if type_id == "fixture_school" and union <= 0.0:
			_fail("the fixture school gets no Union share: the test reads nothing")
		var want := (float(q["estimate_eur_m"]) - union) / 1000.0
		if absf(float(a[1]["debt_eur_bn"]) - want) > 1e-12:
			_fail("%s: the build's debt %.6f is not the estimate net of the Union's %.6f" % [type_id, float(a[1]["debt_eur_bn"]), want])
		var running := 100.0 * float(q["running_eur_m_year"]) / (float(ns.gdp_eur_bn) * 1000.0)
		var spent: Dictionary = a[1]["spending_pct_gdp"]
		if spent.keys() != [String(t["sector"])] or absf(float(spent[String(t["sector"])]) - running) > 1e-12:
			_fail("%s: the running cost is not the quote's on the type's sector: %s" % [type_id, a[1]["spending_pct_gdp"]])
		if a[1]["bloc_offset"] != UnitBuild.blocs(ns, _loader, row):
			_fail("%s: the build's blocs are not the vote's: %s" % [type_id, a[1]])
		if not ns.unit_programmes.is_empty():
			_fail("%s: reading the answers opened a programme" % type_id)


## Pass 2 on #425 (TAKE 9): a region where a CLOSURE of the type is under way is not told
## to build there either.
func _test_a_closure_under_way_is_not_warned_either() -> void:
	var state = _state()
	var ns = state.player()
	var first := _tick(state)
	if first.is_empty():
		_fail("no warning to close against")
		return
	var type_id := String(first[0]["type"])
	var region := String(first[0]["region"])
	var p := UnitBuild.open(state, ns, _loader, {"type": type_id, "op": UK.OP_DEMOLISH,
		"rows": [{"region": region, "capacity": Units.unit_capacity(_loader, "FRA", type_id)}]})
	# Eligible again at once (a stamp a year old), every other pair just warned.
	for t in _loader.unit_types:
		for r in _loader.regions[ns.id]:
			ns.unit_warned["%s|%s" % [t, r.id]] = {"month": _now(state), "differs": true}
	ns.unit_warned["%s|%s" % [type_id, region]] = {"month": _now(state) - UK.UNIT_WARN_REARM_MONTHS, "differs": true}
	for i in 3:
		for w in _tick(state):
			if String(w["type"]) == type_id and String(w["region"]) == region:
				_fail("%s told to build while a closure is under way there" % region)
	if String(p["state"]) != UK.STATE_BUILDING:
		_fail("the closure ended inside the test's window: it reads nothing")
	ns.unit_programmes.clear()
	var back := _tick(state)
	if back.size() != 1 or String(back[0]["region"]) != region:
		_fail("without the closure the region does not come back: %s" % [back])


func _test_a_build_that_closes_the_gap_leaves_the_band() -> void:
	var state = _state()
	var ns = state.player()
	var got := _tick(state)
	if got.is_empty():
		_fail("no warning to build against")
		return
	var type_id := String(got[0]["type"])
	var region := String(got[0]["region"])
	# A unit is one tenth of the region's stock in the fixture: three lift it past the nation.
	ns.unit_programmes.append({"id": "%s:1" % type_id, "type": type_id, "op": UK.OP_BUILD,
		"state": UK.STATE_DONE, "rows": [{"region": region, "units": 3}]})
	if _behind(ns, type_id, region) > 0.0:
		_fail("the fixture build does not close the gap (%.4f)" % _behind(ns, type_id, region))
	if Units.in_band(ns, _loader, type_id, region):
		_fail("a region built past the nation is still in the band")


func _test_the_stamps_survive_a_save() -> void:
	var state = _state()
	var ns = state.player()
	_tick(state)
	if ns.unit_warned.is_empty():
		_fail("no stamp to save")
		return
	var back = ns.from_dict(JSON.parse_string(JSON.stringify(ns.to_dict())))
	for key in ns.unit_warned:
		var was: Dictionary = ns.unit_warned[key]
		var now: Dictionary = back.unit_warned.get(key, {})
		# A JSON round trip reads numbers back as floats: compared as the readers read them.
		if int(now.get("month", -1)) != int(was["month"]) or bool(now.get("differs", not was["differs"])) != bool(was["differs"]):
			_fail("the stamp %s does not survive a save: %s vs %s" % [key, now, was])
	var d: Dictionary = ns.to_dict()
	d.erase("unit_warned")
	if not ns.from_dict(d).unit_warned.is_empty():
		_fail("an older save without stamps does not read as nothing warned")


func _test_a_nation_with_no_stock_gets_none() -> void:
	var state = _state("DEU")
	for i in 3:
		if not _tick(state).is_empty():
			_fail("a nation with no stock file is warned")


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_unit_warnings: all checks passed")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		quit(1)


## V5.4 (#571): Units.gaps is the number the band ranks. For both fixture types (one
## `better` lower, one higher), every French region that holds the type: its gap is the one computed here from
## the shown figures, and the band is exactly the UNIT_REGION_WORST largest gaps at or past
## UNIT_REGION_BAND, each at the gap's own value.
func _test_the_band_reads_the_gaps() -> void:
	var ns = _state().player()
	var directions := {}
	for type_id in ["fixture_hospital", "fixture_school"]:
		directions[String(_loader.unit_types[type_id]["figure"]["better"])] = true
		var gaps := Units.gaps(ns, _loader, type_id)
		var band := Units.band(ns, _loader, type_id)
		var behind: Array = []
		for r in _loader.regions[ns.id]:
			var id := String(r.id)
			if gaps.has(id) != (Units.start_capacity(_loader, ns.id, type_id, id) > 0.0):
				_fail("%s: region %s has a gap %s, a stock %f" % [type_id, id, gaps.has(id), Units.start_capacity(_loader, ns.id, type_id, id)])
			if not gaps.has(id):
				if band.has(id):
					_fail("%s: region %s is in band with no gap" % [type_id, id])
				continue
			if absf(float(gaps[id]) - _behind(ns, type_id, id)) > 1e-12:
				_fail("%s %s: gap %f, the shown figures say %f" % [type_id, id, gaps[id], _behind(ns, type_id, id)])
			if band.has(id) and band[id] != gaps[id]:
				_fail("%s %s: band reads %f, gaps %f" % [type_id, id, band[id], gaps[id]])
			if float(gaps[id]) >= UK.UNIT_REGION_BAND:
				behind.append(float(gaps[id]))
		behind.sort()
		behind.reverse()
		var want := mini(behind.size(), UK.UNIT_REGION_WORST)
		if band.size() != want or (want > 0 and band.values().min() < behind[want - 1]):
			_fail("%s: band %s is not the %d largest gaps of %s" % [type_id, band, want, behind])
		if band.is_empty():
			_fail("%s: an empty band proves nothing (the fixture keeps half the regions bad)" % type_id)
	if directions.keys().size() != 2:
		_fail("the fixture types cover %s, not both directions" % [directions.keys()])
