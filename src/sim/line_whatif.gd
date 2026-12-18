extends RefCounted

## What a drawn line would pay, and when -- V5.4e S3b-2 (docs/design/v5.4e-line-payoff.md
## section 5): for a line not yet voted, opening by opening, the months after the vote it
## opens in, the region pairs whose hours drop (before and after), the growth it buys a
## year once open, and the rail works' offset with its reason. Read only: nothing written,
## no tick, the network's cached table left on the live graph.
##
## THE SAME MACHINERY, NEVER A SECOND ONE. The links are LineLinks.links() with the drawn
## line read as if in its nation's register (its sections done as they open); the payers
## LineLinks.payers(); the gain LinePayoff.gain() over LinePayoff.read() before and after;
## the clamp LinePayoff.next_worth(); the offset Projects' rail rule (the larger of what the
## rail works pay and what the lines are worth, never the sum). tests/test_line_whatif.gd
## votes the same line, opens its sections through LineLinks.relink + Projects.refresh and
## asks for the same floats, to the bit.
##
## THE GRAPHS ARE NEVER INSTALLED. Each opening's graph gets its table from Net.plan()
## against the live table, held at start(), plus Net.build_row() for the rows its links
## change over the opening's own adjacency, read in place (Net.raw_potential's and
## Net.hours_between's `p`). Installing one would leave the table
## on a graph the game never runs and freeze the next month on a full rebuild. The rows
## built are those the answer reads (the line nations' regions, start()), at ~10-15 ms
## each, per opening that changes the graph:
## the caller runs them a frame apart (start, run_unit, done), as the month runs
## LineLinks.relink_units; answer() runs them at once, for tests and probes only. No unit
## touches a network cache: interleaved with the month's own units, neither evicts the
## other's (pass 2 on #581).
##
## WHAT IT ASSUMES, where the game reads later facts: the vote is this month (an opening
## is its sections' `build_months` after it); the nation's output shares are today's, not
## the opening month's; the other lines are the graph's today, not those that open
## meanwhile; a running rail work offsets an opening if it completes by that month
## (`months_left` <= the opening's months: Projects ticks before the lines in a month).
## A partner's stored cost share is not billed (card S6), so the drawing nation alone pays.

const LK = preload("res://src/sim/lines_constants.gd")
const Lines = preload("res://src/sim/lines.gd")
const LineLinks = preload("res://src/sim/line_links.gd")
const LinePayoff = preload("res://src/sim/line_payoff.gd")
const Projects = preload("res://src/sim/projects.gd")
const Net = preload("res://src/sim/network.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")


## The whole answer in one call: FOR TESTS AND PROBES ONLY. A 20-stop line's answer is
## ~0.9 s (line_effect_probe --whatif, S3c-1), and the author refused a 3.7 s stall (#570):
## a screen runs start() and then run_unit() a frame apart until done(), as the month runs
## its units. `every_row`: start()'s, FOR TESTS ONLY.
static func answer(state, loader, ns, row: Dictionary, every_row := false) -> Dictionary:
	var job := start(state, loader, ns, row, every_row)
	while not done(job):
		run_unit(job)
	return job["result"]


