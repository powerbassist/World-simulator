extends SceneTree

## Headless test: godot --headless --script res://tests/test_event_points.gd
## Non-zero exit on any failure.
##
## What an event's answer books, by group (src/sim/event_points.gd, 2026-12-05: the author's
## event choices B, figures by group). What must hold:
##
##   - the card's figures are the opinion the answer actually moved: France, the queue at the
##     crossing, each choice answered for real on a copy of the world, and each group's
##     Events row (Opinion.bloc_causes' `direct:events`) moved by exactly the card's points,
##     the national row by its total, the history row keeps the same points, and the money
##     is the inbox card's own booked() figure;
##   - a group near its offset bound moves less, on the card as in the game (the authored
##     offset times 40 would be wrong there);
##   - the months to half and nine tenths are what Opinion's own ticks give;
##   - the read writes nothing, and costs milliseconds, not a world copy, a call;
##   - the card's sectors are the regulation burden answering really moves: every choice of
##     every event that names a company effect, answered on a world copy, and a sector at the
##     register's bound, where the authored burden would be wrong (#514, QA's m7/m8).

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Events = preload("res://src/sim/events.gd")
const EventPoints = preload("res://src/sim/event_points.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const OpinionK = preload("res://src/sim/opinion_constants.gd")
const LK = preload("res://src/sim/legislature_constants.gd")
const CK = preload("res://src/sim/companies_constants.gd")
const EffectTags = preload("res://src/ui/effect_tags.gd")

const EVENT := "for_neighbour_checks"
const NO_MONEY := "make_it_a_summit_item"
const MONEY := "staff_the_crossing"
const EPS := 1e-9
var _failures: Array[String] = []


func _init() -> void:
	var loader := DataLoader.new()
	loader.load_all()
	if not loader.errors.is_empty():
		_fail("data did not load cleanly: %s" % [loader.errors])
		_finish()
		return
	var state = GameState.new_game(loader, "FRA")
	_check_live_state(state, loader)
	_check_each_choice(state, loader)
	_check_near_the_bound(state, loader)
	_check_months(state, loader)
	_check_cost(state, loader)
	_check_money_everywhere(state, loader)
	_check_sectors_everywhere(state, loader)
	_check_sector_at_the_bound(state, loader)
	_check_no_ownership_bill(loader)
	_finish()


func _check_live_state(state, loader) -> void:
	var before := var_to_str(state.to_dict())
	var read := EventPoints.of(state, loader, EVENT)
	if (read.get("choices", {}) as Dictionary).size() != 3:
		_fail("the read did not give the event's three choices: %s" % [read])
	if var_to_str(state.to_dict()) != before:
		_fail("EventPoints.of wrote the live state")
	if not EventPoints.of(state, loader, "no_such_event").is_empty():
		_fail("an unknown event read as something")


## France, the queue at the crossing: every choice answered for real on its own world copy.
func _check_each_choice(state, loader) -> void:
	var read := EventPoints.of(state, loader, EVENT)
	var moved_any := false
	for choice_id in read["choices"]:
		var card: Dictionary = read["choices"][choice_id]
		var world = state.duplicate_state()
		var ns = world.player()
		_deliver(world, loader, ns)
		var was := Opinion.bloc_causes(ns)
		var was_national := Opinion.causes(ns)
		var record := Events.answer(world, loader, EVENT, choice_id)
		if record.is_empty():
			_fail("%s: the answer did not land" % choice_id)
			continue
		var now := Opinion.bloc_causes(ns)
		for bloc in OpinionK.BLOC_KEYS:
			var moved := _events_row(now[bloc]) - _events_row(was[bloc])
			var told := float((card["blocs"] as Dictionary).get(bloc, 0.0))
			if absf(moved - told) > EPS:
				_fail("%s, %s: the Events row moved %.6f, the card said %.6f" % [choice_id, bloc, moved, told])
			moved_any = moved_any or absf(moved) > 0.01
		var national := _events_row(Opinion.causes(ns)) - _events_row(was_national)
		if absf(national - float(card["total"])) > EPS:
			_fail("%s: the national Events row moved %.6f, the card's total %.6f" % [choice_id, national, card["total"]])
		if record.get("booked", null) != card["blocs"]:
			_fail("%s: the history row keeps %s, the card said %s" % [choice_id, record.get("booked"), card["blocs"]])
		var choice: Dictionary = Events.event_by_id(loader, EVENT).choice_by_id(choice_id)
		var money := EffectTags.booked(state, loader, choice)
		if var_to_str(money) != var_to_str(card["money"]):
			_fail("%s: the money %s is not the inbox card's %s" % [choice_id, card["money"], money])
	if not moved_any:
		_fail("no choice moved a group: the case pins nothing")
	if (read["choices"][MONEY]["money"] as Dictionary).is_empty():
		_fail("%s books no money: the money case pins nothing" % MONEY)


## A group already near its bound moves only what the bound leaves: rural at 0.99 has 0.01 to
## give, so staffing the crossing gives it 0.4 points, not 40 x 0.0516.
func _check_near_the_bound(state, loader) -> void:
	var world = state.duplicate_state()
	var ns = world.player()
	ns.add_bloc_offset("rural", 0.99 - float(ns.bloc_offset.get("rural", 0.0)), "laws", LK.BLOC_OFFSET_MIN, LK.BLOC_OFFSET_MAX)
	var told := float(EventPoints.of(world, loader, EVENT)["choices"][MONEY]["blocs"]["rural"])
	if absf(told - OpinionK.APPROVAL_SPAN * 0.01) > 1e-6:
		_fail("rural at its bound: the card said %.4f, the bound leaves %.4f" % [told, OpinionK.APPROVAL_SPAN * 0.01])
	_deliver(world, loader, ns)
	var record := Events.answer(world, loader, EVENT, MONEY)
	if absf(float(record.get("booked", {}).get("rural", 0.0)) - told) > EPS:
		_fail("rural at its bound: the answer booked %s, the card said %.4f" % [record.get("booked"), told])


## Two copies, one answered and one not; Opinion's tick alone, month by month: the answered
## copy's groups pull away by the felt share of their points.
func _check_months(state, loader) -> void:
	var read := EventPoints.of(state, loader, EVENT)
	var half := int(read["half_months"])
	var most := int(read["most_months"])
	if half != 3 or most != 9 or EventPoints.months_to_feel(1.0) <= most:
		_fail("at INERTIA_RATE %.2f half is felt at 3 months and nine tenths at 9, read %d and %d" % [OpinionK.INERTIA_RATE, half, most])
	var points: Dictionary = read["choices"][NO_MONEY]["blocs"]
	var answered = state.duplicate_state()
	var quiet = state.duplicate_state()
	_deliver(answered, loader, answered.player())
	Events.answer(answered, loader, EVENT, NO_MONEY)
	for month in range(1, most + 1):
		Opinion.tick_month(answered)
		Opinion.tick_month(quiet)
		for bloc in points:
			var pts := float(points[bloc])
			if absf(pts) < 0.1:
				continue
			var felt := (float(answered.player().bloc_approval[bloc]) - float(quiet.player().bloc_approval[bloc])) / pts
			if month == half - 1 and felt >= EventPoints.HALF or month == half and felt < EventPoints.HALF:
				_fail("%s: %.3f felt at month %d against half at %d" % [bloc, felt, month, half])
			if month == most - 1 and felt >= EventPoints.MOST or month == most and felt < EventPoints.MOST:
				_fail("%s: %.3f felt at month %d against nine tenths at %d" % [bloc, felt, month, most])


## One read of a three-choice event: three nation copies and their appliers, about 2 ms on the
## author's machine (2026-12-05). Bounded against ONE world copy timed in the same process, so a
## slow runner slows both sides: a read that copied the world would cost at least that.

func _check_cost(state, loader) -> void:
	EventPoints.of(state, loader, EVENT)  # warm
	var read := INF
	var world := INF
	for batch in 5:  # the best of five batches a side: a GC pause or a busy core spoils one, not the bound
		var t0 := Time.get_ticks_usec()
		for i in 5:
			EventPoints.of(state, loader, EVENT)
		read = minf(read, float(Time.get_ticks_usec() - t0) / 5000.0)
		t0 = Time.get_ticks_usec()
		for i in 5:
			state.duplicate_state()
		world = minf(world, float(Time.get_ticks_usec() - t0) / 5000.0)
	print("EventPoints.of, three choices: %.2f ms a read; one world copy %.2f ms (best of five batches)" % [read, world])
	if read >= world:
		_fail("one read cost %.2f ms, a world copy %.2f: a world copy crept in?" % [read, world])


## Every choice of every event: the card's money is the inbox card's own booked() figure.
func _check_money_everywhere(state, loader) -> void:
	var priced := 0
	for ev in loader.events:
		var read := EventPoints.of(state, loader, String(ev.id))
		for choice in ev.choices:
			var card: Dictionary = read["choices"][String(choice.get("id", ""))]
			var money := EffectTags.booked(state, loader, choice)
			priced += 1 if not money.is_empty() else 0
			if var_to_str(money) != var_to_str(card["money"]):
				_fail("%s.%s: the card's money %s is not the inbox's %s" % [ev.id, choice.get("id"), card["money"], money])
	if priced == 0:
		_fail("no choice in content books money: the sweep pins nothing")


## Every choice of every event: the card's sectors are what the answer, given for real on a world
## copy, moves each sector's regulation burden by; a choice with no company effect names none.
func _check_sectors_everywhere(state, loader) -> void:
	var moved := 0
	for ev in loader.events:
		var read := EventPoints.of(state, loader, String(ev.id))
		for choice in ev.choices:
			var choice_id := String(choice.get("id", ""))
			var told: Dictionary = read["choices"][choice_id]["sectors"]
			var company: Dictionary = (choice.get("effects", {}) as Dictionary).get("company", {})
			if company.is_empty():
				if not told.is_empty():
					_fail("%s.%s has no company effect, the card names sectors %s" % [ev.id, choice_id, told])
				continue
			var world = state.duplicate_state()
			var ns = world.player()
			var was: Dictionary = ns.regulation_burden.duplicate()
			_deliver(world, loader, ns, String(ev.id))
			if Events.answer(world, loader, String(ev.id), choice_id).is_empty():
				_fail("%s.%s: the answer did not land" % [ev.id, choice_id])
				continue
			for sector in ns.regulation_burden.keys() + told.keys():
				var booked := float(ns.regulation_burden.get(sector, 0.0)) - float(was.get(sector, 0.0))
				if absf(booked - float(told.get(sector, 0.0))) > EPS:
					_fail("%s.%s, %s: the burden moved %.4f, the card said %.4f" % [ev.id, choice_id, sector, booked, float(told.get(sector, 0.0))])
				moved += 1 if absf(booked) > EPS else 0
	if moved == 0:
		_fail("no company choice moved a burden: the sweep pins nothing")


## A sector at the register's bound moves only what the bound leaves: industry at -0.98 has 0.02 to
## give, so deregulating (-0.15) books -0.02 on the card as in the game, not the authored -0.15.
func _check_sector_at_the_bound(state, loader) -> void:
	var world = state.duplicate_state()
	var ns = world.player()
	ns.regulation_burden["industry"] = -CK.REGULATION_BURDEN_MAX + 0.02
	var told := float(EventPoints.of(world, loader, "sector_shock")["choices"]["deregulate"]["sectors"].get("industry", 0.0))
	_deliver(world, loader, ns, "sector_shock")
	Events.answer(world, loader, "sector_shock", "deregulate")
	var booked := float(ns.regulation_burden["industry"]) - (-CK.REGULATION_BURDEN_MAX + 0.02)
	if absf(told + 0.02) > EPS or absf(booked - told) > EPS:
		_fail("industry at its bound: the card said %.4f, the answer booked %.4f, the bound leaves -0.02" % [told, booked])


## The read copies the nation alone because the applier writes only the nation; an ownership
## bill (Bills.adopt) is the one channel that writes outside it.
func _check_no_ownership_bill(loader) -> void:
	for ev in loader.events:
		for choice in ev.choices:
			if (choice.get("effects", {}) as Dictionary).has("company_ownership"):
				_fail("%s.%s carries an ownership bill: EventPoints' nation copy no longer holds" % [ev.id, choice.get("id")])


func _deliver(world, loader, ns, event_id := EVENT) -> void:
	var month := Events._absolute_month(int(world.year), int(world.month))
	if not Events._deliver(world, ns, loader, Events.event_by_id(loader, event_id), month, true):
		_fail("%s did not reach the desk" % event_id)


func _events_row(causes: Dictionary) -> float:
	return float((causes["rows"] as Dictionary).get("direct:" + EventPoints.SOURCE, 0.0))


func _fail(message: String) -> void:
	_failures.append(message)
	push_error("FAIL: %s" % message)


func _finish() -> void:
	if _failures.is_empty():
		print("test_event_points: all checks passed")
		quit(0)
		return
	printerr("test_event_points: %d check(s) failed" % _failures.size())
	quit(1)
