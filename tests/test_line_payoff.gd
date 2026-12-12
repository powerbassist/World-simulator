extends SceneTree

## V5.4e S3b-1: what an open line pays its nation (src/sim/line_payoff.gd) and the Spine's
## rule (Projects.refresh), docs/design/v5.4e-line-payoff.md sections 2 and 3. Pins the
## spec's properties one by one: nothing without a line, nothing for a line that saves no
## time, more for more hours saved, a change only when a section opens, every nation paid
## by its own gain, the gain placed in the regions it came from, the clamp; then the three
## Spine cases, the economy's read, the flag as content and the save. N2's value is not
## pinned: it is the author's to move.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const SaveManager = preload("res://src/core/save_manager.gd")
const Clock = preload("res://src/core/clock.gd")
const ProjectAction = preload("res://src/core/project_action.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitBuild = preload("res://src/sim/unit_build.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")
const LineLinks = preload("res://src/sim/line_links.gd")
const LinePayoff = preload("res://src/sim/line_payoff.gd")
const Projects = preload("res://src/sim/projects.gd")
const Economy = preload("res://src/sim/economy.gd")
const Regions = preload("res://src/sim/regions.gd")
const Net = preload("res://src/sim/network.gd")
const C = preload("res://src/sim/economy_constants.gd")
const LK = preload("res://src/sim/lines_constants.gd")
const UK = preload("res://src/sim/units_constants.gd")

const SLOT := "zz_test_line_payoff"
const SPINE := "high_speed_rail"

var _loader
var _failures: Array[String] = []


func _init() -> void:
	_loader = DataLoader.new()
	_loader.load_all()
	if not _loader.errors.is_empty():
		_failures.append("data did not load cleanly: %s" % [_loader.errors])
		_finish()
		return
	_test_no_open_line_pays_nothing()
	_test_a_line_that_saves_no_time_pays_nothing()
	_test_an_open_line_pays_where_it_saved()
	_test_more_hours_saved_pay_more()
	_test_only_an_opening_changes_it()
	_test_only_the_payer_is_paid()
	_test_a_holder_of_an_old_line_is_not_paid_again()
	_test_the_accumulator_is_clamped()
	_test_the_clamp_cuts_the_credits_alike()
	_test_a_fall_withdraws_nothing()
	_test_raw_potential_is_the_index_unnormalised()
	_test_the_month_pays_it()
	_test_the_spine_is_never_paid_twice()
	_test_a_completing_spine_offsets_in_its_month()
	_test_the_economy_reads_it()
	_test_the_flag_is_content()
	_test_the_save_keeps_it()
	_finish()


func _section(from: String, to: String, km: float) -> Dictionary:
	return {"from": from, "to": to, "km": {"plain": km, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0},
		"items": [], "km_region": {}, "km_nation": {"FRA": km}}


## A voted line on `stops` with `km` per section; `open` = the sections to mark done.
func _line(state, mode: String, stops: Array, km: Array, open: Array) -> Dictionary:
	var sections: Array = []
	for i in km.size():
		sections.append(_section(stops[i], stops[i + 1], float(km[i])))
	var row := {"kind": LK.KIND_LINE, "type": mode, "op": UK.OP_BUILD, "path": [1, 2], "sections": sections}
	row["quote"] = UnitPrice.quote(state, state.player(), _loader, row)
	var p := UnitBuild.open(state, state.player(), _loader, row)
	for i in open:
		p["sections"][i]["state"] = LK.SECTION_DONE
	return p


## Bordeaux-Toulouse at high speed, open, relinked and refreshed (WorldMonth's Units step).
func _short(state) -> void:
	_line(state, "high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0], [0])
	LineLinks.relink(state, _loader)
	Projects.refresh(state, _loader)


func _paid_nowhere(state, why: String) -> void:
	for id in state.nations:
		var ns = state.nations[id]
		if ns.line_worth_pct != 0.0 or not ns.line_gain_by_region.is_empty() or ns.line_potential_target_pct != 0.0:
			_fail("%s, and %s was paid %s (%s)" % [why, id, ns.line_worth_pct, ns.line_gain_by_region])
			return


## Property 1: a line still building links nothing, so no relink and nothing written.
func _test_no_open_line_pays_nothing() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_line(state, "high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0], [])
	LineLinks.relink(state, _loader)
	_paid_nowhere(state, "a line still building")
	if state.project_sited_pct.has("FRA"):
		_fail("a line still building placed %s in France's regions" % [state.project_sited_pct["FRA"]])


## Property 2: Paris-Lyon by slow rail over 3 000 km is a link no trip takes: the graph
## changes, no row of the table does, every rise is exactly zero.
func _test_a_line_that_saves_no_time_pays_nothing() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_line(state, "rail", ["FR1_paris", "FRK_lyon"], [3000.0], [0])
	LineLinks.relink(state, _loader)
	if state.region_graph.get("lines", []).is_empty():
		_fail("the slow line linked nothing: the test no longer reads a link that saves no time")
	_paid_nowhere(state, "a line slower than every trip")


## Properties 3 and 6: the nation is paid, Toulouse's region most, and the credits'
## output-weighted mean (opening shares: nothing has ticked) is the nation's payoff.
func _test_an_open_line_pays_where_it_saved() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_short(state)
	var ns = state.player()
	if ns.line_worth_pct <= 0.0:
		_fail("Bordeaux-Toulouse open paid France %s" % ns.line_worth_pct)
		return
	if ns.line_potential_target_pct != ns.line_worth_pct:
		_fail("with no Spine France's lines pay %s of their worth %s" % [ns.line_potential_target_pct, ns.line_worth_pct])
	var best := ""
	for region_id in ns.line_gain_by_region:
		if best == "" or float(ns.line_gain_by_region[region_id]) > float(ns.line_gain_by_region[best]):
			best = String(region_id)
	if best != "FRJ":
		_fail("the region credited most is %s, not Toulouse's FRJ: %s" % [best, ns.line_gain_by_region])
	var shares: Dictionary = Regions.shares_of(ns, state.regions["FRA"])
	var weighted := 0.0
	var total := 0.0
	for region_id in shares:
		total += float(shares[region_id])
		weighted += float(shares[region_id]) * float(ns.line_gain_by_region.get(region_id, 0.0))
	if absf(weighted / total - ns.line_worth_pct) > 1e-12:
		_fail("the regions' credits average %.15f, not the nation's %.15f" % [weighted / total, ns.line_worth_pct])
	var sited: Dictionary = state.project_sited_pct.get("FRA", {})
	if float(sited.get("FRJ", 0.0)) != float(ns.line_gain_by_region["FRJ"]):
		_fail("the sited map holds %s for FRJ, not its credit %s" % [sited.get("FRJ"), ns.line_gain_by_region["FRJ"]])


## Property 3: Paris-Toulouse direct saves more hours between larger markets than
## Bordeaux-Toulouse, and pays more. (Paris-Bordeaux at 560 km would save nothing: the
## content already runs it at high speed.)
func _test_more_hours_saved_pay_more() -> void:
	var short = GameState.new_game(_loader, "FRA")
	_short(short)
	var long = GameState.new_game(_loader, "FRA")
	_line(long, "high_speed", ["FR1_paris", "FRJ_toulouse"], [680.0], [0])
	LineLinks.relink(long, _loader)
	if not long.player().line_worth_pct > short.player().line_worth_pct:
		_fail("Paris-Toulouse pays %s, not more than Bordeaux-Toulouse's %s" % [
			long.player().line_worth_pct, short.player().line_worth_pct])


## Property 4: the first section pays when it opens, a month with nothing new changes
## nothing, the second pays its own rise on top.
func _test_only_an_opening_changes_it() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var p := _line(state, "high_speed", ["FRI_bordeaux", "FRJ_toulouse", "FRL_marseille"], [245.0, 320.0], [1])
	LineLinks.relink(state, _loader)
	var ns = state.player()
	var first: float = ns.line_worth_pct
	if first <= 0.0:
		_fail("the first section open paid %s" % first)
	LineLinks.relink(state, _loader)
	if ns.line_worth_pct != first:
		_fail("a relink with nothing new moved France's payoff %s -> %s" % [first, ns.line_worth_pct])
	p["sections"][0]["state"] = LK.SECTION_DONE
	LineLinks.relink(state, _loader)
	if not ns.line_worth_pct > first:
		_fail("the second section opening paid nothing more: %s -> %s" % [first, ns.line_worth_pct])


## Property 5 as amended (Design's ruling on #578): France's line raises Spain's reach,
## read the way the relink reads a payer's, and pays Spain nothing: Spain pays no bill.
func _test_only_the_payer_is_paid() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var spain := LinePayoff.shares(state, ["ESP"])
	var was := LinePayoff.read(state.region_graph, spain)
	_short(state)
	var now := LinePayoff.read(state.region_graph, spain)
	var risen := false
	for region_id in now["ESP"]:
		risen = risen or float(now["ESP"][region_id]) > float(was["ESP"].get(region_id, INF))
	if not risen:
		_fail("Bordeaux-Toulouse raised no Spanish region's reach: the test no longer reads an unpaid gain")
	var esp = state.nations["ESP"]
	if esp.line_worth_pct != 0.0 or not esp.line_gain_by_region.is_empty() or esp.line_potential_target_pct != 0.0:
		_fail("a French line paid Spain %s (%s)" % [esp.line_worth_pct, esp.line_gain_by_region])
	if state.player().line_worth_pct <= 0.0:
		_fail("the builder was not paid")


## Property 7.
func _test_the_accumulator_is_clamped() -> void:
	var state = GameState.new_game(_loader, "FRA")
	state.player().line_worth_pct = LK.LINE_POTENTIAL_MAX_PCT - 1e-9
	_short(state)
	if state.player().line_worth_pct != LK.LINE_POTENTIAL_MAX_PCT:
		_fail("the accumulator went to %.12f past its bound %s" % [state.player().line_worth_pct, LK.LINE_POTENTIAL_MAX_PCT])


## In the game's own month: a line opened before the Units step is paid by that step and
## the refresh it queues, so the economy's addend is set when the month closes.
func _test_the_month_pays_it() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var hook := func(step: String, after: bool, _report: Dictionary) -> void:
		if step == "Units" and not after:
			_line(state, "high_speed", ["FRI_bordeaux", "FRJ_toulouse"], [245.0], [0])
	WorldMonth.tick_month(state, _loader, hook)
	var ns = state.player()
	if ns.line_worth_pct <= 0.0 or ns.line_potential_target_pct != ns.line_worth_pct:
		_fail("a month with a section opening left worth %s, addend %s" % [ns.line_worth_pct, ns.line_potential_target_pct])
	if float(state.project_sited_pct.get("FRA", {}).get("FRJ", 0.0)) <= 0.0:
		_fail("the month placed nothing in FRJ: %s" % [state.project_sited_pct.get("FRA", {})])


## QA on #578: France holds an open line already linked; Germany opens one. France's old
## links are in the new graph too, but none is NEW, so France is not a payer: its rise from
## the German line is not paid. The German line is moved into Germany's register by hand.
func _test_a_holder_of_an_old_line_is_not_paid_again() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_short(state)
	var fra = state.player()
	var worth: float = fra.line_worth_pct
	var credits: Dictionary = fra.line_gain_by_region.duplicate()
	var p := _line(state, "high_speed", ["DE6_hamburg", "DE9_hannover"], [150.0], [0])
	fra.unit_programmes.erase(p)
	state.nations["DEU"].unit_programmes.append(p)
	var fra_w := LinePayoff.shares(state, ["FRA"])
	var was := LinePayoff.read(state.region_graph, fra_w)
	LineLinks.relink(state, _loader)
	Projects.refresh(state, _loader)
	var now := LinePayoff.read(state.region_graph, fra_w)
	var risen := false
	for region_id in now["FRA"]:
		risen = risen or float(now["FRA"][region_id]) > float(was["FRA"].get(region_id, INF))
	if not risen:
		_fail("Hamburg-Hannover raised no French region's reach: the test no longer reads an unpaid holder")
	if state.nations["DEU"].line_worth_pct <= 0.0:
		_fail("Germany's own line did not pay Germany")
	if fra.line_worth_pct != worth or fra.line_gain_by_region != credits:
		_fail("France, holding only an old line, was paid again: %s -> %s" % [worth, fra.line_worth_pct])


## Take 2 (#578 pass 2): an opening the clamp cuts credits the regions by the same fraction,
## so the credits' mean at the opening shares rises by what the nation is paid, no more.
func _test_the_clamp_cuts_the_credits_alike() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	ns.line_worth_pct = LK.LINE_POTENTIAL_MAX_PCT - 0.01
	_short(state)
	var shares: Dictionary = Regions.shares_of(ns, state.regions["FRA"])
	var weighted := 0.0
	var total := 0.0
	for region_id in shares:
		total += float(shares[region_id])
		weighted += float(shares[region_id]) * float(ns.line_gain_by_region.get(region_id, 0.0))
	if absf(weighted / total - 0.01) > 1e-12:
		_fail("the clamp let 0.01 through and the credits rose by %.15f" % (weighted / total))


## Take 1: a fall in reach (a slowed or dropped link) withdraws nothing from either
## accumulator: accrue() read backwards, after an opening.
func _test_a_fall_withdraws_nothing() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var fra := LinePayoff.shares(state, ["FRA"])
	var was := LinePayoff.read(state.region_graph, fra)
	_short(state)
	var now := LinePayoff.read(state.region_graph, fra)
	var ns = state.player()
	var worth: float = ns.line_worth_pct
	var credits: Dictionary = ns.line_gain_by_region.duplicate()
	LinePayoff.accrue(state, fra, now, was)
	if ns.line_worth_pct != worth or ns.line_gain_by_region != credits:
		_fail("a fall moved the payoff %s -> %s or the credits" % [worth, ns.line_worth_pct])
	# Mixed: Toulouse's reach rises, Paris's falls; only the rise is paid.
	var after: Dictionary = (now as Dictionary).duplicate(true)
	after["FRA"]["FRJ"] = float(now["FRA"]["FRJ"]) + 0.01
	after["FRA"]["FR1"] = float(now["FRA"]["FR1"]) - 0.005
	LinePayoff.accrue(state, fra, now, after)
	if float(ns.line_gain_by_region.get("FR1", 0.0)) < float(credits.get("FR1", 0.0)):
		_fail("a region whose reach fell lost credit: %s -> %s" % [credits.get("FR1", 0.0), ns.line_gain_by_region.get("FR1")])
	var shares: Dictionary = fra["FRA"]
	var total := 0.0
	for region_id in shares:
		total += float(shares[region_id])
	if absf(ns.line_worth_pct - worth - LK.LINE_GROWTH_PER_LN * 0.01 * float(shares["FRJ"]) / total) > 1e-12:
		_fail("a mixed change paid %s, not Toulouse's rise alone" % (ns.line_worth_pct - worth))


## Take 6: raw_potential() is accessibility() before its normalisation, to 1e-9, for every
## French region on a graph with a line.
func _test_raw_potential_is_the_index_unnormalised() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_short(state)
	var shares: Dictionary = Regions.shares_of(state.player(), state.regions["FRA"])
	var raw := Net.raw_potential(state.region_graph, shares)
	var index := Net.accessibility(state.region_graph, shares)
	var weighted := 0.0
	var total := 0.0
	for region_id in shares:
		weighted += float(shares[region_id]) * float(raw.get(region_id, 0.0))
		total += float(shares[region_id])
	for region_id in index:
		var want: float = float(raw.get(region_id, 0.0)) / (weighted / total)
		if absf(want - float(index[region_id])) > 1e-9:
			_fail("region %s: raw over its mean %.12f, the index %.12f" % [region_id, want, index[region_id]])


## Section 3's three cases on Projects.refresh(), worth 0.5 against the Spine's 0.30: the
## sited part shrinks by the same ratio, and a work the network did not replace offsets
## nothing.
func _test_the_spine_is_never_paid_twice() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	var spine := float(Projects.terms_of(_loader, SPINE)["potential_growth_pct"])
	ns.line_worth_pct = 0.5
	ns.line_gain_by_region = {"FRJ": 1.0}
	var cases := [
		["running", {SPINE: {"months_left": 10, "done": false}}, 0.5],
		["finished", {SPINE: {"months_left": 0, "done": true}}, 0.5 - spine],
		["cancelled", {}, 0.5],
		["the grid finished", {"national_grid": {"months_left": 0, "done": true}}, 0.5],
	]
	for c in cases:
		ns.projects = c[1]
		Projects.refresh(state, _loader)
		if absf(ns.line_potential_target_pct - float(c[2])) > 1e-12:
			_fail("%s: the lines pay %s, not %s" % [c[0], ns.line_potential_target_pct, c[2]])
		var sited := float(state.project_sited_pct.get("FRA", {}).get("FRJ", 0.0))
		var want: float = float(c[2]) / 0.5
		for pid in Projects.completed(ns):  # a finished work sited in FRJ adds its own payoff
			if Projects.site_region(_loader, "FRA", pid) == "FRJ":
				want += float(Projects.terms_of(_loader, pid)["potential_growth_pct"])
		if absf(sited - want) > 1e-12:
			_fail("%s: FRJ's sited credit is %s, not %s" % [c[0], sited, want])
	ns.line_worth_pct = spine * 0.5
	ns.projects = {SPINE: {"months_left": 0, "done": true}}
	Projects.refresh(state, _loader)
	if ns.line_potential_target_pct != 0.0:
		_fail("lines worth less than the finished Spine still pay %s" % ns.line_potential_target_pct)


## The month the Spine completes, inside Projects.tick_month(): its 0.30 lands and the lines
## fall to the part above it in the same tick, so the total is the larger, never the sum.
func _test_a_completing_spine_offsets_in_its_month() -> void:
	var state = GameState.new_game(_loader, "FRA")
	var ns = state.player()
	ns.line_worth_pct = 0.5
	ns.projects = {SPINE: {"months_left": 1, "done": false}}
	Projects.tick_month(state, _loader)
	var total: float = ns.project_potential_target_pct + ns.line_potential_target_pct
	if not Projects.is_done(ns, SPINE) or absf(total - 0.5) > 1e-12:
		_fail("the Spine completing left the rail at %s, not max(0.30, 0.5)" % total)


## The economy's target carries the lines' part: the shift moves by its lag share.
func _test_the_economy_reads_it() -> void:
	var a = GameState.new_game(_loader, "FRA")
	var b = GameState.new_game(_loader, "FRA")
	b.player().line_potential_target_pct = 0.4
	Economy._update_potential_shift(a, a.player())
	Economy._update_potential_shift(b, b.player())
	var moved: float = b.player().potential_shift_pct - a.player().potential_shift_pct
	if absf(moved - 0.4 * C.SHIFT_ADJUST / 12.0) > 1e-12:
		_fail("a 0.4 line payoff moved the shift by %s, not %s" % [moved, 0.4 * C.SHIFT_ADJUST / 12.0])


## The Spine carries the flag in data; a value the rule does not know, or the flag on an
## abandon, is refused at load.
func _test_the_flag_is_content() -> void:
	if String(Projects.terms_of(_loader, SPINE).get("replaced_by", "")) != "network":
		_fail("the Spine's start no longer says the network replaced it")
	var flagged := 0
	for action in _loader.project_actions:
		if (action.effects.get("project", {}) as Dictionary).has("replaced_by"):
			flagged += 1
	if flagged != 1:
		_fail("%d actions carry replaced_by, not the Spine's one" % flagged)
	for bad in [{"op": "start", "replaced_by": "roads"}, {"op": "abandon", "replaced_by": "network"}]:
		var raw := {"id": "x", "name": "X", "summary": "X.", "preconditions": [], "effects": {"project": {
			"project_id": "x", "project_name": "X", "build_months": 48, "cost_pct_gdp": 0.1, "potential_growth_pct": 0.1}}}
		if bad["op"] == "abandon":
			raw["effects"]["project"] = {"project_id": "x"}
		raw["effects"]["project"].merge(bad, true)
		var errors: Array[String] = []
		ProjectAction.from_dict(raw, "test.json", errors, [])
		if not errors.any(func(e): return e.contains("replaced_by")):
			_fail("replaced_by %s on a %s loaded without an error: %s" % [bad["replaced_by"], bad["op"], errors])


## The three fields travel in the save (the opening month's weights cannot be re-read).
func _test_the_save_keeps_it() -> void:
	var state = GameState.new_game(_loader, "FRA")
	_short(state)
	# Each field set apart from the others (QA on #578), so a reader that drops one, or
	# re-derives one from another, cannot pass on the rest.
	var fra = state.player()
	fra.line_potential_target_pct = 0.0123
	fra.line_gain_by_region["FRB"] = 0.777
	state.project_sited_pct = Projects.sited_map(state, _loader)
	var clock := Clock.new()
	clock.year = state.year
	clock.month = state.month
	var err := SaveManager.save_game(state, clock, SLOT)
	if err != "":
		_fail("the save failed: %s" % err)
		return
	var back := SaveManager.load_game(SLOT, _loader)
	SaveManager.delete_slot(SLOT)
	if not bool(back.get("ok", false)):
		_fail("the load failed: %s" % back)
		return
	var a = state.player()
	var b = back["state"].player()
	# The writer is full precision but the parser is not correctly rounded: about one float
	# in eight comes back a bit off (test_save_continuity's EXACT_SHARE_FLOOR), so its bound.
	if not _near(b.line_worth_pct, a.line_worth_pct) or b.line_gain_by_region.keys() != a.line_gain_by_region.keys() \
			or not _near(b.line_potential_target_pct, a.line_potential_target_pct) or a.line_worth_pct <= 0.0:
		_fail("the load read %s / %s / %s, not %s / %s / %s" % [b.line_worth_pct, b.line_gain_by_region,
			b.line_potential_target_pct, a.line_worth_pct, a.line_gain_by_region, a.line_potential_target_pct])
	for region_id in a.line_gain_by_region:
		if not _near(float(b.line_gain_by_region[region_id]), float(a.line_gain_by_region[region_id])) \
				or not _near(float(back["state"].project_sited_pct["FRA"][region_id]), float(state.project_sited_pct["FRA"][region_id])):
			_fail("the load's credit or sited part for %s differs from the saved game's" % region_id)
	# A month on from the save, both games: the loaded one pays as the unbroken one does.
	WorldMonth.tick_month(state, _loader)
	WorldMonth.tick_month(back["state"], _loader)
	for field in ["line_worth_pct", "line_potential_target_pct", "potential_shift_pct", "gdp_eur_bn"]:
		if not _near(float(b.get(field)), float(a.get(field))):
			_fail("a month after the load %s reads %s, the unbroken game %s" % [field, b.get(field), a.get(field)])


## test_save_continuity's bound: 1e-12 relative, 1e-12 absolute near zero.
func _near(x: float, y: float) -> bool:
	return absf(x - y) <= 1e-12 * maxf(1.0, maxf(absf(x), absf(y)))


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_line_payoff: all checks passed")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: %s" % failure)
		quit(1)