## A job whose units the caller runs in order, one run_unit() each, until done(); its
## `result` is filled by the last. `row` is a line's bill row (LineDraft.row()); refused
## (Lines.refusal), the job is done at once and the result is {ok: false, refusal}.
## Otherwise {ok: true, openings: [{months, sections (indices), worth_pct, growth_pct,
## total_pct, pairs: [{from, to, before_h, after_h}], offset: {} or {pct, works}}]}, in
## opening order. worth_pct is what the opening adds to the nation's lines' worth (after
## the clamp), growth_pct what it buys a year once open (after the offset, at that month's
## rail works), total_pct what all the nation's lines pay once it is open: the figure the
## economy reads, which a rail work completing between two openings lowers, so the
## growths' sum is not it; offset is there when the rail works cut the opening. pairs: both
## regions in the line's nations, sorted, each one whose hours drop at that opening (a
## pair no path joined before: before_h null, new_link true; pair()). The growth also
## counts trips the pairs do not list: a region of the nation brought closer to a third
## nation's region raises its potential, and the pairs name only the line nations' own.
##
## start() itself is the quote and the live table's lookup, a few ms. Each opening is one
## unit (its links, the plan, the payers: a few ms, the stops' places memoised across
## openings), which queues its rows' builds and the next opening; the answer is the last.
## Measured (tools/line_effect_probe.gd --whatif) in the PR that changes this.
##
## ONLY THE ROWS IT READS ARE BUILT (S3c-1, QA on #581): the answer reads the rows of the
## line nations' regions (`regions`: the pairs' hours, and the drawing nation's potential,
## its regions a subset), so each plan's todo and the cold table's units keep those alone.
## Every other row of a plan stays the base table's copy (or is absent, cold): read by
## mistake it gives the OLD distance, silently, which is why tests/test_line_whatif.gd
## compares the answer's bytes with `every_row`'s, the unfiltered build, kept for that.
## The plans name their built rows (`kept`), and Net's readers fail loudly on any other.
## `every_row` IS FOR TESTS ONLY: it builds every row, the cost this filter removes (a
## trunk line's ~20x, measured in S3c-1), and leaves `kept` off.
static func start(state, loader, ns, row: Dictionary, every_row := false) -> Dictionary:
	var refusal := Lines.refusal(ns, row)
	if refusal != "":
		return {"queue": [], "at": 0, "result": {"ok": false, "refusal": refusal}}
	var q: Dictionary = UnitPrice.quote(state, ns, loader, row)
	var regions := _regions(state, ns, q)
	var read := {}
	for region_id in regions:
		read[region_id] = true
	var months: Array = []
	for s in q["sections"]:
		if not months.has(int(s["build_months"])):
			months.append(int(s["build_months"]))
	months.sort()
	var base: Dictionary = state.region_graph
	# The live table, held: every opening plans against it and the last unit reads the base
	# through it, so a month that installs another graph while the units run (S3c spreads
	# them over frames) is not undone by a rebuild of this one. Cold (a harness, a screen
	# before the boot's warm ends), its kept rows are built here as units too, never
	# installed: a unit a row, so start() never spends them in one frame (pass 2 on #581).
	var queue: Array = [["open", 0]]
	var base_plan := {}
	if Net.cached(base):
		base_plan = Net.table(base)
	else:
		base_plan = {"rows": {}, "foreign": {}, "adj": Net.adjacency(base)}
		if not every_row:
			base_plan["kept"] = read
		queue = []
		for region_id in base.get("endowment", {}).keys():
			if every_row or read.has(String(region_id)):
				queue.append(["warm", String(region_id)])
		queue.append(["open", 0])
	# Every input the answer reads is taken here, with the table: the register's lines (as
	# copies), the nation's worth, rail works, output shares and regions. A month that runs
	# between the units (an opening, a tick) then changes nothing the answer reads, and the
	# answer is the start's state's, the same bytes as one call (QA on #581).
	var lines := {}
	for id in state.nations:
		var copies: Array = []
		for prog in state.nations[id].unit_programmes:
			if Lines.is_line(prog):
				copies.append({"id": String(prog.get("id", "")), "type": String(prog["type"]),
					"sections": (prog.get("sections", []) as Array).duplicate(true)})
		lines[id] = copies
	# The queue is data, never Callables bound to the job: a job holding closures that hold
	# it is a reference cycle, leaked with its plans when a screen drops it half run (#570
	# pass 3, TAKE 1, the month's own lesson).
	return {"queue": queue, "at": 0, "result": {}, "state": state, "loader": loader, "ns": ns,
		"months": months, "base": base, "base_plan": base_plan, "old": base.get("lines", []), "graph": base,
		"plan": base_plan, "steps": [], "places": {}, "lines": lines, "worth": float(ns.line_worth_pct),
		"works": Projects.rail_works(ns, loader), "shares": LinePayoff.shares(state, [ns.id]),
		"regions": regions, "read": read, "every_row": every_row,
		"p": {"id": "", "type": String(row["type"]), "sections": (q["sections"] as Array).duplicate(true)}}


static func done(job: Dictionary) -> bool:
	return int(job["at"]) >= (job["queue"] as Array).size()


static func run_unit(job: Dictionary) -> void:
	var unit: Array = job["queue"][int(job["at"])]
	job["at"] = int(job["at"]) + 1
	match String(unit[0]):
		"open":
			_opening(job, int(unit[1]))
		"warm":
			Net.build_row(job["base"], job["base_plan"], String(unit[1]))
		"row":
			var step: Dictionary = job["steps"][int(unit[1])]
			Net.build_row(step["graph"], step["plan"], String(unit[2]))
		"answer":
			job["result"].merge(_answer(job))


