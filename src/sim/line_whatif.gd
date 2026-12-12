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
## against the live one plus Net.build_row() for the rows its links change, read in place
## (Net.raw_potential's and Net.hours_between's `p`). Installing one would leave the table
## on a graph the game never runs and freeze the next month on a full rebuild. The rows
## built are a trunk line's ~250 at ~10-15 ms each, per opening that changes the graph:
## start() returns them as units for the caller to run a frame apart, as the month runs
## LineLinks.relink_units; answer() runs them at once. distances_from() moves the
## adjacency cache onto the what-if's graph meanwhile: correctness-neutral, rebuilt in a
## few ms on the next live read.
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


## The whole answer at once (start()'s units run in a row): a few seconds for a trunk line.
static func answer(state, loader, ns, row: Dictionary) -> Dictionary:
	var job := start(state, loader, ns, row)
	for unit in job["units"]:
		(unit as Callable).call()
	return job["result"]


## {units: Callables to run in order, result: filled by the last}. `row` is a line's bill
## row (LineDraft.row()); refused (Lines.refusal), there are no units and the result is
## {ok: false, refusal}. Otherwise {ok: true, openings: [{months, sections (indices),
## worth_pct, growth_pct, total_pct, pairs: [{from, to, before_h, after_h}], offset: {} or
## {pct, works}}]}, in opening order. worth_pct is what the opening adds to the nation's
## lines' worth (after the clamp), growth_pct what it buys a year once open (after the
## offset, at that month's rail works), total_pct what all the nation's lines pay once it
## is open: the figure the economy reads, which a rail work completing between two
## openings lowers, so the growths' sum is not it; offset is there when the rail works cut
## the opening. pairs: both regions in the line's nations,
## sorted, each one whose hours drop at that opening.
static func start(state, loader, ns, row: Dictionary) -> Dictionary:
	var refusal := Lines.refusal(ns, row)
	if refusal != "":
		return {"units": [], "result": {"ok": false, "refusal": refusal}}
	var q: Dictionary = UnitPrice.quote(state, ns, loader, row)
	var p := {"id": "", "type": String(row["type"]), "sections": (q["sections"] as Array).duplicate(true)}
	var months: Array = []
	for s in p["sections"]:
		if not months.has(int(s["build_months"])):
			months.append(int(s["build_months"]))
	months.sort()
	var base: Dictionary = state.region_graph
	var old: Array = base.get("lines", [])
	var graph := base
	# The live table, held: the last unit reads the base through it, so a month that installs
	# another graph while the units run (S3c spreads them over frames) is not undone by a
	# rebuild of this one. Net.plan() below needs it cached, which this read also ensures.
	var plan := Net.table(base)
	var base_plan := plan
	var steps: Array = []
	var units: Array = []
	for m in months:
		var opened: Array = []
		for k in (p["sections"] as Array).size():
			var s: Dictionary = p["sections"][k]
			if int(s["build_months"]) <= m:
				s["state"] = LK.SECTION_DONE
			if int(s["build_months"]) == m:
				opened.append(k)
		var extra := {ns.id: [p.duplicate(true)]}
		var rows := LineLinks.links(state, loader, extra)
		var step := {"months": m, "sections": opened, "graph": graph, "plan": plan, "payers": []}
		if rows != old:
			graph = LineLinks.graph_of(loader, rows)
			plan = Net.plan(base, graph)
			step.merge({"graph": graph, "plan": plan, "payers": LineLinks.payers(state, loader, rows, old, extra)}, true)
			var g := graph
			var pl := plan
			for region_id in plan["todo"]:
				units.append(func() -> void: Net.build_row(g, pl, String(region_id)))
			old = rows
		steps.append(step)
	var result := {}
	units.append(func() -> void: result.merge(_answer(state, loader, ns, base, base_plan, steps, _regions(state, ns, q))))
	return {"units": units, "result": result}


static func _answer(state, loader, ns, base: Dictionary, base_plan: Dictionary, steps: Array, regions: Array) -> Dictionary:
	var works := Projects.rail_works(ns, loader)
	var worth: float = ns.line_worth_pct
	var was_graph := base
	var was_plan := base_plan
	var openings: Array = []
	for step in steps:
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
		var by_nation := LinePayoff.shares(state, step["payers"])
		if by_nation.has(ns.id):
			var add := float(LinePayoff.gain(by_nation[ns.id], LinePayoff.read(was_graph, by_nation, was_plan)[ns.id],
				LinePayoff.read(step["graph"], by_nation, step["plan"])[ns.id])["add"])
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
					o["pairs"].append({"from": regions[i], "to": regions[j], "before_h": before, "after_h": after})
		was_graph = step["graph"]
		was_plan = step["plan"]
	return {"ok": true, "openings": openings}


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
