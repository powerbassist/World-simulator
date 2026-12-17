extends RefCounted

## This month's approval move in one line: how much of it is real and how much the poll's margin.
## A pure read over the two newest history entries, shared by the approval card and the figure's tip.
##
## The parts are cut from the WHOLE figures the player sees ("53% became 49%"), so they add up:
## the real part is the true approval rounded at both ends, the poll's is what is left of the shown move.

const ApprovalReading = preload("res://src/ui/approval_reading.gd")
const ChartSeries = preload("res://src/ui/chart_series.gd")
const Num = preload("res://src/ui/num.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")
const Strings = preload("res://src/ui/strings.gd")
const Trends = preload("res://src/ui/trends.gd")


## {shown, real, poll (points, shown == real + poll), cause (a row's name, "" for none)};
## {} without two months.
static func split(state) -> Dictionary:
	var now := Trends.entry_at(state, 0)
	var then := Trends.entry_at(state, 1)
	if not (now.has(Trends.APPROVAL_KEY) and then.has(Trends.APPROVAL_KEY)):
		return {}
	var polls := ChartSeries.polled([then, now], Trends.APPROVAL_KEY, PollingPanel.HEADLINE_KEY)
	var shown := roundi(polls[1]) - roundi(polls[0])
	var real := roundi(float(now[Trends.APPROVAL_KEY])) - roundi(float(then[Trends.APPROVAL_KEY]))
	return {"shown": shown, "real": real, "poll": shown - real, "cause": _cause(now, then, real)}


## "" when nothing moved on screen.
static func line(move: Dictionary) -> String:
	var shown := int(move.get("shown", 0))
	if shown == 0:
		return ""
	if int(move["real"]) == 0:
		return Strings.t("%s since last month, all from the poll's margin.") % _points(shown)
	if String(move["cause"]).is_empty():
		return Strings.t("%s since last month: %s real; %s from the poll's margin.") % [
			_points(shown), _points(move["real"]), _points(move["poll"])]
	return Strings.t("%s since last month: %s real, mostly %s; %s from the poll's margin.") % [
		_points(shown), _points(move["real"]), move["cause"], _points(move["poll"])]


## The cause that changed most IN THE REAL PART'S DIRECTION. Approval closes on the causes' pull over
## months, so the month's largest change often goes the other way, and naming it would read backwards.
## "" when none did (approval still closing an older gap) or an older entry has no causes.
static func _cause(now: Dictionary, then: Dictionary, real: int) -> String:
	var after: Dictionary = Opinion.causes_of(now).get("rows", {})
	var before: Dictionary = Opinion.causes_of(then).get("rows", {})
	if real == 0 or after.is_empty() or before.is_empty():
		return ""
	var keys := after.duplicate()
	keys.merge(before)
	keys.erase("neutral")
	var name := ""
	var most := ApprovalReading.LEAST
	for key in keys:
		var by := float(after.get(key, 0.0)) - float(before.get(key, 0.0))
		if by * real > 0.0 and absf(by) >= most:
			most = absf(by)
			name = ApprovalReading.row_name(key, by)
	return name


static func _points(value: int) -> String:
	return Num.f(0.0, 0) if value == 0 else Num.fs(float(value), 0)