## Opening `i` (of job.months): its sections done, its links, and if they change the graph,
## the plan whose rows it queues; then the next opening, or the answer after the last.
static func _opening(job: Dictionary, i: int) -> void:
	var m := int(job["months"][i])
	var p: Dictionary = job["p"]
	var opened: Array = []
	for k in (p["sections"] as Array).size():
		var s: Dictionary = p["sections"][k]
		if int(s["build_months"]) <= m:
			s["state"] = LK.SECTION_DONE
		if int(s["build_months"]) == m:
			opened.append(k)
	var extra: Dictionary = (job["lines"] as Dictionary).duplicate()
	extra[job["ns"].id] = (extra.get(job["ns"].id, []) as Array) + [p.duplicate(true)]
	var rows := LineLinks.links(job["state"], job["loader"], extra, job["places"], false)
	var step := {"months": m, "sections": opened, "graph": job["graph"], "plan": job["plan"], "payers": []}
	var queue: Array = job["queue"]
	if rows != job["old"]:
		var g := LineLinks.graph_of(job["loader"], rows)
		var pl := Net.plan(job["base"], g, job["base_plan"])
		pl["adj"] = Net.adjacency(g)  # its own: the month's cached adjacency stays its graph's
		if not bool(job["every_row"]):
			pl["kept"] = job["read"]
		step.merge({"graph": g, "plan": pl,
			"payers": LineLinks.payers(job["state"], job["loader"], rows, job["old"], extra, job["places"], false)}, true)
		var read: Dictionary = job["read"]
		for region_id in pl["todo"]:
			if bool(job["every_row"]) or read.has(String(region_id)):
				queue.append(["row", (job["steps"] as Array).size(), String(region_id)])
		job.merge({"old": rows, "graph": g, "plan": pl}, true)
	job["steps"].append(step)
	queue.append(["open", i + 1] if i + 1 < (job["months"] as Array).size() else ["answer"])


static func _answer(job: Dictionary) -> Dictionary:
	var id: String = String(job["ns"].id)
	var works: Array = job["works"]
	var regions: Array = job["regions"]
	var worth: float = job["worth"]
	var was_graph: Dictionary = job["base"]
	var was_plan: Dictionary = job["base_plan"]
	var openings: Array = []
	for step in job["steps"]:
		var rail := 0.0
		var paid_by: Array = []
		for w in works:
			if bool(w["done"]) or int(w["months_left"]) <= int(step["months"]):
				rail += float(w["pct"])
				paid_by.append(w["id"])
		var o := {"months": step["months"], "sections": step["sections"], "worth_pct": 0.0, "growth_pct": 0.0,
			"total_pct": maxf(0.0, worth - rail), "pairs": [], "offset": {}}
		openings.append(o)
		if is_same(step["graph"], was_graph):
			continue  # this opening links nothing new: the graph, and every figure, as before
		# LinePayoff.shares(state, payers), read at start(): the drawing nation is the only payer.
		if (step["payers"] as Array).has(id) and (job["shares"] as Dictionary).has(id):
			var by_nation := {id: job["shares"][id]}
			var add := float(LinePayoff.gain(by_nation[id], LinePayoff.read(was_graph, by_nation, was_plan)[id],
				LinePayoff.read(step["graph"], by_nation, step["plan"])[id])["add"])
			if add > 0.0:
				var now := LinePayoff.next_worth(worth, add)
				o["worth_pct"] = now - worth
				o["growth_pct"] = maxf(0.0, now - rail) - maxf(0.0, worth - rail)
				if float(o["growth_pct"]) < float(o["worth_pct"]):
					o["offset"] = {"pct": rail, "works": paid_by}
				o["total_pct"] = maxf(0.0, now - rail)
				worth = now
		for i in regions.size():
			for j in range(i + 1, regions.size()):
				var before := Net.hours_between(was_graph, regions[i], regions[j], was_plan)
				var after := Net.hours_between(step["graph"], regions[i], regions[j], step["plan"])
				if after < before:
					o["pairs"].append(pair(regions[i], regions[j], before, after))
		was_graph = step["graph"]
		was_plan = step["plan"]
	return {"ok": true, "openings": openings}


## One listed pair. A pair the old graph could not join at all (before INF) has no before:
## `before_h` null and `new_link` true, never an "inf" for a screen to print.
static func pair(from: String, to: String, before: float, after: float) -> Dictionary:
	var joined := is_finite(before)
	return {"from": from, "to": to, "before_h": before if joined else null, "after_h": after, "new_link": not joined}


## The regions of the line's nations (the drawing nation and its partner), sorted.
static func _regions(state, ns, q: Dictionary) -> Array:
	var nations := {String(ns.id): true}
	for s in q["sections"]:
		for n in s.get("km_nation", {}):
			nations[String(n)] = true
	var out: Array = []
	for n in nations:
		for r in state.regions.get(n, []):
			out.append(String(r.id))
	out.sort()
	return out
