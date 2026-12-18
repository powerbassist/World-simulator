extends RefCounted

## Where a region SITS -- V2.7. Model: docs/network-model.md.
##
## A LEAF, and it takes the graph as a plain Dictionary the way src/sim/siting.gd
## takes weights and signals: the caller holds the loader, this holds the arithmetic
## (U6a's Calendar.due() shape). It preloads network_constants.gd and nothing else,
## and tests/test_network.gd reads the source to say so.
##
## THE GRAPH IS ADJACENCY AND THE ROW LEFT THAT OPEN. docs/tiers/v2.md section 7
## says the choice between per-region adjacency and true routed geometry "is the
## decomposition session's first question", and the answer came from counting rather
## than from taste: adjacency over the committed polygons routes Berlin to Hamburg
## through Brandenburg and Niedersachsen and Berlin to Milan through Switzerland, so
## the transit case the note reserved for routed geometry is a PATH rather than a
## border. What adjacency cannot express is water, and that is eight authored links
## rather than a second geometry. Routed geometry is also a licence question this
## repo has already answered: docs/data-sources.md rejects OpenStreetMap on ODbL's
## share-alike and no permissively-licensed European road linework replaces it.
##
## NOTHING HERE ACCUMULATES. No tick_month(), nothing written on NationState, nothing
## in the save -- src/sim/credit.gd's stateless shape, and the reason SAVE_VERSION
## stays at 30. The index moves because the OUTPUT SHARES move, and those were
## serialised at V2.5.

const K = preload("res://src/sim/network_constants.gd")

## Two caches, both correctness-neutral and both load-bearing for the harness: the
## graph is CONTENT, so the 277x277 km-equivalent distance table is a property
## of the committed file and never changes during a run -- computing it fresh per
## call would put a full Dijkstra sweep inside every month of every nation. The
## index memo catches the other repetition: migration and unrest read the same
## nation's shares within one month, and the shares move only when the economy
## ticks. Both caches key the graph by VALUE (GDScript's == on Dictionaries):
## the graph is CONTENT, so every reference in the process -- the loader's, the
## state's, and Budget.project()'s duplicated simulation state -- holds equal
## dictionaries, and value keying is what lets a copy hit the cache instead of
## paying a full Dijkstra rebuild. The comparison is cheap next to what it
## guards (measured ~90 us against a ~1.4 ms recompute); what actually priced
## the old shape was the bound below and the deep copy per miss, both gone.
## The weights ARE rebuilt live every call, so they are compared by VALUE too:
## a caller passing a different nation's weights can never read another's
## index. Stored by reference, because content is never mutated -- data_loader
## reads it once and nothing in src/ writes through it.
static var _matrix_graph: Dictionary = {}
static var _matrix_rows: Dictionary = {}
## D14 (A'). The last two graph instances PROVEN equal, so the next test of that
## pair is by identity. The compare above (37 us measured at D14) is paid by every
## call whose graph is not the cached instance -- which is every call on
## Budget.project()'s copy (a deep duplicate, by the state-copy contract), twice per
## accessibility() miss (the table, then the foreign part), 41 nations x two systems
## a projected month: ~320 ms of a two-projection forecast refresh, measured (the
## clock unit 337 -> 191 ms, Migration's accessibility 366 -> 189). Sound on the
## promise the caches above already rest on: content is never mutated, so two
## instances found equal stay equal.
static var _equal_a: Dictionary = {}
static var _equal_b: Dictionary = {}
## ONE ENTRY PER DISTINCT WEIGHTS VECTOR, not one slot. A single slot could never
## hit the case the paragraph above describes: accessibility() is called once per
## nation per system, so between Migration's call for FRA and Unrest's call for FRA
## the other nations' calls had each evicted it, and the full market potential
## sweep ran four times a month instead of once. MEMO_MAX was 16, sized when "the
## roster is ten"; at 29 nations a single sweep evicted its own head, so no call
## in a 29-nation pass could ever hit. 32 is the roster plus headroom, and
## tests/test_network.gd pins that the memo holds a full roster sweep, so the next
## roster growth re-opens this constant on purpose.
const MEMO_MAX := 32
static var _memo: Array = []


