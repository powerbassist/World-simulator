extends SceneTree

## Headless test: godot --headless --script res://tests/test_approval_move.gd
## Non-zero exit on any failure.
##
## The approval line: this month's move cut into its real part and the poll's margin. The parts add up
## to the move between the two figures the player saw, and the named cause moved the way the real part did.

const ApprovalMove = preload("res://src/ui/approval_move.gd")
const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")
const TermReads = preload("res://src/ui/term_reads.gd")
const Trends = preload("res://src/ui/trends.gd")
const WorldMonth = preload("res://src/sim/world_month.gd")

var _failures: Array[String] = []


func _init() -> void:
	var loader := DataLoader.new()
	loader.load_all()
	_check_the_real_machine(loader)
	_check_the_copies_and_the_cause()
	for failure in _failures:
		printerr("FAIL: " + failure)
	print("test_approval_move: %s" % ("ok" if _failures.is_empty() else "%d failures" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _check_the_real_machine(loader) -> void:
	var state = GameState.new_game(loader, "FRA")
	if not ApprovalMove.split(state).is_empty():
		_fail("a new game has a move: %s" % ApprovalMove.split(state))
	var lines := {"poll": 0, "real": 0}
	for i in 14:
		state.month += 1
		if state.month > 12:
			state.month = 1
			state.year += 1
		WorldMonth.tick_month(state, loader)
		if state.history.size() < 2:
			continue
		var move := ApprovalMove.split(state)
		var polls := TermReads.approval([state.history[-2], state.history[-1]])
		var shown := roundi(TermReads.approval_now(state)) - roundi(polls[0])
		if move["shown"] != shown or move["real"] + move["poll"] != shown:
			_fail("month %d: the figure moved %d, the split reads %s" % [i, shown, move])
		var line := ApprovalMove.line(move)
		if shown == 0:
			if not line.is_empty():
				_fail("month %d: no move shown, but the line says: %s" % [i, line])
			continue
		var all_poll: bool = move["real"] == 0
		lines["poll" if all_poll else "real"] += 1
		if line.contains("all from the poll's margin") != all_poll:
			_fail("month %d: real %d reads: %s" % [i, move["real"], line])
		var tip := String(StripReadings.read("approval", state, loader)["tip"])
		if not tip.ends_with(line):
			_fail("month %d: the figure's tip does not end with the line: %s" % [i, tip])
	if lines["poll"] == 0 or lines["real"] == 0:
		_fail("premise: the months show %d all-poll and %d real lines" % [lines["poll"], lines["real"]])


## Two staged entries: the true figure falls 2 while the largest cause change is upward.
func _check_the_copies_and_the_cause() -> void:
	var state = GameState.new()
	state.history.assign([_entry(1, 50.0, {"issue:jobs": 3.0, "issue:growth": 0.0, "direct:laws": 1.0}),
		_entry(2, 48.0, {"issue:jobs": 2.4, "issue:growth": 2.0, "direct:laws": 1.0})])
	var move := ApprovalMove.split(state)
	if move["real"] != -2 or move["cause"] != "Unemployment":
		_fail("a fall of 2 with growth up 2.0 and jobs down 0.6 reads %s" % move)
	state.history[1] = _entry(2, 48.0, {"issue:jobs": 3.0, "issue:growth": 2.0, "direct:laws": 1.0})
	move = ApprovalMove.split(state)
	if not String(move["cause"]).is_empty():
		_fail("no cause fell, but the fall names %s" % move["cause"])
	state.history[1].erase("approval_causes")
	if not String(ApprovalMove.split(state)["cause"]).is_empty():
		_fail("an entry with no causes names one")
	if not ApprovalMove.line({"shown": 0, "real": 1, "poll": -1, "cause": ""}).is_empty():
		_fail("a move of 0 prints a line")
	var want := {
		ApprovalMove.line({"shown": -4, "real": -1, "poll": -3, "cause": "Jobs"}):
			"−4 since last month: −1 real, mostly Jobs; −3 from the poll's margin.",
		ApprovalMove.line({"shown": 1, "real": 1, "poll": 0, "cause": ""}):
			"+1 since last month: +1 real; 0 from the poll's margin.",
		ApprovalMove.line({"shown": 2, "real": 0, "poll": 2, "cause": ""}):
			"+2 since last month, all from the poll's margin.",
	}
	for got in want:
		if got != want[got]:
			_fail("the line reads '%s', not '%s'" % [got, want[got]])


func _entry(month: int, approval: float, rows: Dictionary) -> Dictionary:
	return {"year": 2027, "month": month, Trends.APPROVAL_KEY: approval,
		"approval_causes": {"rows": rows, "target": approval}}


func _fail(message: String) -> void:
	_failures.append(message)