## region id -> [[neighbour_id, cost], ...], both directions, sorted by neighbour id.
## The cost is km-equivalent: an edge's hours by its best mode x V_REF (V5.4c,
## src/sim/network_time.gd priced them at load into `hours`), and each express row
## (`express`, [a, b, hours]) joins as one more cost edge between two principal cities.
##
## THE ENDOWMENT LEFT THE COST AT V5.4c. It shortened an edge (km / endowment) while an
## edge cost great-circle km; once an edge costs its routed line's hours it would count
## the road twice, and as a speed it read Warsaw-Krakow at ten hours (spec 1.2). It keeps
## its other job, the foreign regions' MASS in _foreign_part(). A graph with no `hours`
## (a hand-built one) costs each edge its km: hours at V_REF, the same unit.
##
## Sorted because a Dictionary's insertion order must never reach a result --
## Siting.site()'s tie rule, and here it is what makes a Dijkstra reproducible when
## two routes tie to the float.
static func adjacency(graph: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for region_id in graph.get("endowment", {}).keys():
		out[region_id] = []
	var edges: Array = graph.get("edges", [])
	var hours: Array = graph.get("hours", [])
	# All edges priced or none: a short `hours` would mix hours x V_REF with raw km in
	# one graph (#537 pass 2). A hand-built graph carries no hours and costs its km.
	var priced := hours.size() == edges.size()
	if not priced and not hours.is_empty():
		push_error("network: %d edge hours for %d edges; every edge costs its km" % [hours.size(), edges.size()])
	for i in edges.size():
		var cost: float = float(hours[i]) * K.V_REF if priced else float(edges[i][2])
		_link(out, String(edges[i][0]), String(edges[i][1]), cost)
	# A built line's links (V5.4e S3a, src/sim/line_links.gd) are cost rows of express's
	# shape, kept under their own key so the content's rows stay content.
	for key in ["express", "lines"]:
		for row in graph.get(key, []):
			_link(out, String(row[0]), String(row[1]), float(row[2]) * K.V_REF)
	for region_id in out.keys():
		(out[region_id] as Array).sort_custom(func(x, y): return String(x[0]) < String(y[0]))
	return out


static func _link(out: Dictionary, a: String, b: String, cost: float) -> void:
	if not out.has(a) or not out.has(b):
		return
	(out[a] as Array).append([b, cost])
	(out[b] as Array).append([a, cost])


## Shortest km-equivalent cost from one region to every region it can reach.
## Dijkstra with a linear scan for the frontier: 277 nodes, 638 edges and 817
## express rows warm in about 3 s (V5.4c, measured), so a heap would be a data
## structure carrying no measured gain (Region.region_of_city()'s own argument).
static func distances_from(graph: Dictionary, from_id: String, own_adj: Dictionary = {}) -> Dictionary:
	var adj: Dictionary = own_adj if not own_adj.is_empty() else _adjacency_cached(graph)
	if not adj.has(from_id):
		return {}
	var dist: Dictionary = {from_id: 0.0}
	var settled: Dictionary = {}
	while true:
		var best: String = ""
		var best_d: float = INF
		# The smallest (cost, id), in one scan: the same pick the sorted strict-< scan
		# made (V5.4c dropped its per-iteration sort of the frontier, spec 4.2).
		for region_id in dist.keys():
			if settled.has(region_id):
				continue
			var d: float = float(dist[region_id])
			if d < best_d or (d == best_d and String(region_id) < best):
				best_d = d
				best = String(region_id)
		if best == "":
			break
		settled[best] = true
		for entry in adj[best]:
			var other: String = String(entry[0])
			var through: float = best_d + float(entry[1])
			if not dist.has(other) or through < float(dist[other]):
				dist[other] = through
	# In the adjacency's order, not the order the search reached each region (#570 pass 3):
	# a line can change which region the search reaches first without changing any
	# distance, and a row kept from before the line must read as the row a full rebuild
	# makes, key order included. No reader iterates a row; this is for the equality.
	var out := {}
	for region_id in adj:
		if dist.has(region_id):
			out[region_id] = dist[region_id]
	return out


## Market potential: how much of the roster's output a region can reach, discounted
## by how far away it is, normalised so the `weights`-weighted mean is EXACTLY 1.0.
##
## THE ANCHOR IS A THIRD KIND AND WAS MEASURED RATHER THAN INHERITED. V2.6b1
## normalises unrest's signal in POPULATION weights because a demonstration happens
## where the people are; V2.6b2 took campaign reach OFF that anchor because reach is
## delivered where the PLAYER goes. Accessibility is neither -- it follows the
## infrastructure. What decides it is the aggregate: this index rides on a region's
## OUTPUT growth, and V2.5's spine closes because every regional deviation is
## zero-mean in OUTPUT weights, so an index normalised in any other weighting moves
## the national total and re-opens the definitional swap. The anchor is the
## weighting in which the sum closes, and nothing else was available.
##
## `weights` is region id -> share of national output, passed in rather than read,
## so this file never learns that a NationState exists -- Regions.gdp_per_head_index()'s
## own rule one module over.
static func accessibility(graph: Dictionary, weights: Dictionary) -> Dictionary:
	for entry in _memo:
		if entry["weights"] == weights and _same_graph(graph, entry["graph"]):
			return entry["index"]
	var raw: Dictionary = {}
	var ids: Array = weights.keys()
	ids.sort()
	var endowment: Dictionary = graph.get("endowment", {})
	var rows: Dictionary = _distance_rows(graph)
	# THE SPLIT. The market potential of region i is a foreign part -- every
	# region OUTSIDE the asking nation, priced at the static endowment -- plus an
	# own-nation part priced at live output shares. The foreign part does not
	# depend on which nation is asking, so it is built ONCE per graph and
	# corrected per call: for each own region j, the foreign part already
	# counted e_j at the static endowment, so the live share w_j contributes
	# (w_j - e_j) * exp(-d/decay). The zero-share branch mirrors the per-pair
	# rule below it: a weight of 0 falls back to the endowment, which the
	# foreign part already carries, so the correction is 0. The arithmetic is
	# the old interleaved loop regrouped, so last-bit drift against it is
	# possible; tests/test_network.gd holds the split to 1e-9 against a
	# reference copy of the interleaved form, and the balance re-run gates the
	# shipping at a handful of print-boundary digits.
	var foreign: Dictionary = _foreign_part(graph)
	for region_id in ids:
		var dist: Dictionary = rows.get(String(region_id), {})
		var potential: float = float(foreign.get(String(region_id), 0.0))
		for other in weights.keys():
			if String(other) == String(region_id):
				continue
			var d = dist.get(other)
			if d == null:
				continue
			# The weight is the OTHER region's own output share where the register
			# knows it, and the endowment otherwise: a French region's market
			# includes German output, and this file holds no second nation's shares.
			var mass: float = float(weights.get(other, 0.0))
			if mass <= 0.0:
				continue
			potential += (mass - float(endowment.get(other, 0.0))) * exp(-float(d) / (K.DECAY_H * K.V_REF))
		raw[region_id] = potential
	var weighted: float = 0.0
	var total: float = 0.0
	for region_id in ids:
		weighted += float(weights[region_id]) * float(raw[region_id])
		total += float(weights[region_id])
	if total <= 0.0 or weighted <= 0.0:
		var flat: Dictionary = {}
		for region_id in ids:
			flat[region_id] = 1.0
		return flat
	var mean: float = weighted / total
	var out: Dictionary = {}
	for region_id in ids:
		out[region_id] = float(raw[region_id]) / mean
	# The graph is stored by REFERENCE (content, never mutated -- see the cache
	# comment above); the weights and the index by value, because weights are the
	# one input a caller recomputes and the index is what those callers read.
	_memo.append({
		"graph": graph,
		"weights": weights.duplicate(true),
		"index": out.duplicate(true),
	})
	while _memo.size() > MEMO_MAX:
		_memo.pop_front()
	return out


## V5.4e S3b-1: the RAW market potential of each region `weights` names -- accessibility()
## before it is normalised, read on the same cached tables: the foreign part plus the
## asking nation's live-share correction. src/sim/line_payoff.gd reads it on the graph
## before and after a line opens: the normalised index cannot show a nation's own rise,
## since its weighted mean is 1 by construction. accessibility()'s loop is left as it was,
## not routed through here, so the balance table cannot drift by a last bit.
## S3b-2: `p`, a plan() whose rows are built, is read in place of the caches: the what-if
## (src/sim/line_whatif.gd) reads a graph it never installs, so the table stays the live one.
static func raw_potential(graph: Dictionary, weights: Dictionary, p: Dictionary = {}) -> Dictionary:
	var endowment: Dictionary = graph.get("endowment", {})
	var rows: Dictionary = p["rows"] if not p.is_empty() else _distance_rows(graph)
	var foreign: Dictionary = p["foreign"] if not p.is_empty() else _foreign_part(graph)
	var out: Dictionary = {}
	for region_id in weights.keys():
		if not p.is_empty():
			unbuilt(p, String(region_id), true)
		var dist: Dictionary = rows.get(String(region_id), {})
		var potential: float = float(foreign.get(String(region_id), 0.0))
		for other in weights.keys():
			var d = dist.get(other)
			if String(other) == String(region_id) or d == null or float(weights[other]) <= 0.0:
				continue
			potential += (float(weights[other]) - float(endowment.get(other, 0.0))) * exp(-float(d) / (K.DECAY_H * K.V_REF))
		out[region_id] = potential
	return out


## S3c-1: whether `region_id`'s row of the plan `p` was left unbuilt. The what-if builds
## only the rows its answer reads and names them in `p.kept`; every other row is the base
## table's copy, or absent, and a read of one gives an OLD distance with no other sign. So
## raw_potential() and hours_between() call this with `loud`: such a read is an error line,
## which fails the test that makes it (tools/suite_runner.py). A plan with no `kept` is whole.
static func unbuilt(p: Dictionary, region_id: String, loud := false) -> bool:
	var kept: Dictionary = p.get("kept", {})
	var bad := p.has("kept") and not kept.has(region_id)
	if bad and loud:
		push_error("Net: read of the unbuilt row %s of a what-if plan (line_whatif.gd builds only its kept rows)" % region_id)
	return bad


## S3b-2: whether the caches hold `graph`'s table and foreign part, so table() is a lookup.
static func cached(graph: Dictionary) -> bool:
	return not _matrix_rows.is_empty() and _same_graph(graph, _matrix_graph) \
		and not _foreign_rows.is_empty() and _same_graph(graph, _foreign_graph)


## S3b-2: `graph`'s cached tables as a plan()-shaped {rows, foreign}, built if missing, for
## raw_potential()'s and hours_between()'s `p`: a reader holding it can read `graph` later,
## after the caches moved on, without rebuilding them for it (install() swaps, never writes).
static func table(graph: Dictionary) -> Dictionary:
	return {"rows": _distance_rows(graph), "foreign": _foreign_part(graph)}


## One region's row of the distance table -- V5.1-0a. The warmed table's row
## when it holds one, else distances_from() itself: the same floats either way,
## since the table IS distances_from() row by row. Industry's relocation read
## built its own rows, ~20 ms a region, which was the first month boundary's
## 2.4 s after boot while warm() had already built every one of them.
static func distance_row(graph: Dictionary, from_id: String) -> Dictionary:
	var rows: Dictionary = _distance_rows(graph)
	return rows[from_id] if rows.has(from_id) else distances_from(graph, from_id)


## Hours of travel between two regions' principal cities over the network, INF where
## none -- V5.4c, the president's journeys (src/sim/diplomacy_travel.gd). The table's
## row over V_REF: the same one Dijkstra the index and industry read. `p`: raw_potential()'s.
static func hours_between(graph: Dictionary, from_id: String, to_id: String, p: Dictionary = {}) -> float:
	if not p.is_empty():
		unbuilt(p, from_id, true)
	var row: Dictionary = p["rows"].get(from_id, {}) if not p.is_empty() else distance_row(graph, from_id)
	var d = row.get(to_id)
	return INF if d == null else float(d) / K.V_REF


## V5.4e S3a (docs/design/v5.4c-network-spec.md section 6): `graph`, which is `base` plus
## line rows, takes over the table `base` holds -- in three calls, so the month can spread
## the work over frames (#570 pass 3: whole, a trunk line froze the month that opened it
## for ~3.7 s). plan() names the rows to rebuild, build_row() rebuilds one, install()
## hands the result to the caches.
##
## The decrease test finds the rows a link can change -- source s, link (u, v, c):
## d(s, u) + c < d(s, v) or d(s, v) + c < d(s, u), read on base's table (a source a run of
## new links helps is helped by one of them directly) -- and only those rows are rebuilt,
## by distances_from() over `graph`: the very call a full build makes, so the table is the
## one a load rebuilds, to the bit (#570 pass 2: a patched sum differed in the last bits,
## and a trip's days take a ceil). Every other row is already that Dijkstra's answer, and
## so is its foreign sum, which reads that row alone. A trunk line touches nearly every
## row (Paris-Toulouse 252 of 277). Every row is rebuilt when `base` is not the cached
## table, or `graph` drops one of base's links or slows it: a slower trip is no decrease.
##
## {rows, foreign, todo}: the tables to fill (base's, shallow copies: a kept row is never
## written) and the region ids to rebuild, in the table's order.
## S3b-2: `held`, a table() or built plan of `base`, stands for the cached one: the what-if
## plans against the base it read first, whatever the cache holds by the time it runs.
static func plan(base: Dictionary, graph: Dictionary, held: Dictionary = {}) -> Dictionary:
	var all: Array = []
	for region_id in graph.get("endowment", {}).keys():
		all.append(String(region_id))
	var full := {"rows": {}, "foreign": {}, "todo": all}
	var table_rows: Dictionary = held.get("rows", _matrix_rows)
	var table_foreign: Dictionary = held.get("foreign", _foreign_rows)
	if held.is_empty() and (_matrix_rows.is_empty() or not _same_graph(base, _matrix_graph) \
			or _foreign_rows.is_empty() or not _same_graph(base, _foreign_graph)):
		return full
	var now := {}
	for row in graph.get("lines", []):
		now["%s|%s" % [row[0], row[1]]] = float(row[2])
	for row in base.get("lines", []):
		if float(now.get("%s|%s" % [row[0], row[1]], INF)) > float(row[2]):
			return full
	var touched := {}
	for row in graph.get("lines", []):
		_touched(table_rows, String(row[0]), String(row[1]), float(row[2]) * K.V_REF, touched)
	var todo: Array = []
	for region_id in table_rows:
		if touched.has(region_id):
			todo.append(String(region_id))
	return {"rows": table_rows.duplicate(), "foreign": table_foreign.duplicate(), "todo": todo}


## One region's row of `graph` and its foreign sum, into the plan: ~10-15 ms, a unit. A
## plan carrying its own `adj` (adjacency(graph): the what-if's) reads it, so the cached
## adjacency the month's own units read is not moved onto a graph it never runs.
static func build_row(graph: Dictionary, p: Dictionary, region_id: String) -> void:
	var row := distances_from(graph, region_id, p.get("adj", {}))
	p["rows"][region_id] = row
	p["foreign"][region_id] = _foreign_sum(graph.get("endowment", {}), row, region_id)


## The planned tables become the caches' for `graph`: the next read is a lookup.
static func install(graph: Dictionary, p: Dictionary) -> void:
	_matrix_graph = graph
	_matrix_rows = p["rows"]
	_foreign_graph = graph
	_foreign_rows = p["foreign"]


## The three calls at once, for a caller with no frames to spread them over.
static func extend(base: Dictionary, graph: Dictionary) -> void:
	var p := plan(base, graph)
	for region_id in p["todo"]:
		build_row(graph, p, String(region_id))
	install(graph, p)


## Every source whose trip to an end of the link (u, v, cost c) the link shortens, into
## `out`. No shortcut on d(u, v) <= c: a float Dijkstra's triangle holds only to the last
## bit (sums are taken in path order), and the scan is 277 reads a link.
static func _touched(rows: Dictionary, u: String, v: String, c: float, out: Dictionary) -> void:
	for s in rows:
		if out.size() == rows.size():
			return  # every row is rebuilt already: a trunk line's usual case
		var ds: Dictionary = rows[s]
		if float(ds.get(u, INF)) + c < float(ds.get(v, INF)) or float(ds.get(v, INF)) + c < float(ds.get(u, INF)):
			out[s] = true


## The 277 shortest-path rows (one per region), built once per distinct graph and reused. See the
## cache comment above the constants for why this is a cache and not a computation
## the caller schedules.
static func _distance_rows(graph: Dictionary) -> Dictionary:
	if not _matrix_rows.is_empty() and _same_graph(graph, _matrix_graph):
		return _matrix_rows
	var rows: Dictionary = {}
	for region_id in graph.get("endowment", {}).keys():
		rows[String(region_id)] = distances_from(graph, String(region_id))
	_matrix_graph = graph
	_matrix_rows = rows
	return rows


## adjacency() built once per distinct graph -- V5.4c. distances_from() rebuilt and
## sorted the whole adjacency on every call, 277 times per warm; the adjacency is as
## much a property of the content as the distance table it feeds (spec 4.2's ruling).
static var _adj_graph: Dictionary = {}
static var _adj: Dictionary = {}

static func _adjacency_cached(graph: Dictionary) -> Dictionary:
	if not _adj.is_empty() and _same_graph(graph, _adj_graph):
		return _adj
	_adj = adjacency(graph)
	_adj_graph = graph
	return _adj


## The caches' graph test: `==` (by value, see the cache comment above the
## constants), remembered by identity once it has held for a pair.
static func _same_graph(a: Dictionary, b: Dictionary) -> bool:
	if is_same(a, b) or (is_same(a, _equal_a) and is_same(b, _equal_b)):
		return true
	if a != b:
		return false
	_equal_a = a
	_equal_b = b
	return true


## Drops every cache when one of them holds THIS graph instance. They key graphs by
## identity on the promise that content is never mutated; the one writer that breaks
## it, NetworkLoader pricing hours and express into the loaded graph, calls this after
## it writes (#537 pass 2). Only on that instance: a second boot's fresh graph was
## never cached, and dropping the warm table it equals would rebuild it for nothing
## (test_boot_stages).
static func forget(graph: Dictionary) -> void:
	var held := is_same(graph, _matrix_graph) or is_same(graph, _adj_graph) 		or is_same(graph, _foreign_graph) or is_same(graph, _warm_graph) 		or is_same(graph, _equal_a) or is_same(graph, _equal_b)
	for entry in _memo:
		held = held or is_same(entry["graph"], graph)
	if not held:
		return
	_matrix_graph = {}
	_matrix_rows = {}
	_equal_a = {}
	_equal_b = {}
	_memo = []
	_adj_graph = {}
	_adj = {}
	_foreign_graph = {}
	_foreign_rows = {}
	_warm_graph = {}
	_warm_rows = {}


## region id -> sum over EVERY OTHER region k of endowment_k * exp(-d/decay),
## with the per-pair reachability rule of the caller applied. Nation-independent:
## the asking nation's own live shares enter as the (w - e) correction in
## accessibility(), never here. Built once per graph, keyed by the same identity
## test as the distance table -- see the cache comment above the constants.
static var _foreign_graph: Dictionary = {}
static var _foreign_rows: Dictionary = {}

static func _foreign_part(graph: Dictionary) -> Dictionary:
	if not _foreign_rows.is_empty() and _same_graph(graph, _foreign_graph):
		return _foreign_rows
	var endowment: Dictionary = graph.get("endowment", {})
	var rows: Dictionary = _distance_rows(graph)
	var out: Dictionary = {}
	for region_id in endowment.keys():
		out[String(region_id)] = _foreign_sum(endowment, rows.get(String(region_id), {}), String(region_id))
	_foreign_graph = graph
	_foreign_rows = out
	return out


## One region's foreign sum off its own distance row: the one loop _foreign_part() and
## build_row() share, so a row rebuilt alone sums to the bit what a full pass sums.
static func _foreign_sum(endowment: Dictionary, dist: Dictionary, region_id: String) -> float:
	var sum: float = 0.0
	for other in endowment.keys():
		if String(other) == region_id:
			continue
		var d = dist.get(other)
		if d == null:
			continue
		sum += float(endowment.get(other, 0.0)) * exp(-float(d) / (K.DECAY_H * K.V_REF))
	return sum


## Warms the per-graph caches. The 277x277 distance table costs ~3 s to build
## ONCE per process (2.7-3.2 s measured alone at V5.4c, priced graph and one-scan
## frontier; it was 213x213 and ~4.4 s at V4.9a, tools/boot_stages_probe.gd), and built lazily that cost landed on the player's first
## month boundary as a visible freeze -- the only slow call in 240 simmed
## months (measured, tools/_spike_probe.gd's verdict). Paid at boot instead,
## right after the state exists, where the loading moment already is.
static func warm(graph: Dictionary) -> void:
	_distance_rows(graph)
	_foreign_part(graph)


## V4.9a. warm() in slices, so the loading screen can draw between them: at 41
## nations the table measured ~4.5 s, one frozen frame the bar could not move
## through. Each slice builds whole rows with distances_from() -- the same call
## _distance_rows() makes, row by row, so the finished table is the same table
## (tests/test_network.gd pins it) -- until `budget_usec` is spent, and returns
## the fraction of rows built. 1.0 means both caches are warm and warm() is a
## no-op. A row is the unit because a row is ~10 ms (V5.4c): finer would mean a
## resumable Dijkstra for no visible gain.
static var _warm_graph: Dictionary = {}
static var _warm_rows: Dictionary = {}

static func warm_step(graph: Dictionary, budget_usec: int) -> float:
	if graph == _matrix_graph and not _matrix_rows.is_empty():
		_foreign_part(graph)
		return 1.0
	if graph != _warm_graph:
		_warm_graph = graph
		_warm_rows = {}
	var ids: Array = graph.get("endowment", {}).keys()
	if ids.is_empty():
		return 1.0
	var start := Time.get_ticks_usec()
	for region_id in ids:
		var key := String(region_id)
		if _warm_rows.has(key):
			continue
		_warm_rows[key] = distances_from(graph, key)
		if Time.get_ticks_usec() - start >= budget_usec:
			break
	if _warm_rows.size() < ids.size():
		return float(_warm_rows.size()) / float(ids.size())
	# Built in the endowment's own key order above, so the dictionary reads the
	# same way _distance_rows()'s would.
	_matrix_graph = graph
	_matrix_rows = _warm_rows
	_warm_graph = {}
	_warm_rows = {}
	_foreign_part(graph)
	return 1.0


## Half the L1 distance between a region's production mix and its nation's: 0.0 for a
## region that makes exactly what the country makes, 1.0 for one that shares nothing
## with it. Bounded in [0, 1] BY CONSTRUCTION -- two partitions each summing to 1.0
## have an L1 distance of at most 2 -- so this file ships no clamp, which is
## V1.7a's log-odds argument in a third place.
static func specialisation(mix: Dictionary, national_mix: Dictionary) -> float:
	var keys: Array = national_mix.keys()
	keys.sort()
	var l1: float = 0.0
	for key in keys:
		l1 += absf(float(mix.get(key, 0.0)) - float(national_mix[key]))
	return clampf(0.5 * l1, 0.0, 1.0)
