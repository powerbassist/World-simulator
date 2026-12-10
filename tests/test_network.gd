extends SceneTree

## V2.7. The graph, the index and the two properties every later reader rests on.

const DataLoader = preload("res://src/core/data_loader.gd")
const GameState = preload("res://src/core/game_state.gd")
const Network = preload("res://src/sim/network.gd")
const Regions = preload("res://src/sim/regions.gd")
const NetworkTime = preload("res://src/sim/network_time.gd")
const NetworkLoader = preload("res://src/core/loaders/network_loader.gd")
const RegionsLoader = preload("res://src/core/loaders/regions_loader.gd")
const NK = preload("res://src/sim/network_constants.gd")

var _failures: Array[String] = []


func _init() -> void:
	var loader = DataLoader.new()
	loader.load_all()
	if not loader.errors.is_empty():
		_fail("data did not load: %s" % [loader.errors])
		_report()
		return
	_check_leaf()
	_check_adjacency(loader)
	_check_mean_one(loader)
	_check_specialisation()
	_check_memo_holds_the_roster(loader)
	_check_warm(loader)
	_check_split_matches_reference(loader)
	_check_probe_pins(loader)
	_check_pass2_guards()
	_check_modes_refused()
	_report()


## A LEAF, asserted from the source rather than promised in a comment --
## tests/test_regions.gd's idiom, and the property every "takes plain Dictionaries"
## claim in this file rests on.
func _check_leaf() -> void:
	var text := FileAccess.get_file_as_string("res://src/sim/network.gd")
	for forbidden in [
		"src/sim/regions.gd", "src/sim/economy.gd", "src/sim/migration.gd",
		"src/core/data_loader.gd", "src/core/region.gd", "src/sim/projects.gd",
	]:
		if text.contains("preload(\"res://%s\")" % forbidden):
			_fail("src/sim/network.gd preloads %s -- it is a leaf and takes the graph as data" % forbidden)


func _check_adjacency(loader) -> void:
	var adj: Dictionary = Network.adjacency(loader.region_graph)
	if adj.size() != 277:
		_fail("adjacency covers %d regions, expected 277" % adj.size())
	# Symmetric: an undirected edge stated once must be readable from both ends, or
	# a Dijkstra from Marseille and one from Ajaccio disagree about the crossing.
	for region_id in adj.keys():
		for entry in adj[region_id]:
			var back: Array = adj.get(entry[0], [])
			var found := false
			for other in back:
				if String(other[0]) == region_id:
					found = true
			if not found:
				_fail("edge %s-%s is not symmetric" % [region_id, entry[0]])
				return


## THE PROPERTY EVERY PRICE BUILT ON THIS RESTS ON, checked at 1e-12 --
## Siting.normalised()'s bar. A multiplier whose weighted mean is not one is a silent
## retune of whatever constant multiplies it, and here that constant is the growth
## rate of a whole nation.
func _check_mean_one(loader) -> void:
	for nation_id in ["FRA", "DEU", "ITA"]:
		var state = GameState.new_game(loader, nation_id)
		var ns = state.nations[nation_id]
		var list: Array = loader.regions.get(nation_id, [])
		var weights: Dictionary = {}
		for region in list:
			weights[region.id] = Regions.share_of(ns, region.id)
		var index: Dictionary = Network.accessibility(loader.region_graph, weights)
		var weighted: float = 0.0
		var total: float = 0.0
		for region_id in weights.keys():
			weighted += float(weights[region_id]) * float(index.get(region_id, 0.0))
			total += float(weights[region_id])
		if absf(weighted / total - 1.0) > 0.000000000001:
			_fail("%s accessibility weighted mean is %.15f, not 1.0" % [nation_id, weighted / total])


func _check_specialisation() -> void:
	var identical: float = Network.specialisation({"a": 0.5, "b": 0.5}, {"a": 0.5, "b": 0.5})
	if absf(identical) > 0.000001:
		_fail("a region with the national mix reads specialisation %f, not 0.0" % identical)
	var disjoint: float = Network.specialisation({"a": 1.0, "b": 0.0}, {"a": 0.0, "b": 1.0})
	if absf(disjoint - 1.0) > 0.000001:
		_fail("a fully disjoint mix reads specialisation %f, not 1.0" % disjoint)


## The memo must hold ONE ENTRY PER NATION for a full EU-27 sweep. MEMO_MAX was
## sized to the ten-nation roster ("a linear scan ... is nothing" beside the
## sweep it saves) and 16 slots cannot serve 29: a monthly sweep evicts its own
## head, so every accessibility call in every pass was a miss paying the full
## recompute plus a graph deep-copy -- four sweeps a month across main.gd's
## Energy pre-pass, Economy, Migration and map_flows. This test fails on the old
## constant and pins the invariant the fix exists for, so the next roster growth
## re-opens MEMO_MAX on purpose.
func _check_memo_holds_the_roster(loader) -> void:
	var graph: Dictionary = loader.region_graph
	var endowment: Dictionary = graph.get("endowment", {})
	var ids: Array = endowment.keys()
	if ids.size() < 29:
		_fail("only %d regions in the graph; the roster-sweep test needs 29" % ids.size())
		return
	Network._memo.clear()
	var first_weights: Dictionary = {}
	var first_index: Dictionary = {}
	for i in range(29):
		var weights: Dictionary = {}
		for j in range(i + 7):
			weights[String(ids[j])] = 1.0 / float(j + 1)
		var index: Dictionary = Network.accessibility(graph, weights)
		if i == 0:
			first_weights = weights
			first_index = index
	if Network._memo.size() != 29:
		_fail("memo holds %d entries after a 29-nation sweep, expected 29 (MEMO_MAX %d)" % [
			Network._memo.size(), Network.MEMO_MAX])
	# A re-call with equal weights must come back from the memo, not the sweep.
	# The observable is IDENTITY between two consecutive equal-weights calls --
	# the hit path returns the stored object, and a value comparison would pass
	# even for a cache that recomputed every time (same formula, same values).
	var hit_a = Network.accessibility(graph, first_weights.duplicate())
	var hit_b = Network.accessibility(graph, first_weights.duplicate())
	if not is_same(hit_a, hit_b):
		_fail("two consecutive equal-weights calls returned different objects -- the memo is not serving hits")


## warm() must populate the distance table, and main.gd must call it at boot:
## the ~2 s one-time build is boot cost when paid eagerly and a freeze on the
## player's first month boundary when paid lazily. The source scan is the
## wiring half of the pin -- the same idiom test_regions.gd uses for callers
## that must not quietly disappear.
func _check_warm(loader) -> void:
	var graph: Dictionary = loader.region_graph
	Network._matrix_rows.clear()
	Network._matrix_graph = {}
	Network.warm(graph)
	if Network._matrix_rows.size() != graph.get("endowment", {}).size():
		_fail("warm() built %d distance rows, expected %d" % [
			Network._matrix_rows.size(), graph.get("endowment", {}).size()])
	var text := FileAccess.get_file_as_string("res://src/ui/main.gd")
	if not text.contains("Net.warm("):
		_fail("src/ui/main.gd no longer warms the network table at boot")
	_check_warm_step(graph)


## V4.9a. The loading screen's sliced warm must leave the SAME table warm() does --
## same rows, same key order, same foreign sums -- or the bar would be buying its
## motion with a different world. A 1 us budget forces one row per slice, so the
## fraction must climb on every call and land on exactly 1.0.
func _check_warm_step(graph: Dictionary) -> void:
	var reference_rows: Dictionary = Network._matrix_rows.duplicate(true)
	var reference_foreign: Dictionary = Network._foreign_rows.duplicate(true)
	Network._matrix_rows = {}
	Network._matrix_graph = {}
	Network._foreign_rows = {}
	Network._foreign_graph = {}
	var last := 0.0
	var steps := 0
	var expected: int = graph.get("endowment", {}).size()
	while true:
		var fraction: float = Network.warm_step(graph, 1)
		steps += 1
		if fraction <= last and fraction < 1.0:
			_fail("warm_step() fraction did not climb: %.4f after %.4f" % [fraction, last])
			return
		last = fraction
		if fraction >= 1.0 or steps > expected + 1:
			break
	if last != 1.0:
		_fail("warm_step() never finished (%.4f after %d steps)" % [last, steps])
	if steps != expected:
		_fail("warm_step() at 1 us took %d slices, expected one per row (%d)" % [steps, expected])
	if Network._matrix_rows != reference_rows:
		_fail("warm_step() built a different distance table than warm()")
	if Network._matrix_rows.keys() != reference_rows.keys():
		_fail("warm_step() built the rows in a different order than warm()")
	if Network._foreign_rows != reference_foreign:
		_fail("warm_step() left different foreign sums than warm()")
	if Network.warm_step(graph, 1) != 1.0:
		_fail("warm_step() on a warm table did not report 1.0")


## The foreign-endowment split regroups the interleaved market-potential sum,
## so its values are the same numbers to the last bits only if the algebra is
## right. This holds the split to 1e-9 RELATIVE against a reference copy of the
## old interleaved form, over every nation's real weights at a new game --
## the same bar Siting.normalised() is held to, and loose enough that the
## regrouping's own last-bit reordering cannot trip it.
func _check_split_matches_reference(loader) -> void:
	var state = GameState.new_game(loader, "FRA")
	var graph: Dictionary = loader.region_graph
	# The reference's distance rows are a function of the graph alone, never of a
	# nation's weights, so they are built ONCE here and handed in. They used to be
	# rebuilt inside every _reference_accessibility call -- 112 Dijkstra rows for each of
	# the 41 nations, 406 s of this test's ~450 s -- for the same numbers each time.
	# They still come from Network.distances_from, not from Network's own matrix
	# (warm()), so the reference stays independent of the split it checks.
	var rows: Dictionary = {}
	for region_id in graph.get("endowment", {}).keys():
		rows[String(region_id)] = Network.distances_from(graph, String(region_id))
	for nation_id in state.nations.keys():
		var ns = state.nations[nation_id]
		var region_list: Array = state.regions.get(nation_id, [])
		var weights: Dictionary = {}
		for region in region_list:
			weights[region.id] = Regions.share_of(ns, region.id)
		var split: Dictionary = Network.accessibility(graph, weights)
		var reference: Dictionary = _reference_accessibility(graph, weights, rows)
		for region_id in split.keys():
			var a: float = float(split[region_id])
			var b: float = float(reference.get(region_id, 0.0))
			# A NaN on either side makes the comparison below false, so it would pass:
			# a reference built from empty rows (0 / 0) read as agreement.
			if is_nan(a) or is_inf(a) or is_nan(b) or is_inf(b):
				_fail("accessibility %s/%s is not finite: split %s, reference %s" % [nation_id, region_id, a, b])
				return
			if absf(a - b) > 1e-9 * maxf(1.0, absf(b)):
				_fail("split accessibility %s/%s reads %.17f, reference %.17f" % [
					nation_id, region_id, a, b])
				return


## The pre-split form, kept verbatim as the reference the split must agree with.
func _reference_accessibility(graph: Dictionary, weights: Dictionary, rows: Dictionary) -> Dictionary:
	var NetK = preload("res://src/sim/network_constants.gd")
	var raw: Dictionary = {}
	var ids: Array = weights.keys()
	ids.sort()
	var endowment: Dictionary = graph.get("endowment", {})
	for region_id in ids:
		var dist: Dictionary = rows.get(String(region_id), {})
		var potential: float = 0.0
		for other in endowment.keys():
			if String(other) == String(region_id):
				continue
			var d = dist.get(other)
			if d == null:
				continue
			var mass: float = float(weights.get(other, 0.0))
			if mass <= 0.0:
				mass = float(endowment.get(other, 0.0))
			potential += mass * exp(-float(d) / (NetK.DECAY_H * NetK.V_REF))
		raw[region_id] = potential
	var weighted: float = 0.0
	var total: float = 0.0
	for region_id in ids:
		weighted += float(weights[region_id]) * float(raw[region_id])
		total += float(weights[region_id])
	var out: Dictionary = {}
	var mean: float = weighted / total
	for region_id in ids:
		out[region_id] = float(raw[region_id]) / mean
	return out



## V5.4c: the hours priced at load (src/sim/network_time.gd) against the reference,
## tools/network_time_probe.py on the same committed files (2026-12-06): best-mode
## shortest hours for the spec's ten timetable pairs (1e-6), the derived V_REF (the
## edges' great-circle km over their hours, 1e-4), the express row count, and the
## start-of-game index for France and Poland at DECAY_H (1e-3, the probe weighs the
## authored gdp_share where the game weighs its output shares).
const PROBE_PAIRS := [
	["FR1", "FRK", 2.112618], ["FR1", "FRL", 3.583674], ["DE3", "DE2", 3.605079],
	["PL91", "PL21", 2.147244], ["UKI", "UKM", 5.148904], ["ES30", "ES51", 2.932428],
	["FR1", "BE1", 1.561307], ["FR1", "UKI", 2.795528], ["AT13", "DE2", 3.374191],
	["DE3", "PL91", 4.503947],
]
const PROBE_INDEX := {
	"FRA": {"FR1": 1.026174, "FRB": 1.002312, "FRC": 1.024415, "FRD": 0.982042, "FRE": 1.030995,
		"FRF": 1.050256, "FRG": 0.970638, "FRH": 0.980393, "FRI": 0.970391, "FRJ": 0.935788,
		"FRK": 1.00369, "FRL": 0.965236, "FRM": 0.631717},
	"POL": {"PL21": 1.006703, "PL22": 1.016395, "PL41": 1.021494, "PL42": 1.021355,
		"PL43": 1.020296, "PL51": 1.030305, "PL52": 1.023689, "PL61": 0.989697, "PL62": 0.964374,
		"PL63": 0.971878, "PL71": 0.990458, "PL72": 0.984639, "PL81": 0.971605, "PL82": 0.988765,
		"PL84": 0.960687, "PL91": 0.991608, "PL92": 0.982432},
}

func _check_probe_pins(loader) -> void:
	var graph: Dictionary = loader.region_graph
	var edges: Array = graph.get("edges", [])
	var hours: Array = graph.get("hours", [])
	if hours.size() != edges.size():
		_fail("%d edge hours for %d edges -- NetworkLoader did not price the graph" % [hours.size(), edges.size()])
		return
	if (graph.get("express", []) as Array).size() != 817:
		_fail("%d express rows, expected 817 (data/network/rail_speed_osm.json)" % (graph.get("express", []) as Array).size())
	var km_sum := 0.0
	var h_sum := 0.0
	for i in edges.size():
		km_sum += float(edges[i][2])
		h_sum += float(hours[i])
	if absf(km_sum / h_sum - 73.569202) > 0.0001:
		_fail("V_REF by its own rule reads %.6f, the probe 73.569202" % (km_sum / h_sum))
	for pair in PROBE_PAIRS:
		var h := Network.hours_between(graph, pair[0], pair[1])
		if absf(h - float(pair[2])) > 0.000001:
			_fail("%s-%s reads %.6f h, the probe %.6f" % [pair[0], pair[1], h, pair[2]])
	for nation_id in PROBE_INDEX.keys():
		var state = GameState.new_game(loader, nation_id)
		var ns = state.nations[nation_id]
		var weights: Dictionary = {}
		for region in loader.regions.get(nation_id, []):
			weights[region.id] = Regions.share_of(ns, region.id)
		var index: Dictionary = Network.accessibility(graph, weights)
		for region_id in PROBE_INDEX[nation_id].keys():
			var want := float(PROBE_INDEX[nation_id][region_id])
			if absf(float(index.get(region_id, -1.0)) - want) > 0.001:
				_fail("%s index reads %.6f, the probe %.6f" % [region_id, float(index.get(region_id, -1.0)), want])


func _fail(message: String) -> void:
	_failures.append(message)


func _report() -> void:
	for message in _failures:
		printerr("FAIL: %s" % message)
	if _failures.is_empty():
		print("test_network: all checks passed")
	quit(1 if not _failures.is_empty() else 0)


## #537 pass 2's guards, on hand-built inputs. (a) forget(): the caches key by identity,
## so a graph written after it was read keeps its old adjacency until forget() runs --
## NetworkLoader's call. (b) A short `hours` array costs every edge its km, loudly. (c)
## price() counts the edges the gap rule priced and the loader refuses past the cap.
## (d) A row endpoint with no nation feeds no "" profile.
func _check_pass2_guards() -> void:
	var g := {"endowment": {"A": 1.0, "B": 1.0, "C": 1.0},
		"edges": [["A", "B", 100.0, "land"], ["B", "C", 50.0, "land"]], "hours": [1.0, 1.0]}
	if not is_equal_approx(Network.hours_between(g, "A", "B"), 1.0):
		_fail("a priced edge of 1 h reads %.4f h" % Network.hours_between(g, "A", "B"))
	(g["hours"] as Array)[0] = 2.0
	var other := {"endowment": {}, "edges": []}
	Network.forget(other)  # not the cached instance: the stale table stays
	if not is_equal_approx(Network.hours_between(g, "A", "B"), 1.0):
		_fail("forget() of another graph dropped this one's table")
	Network.forget(g)
	if not is_equal_approx(Network.hours_between(g, "A", "B"), 2.0):
		_fail("forget() kept a stale table: %.4f h, not 2" % Network.hours_between(g, "A", "B"))
	var short := {"endowment": g["endowment"], "edges": g["edges"], "hours": [1.0]}
	## expects-error: network: 1 edge hours for 2 edges; every edge costs its km
	var km_cost := Network.hours_between(short, "A", "B") * NK.V_REF
	if not is_equal_approx(km_cost, 100.0):
		_fail("a misaligned hours array priced A-B at %.2f, not its 100 km" % km_cost)
	var gc := 100.0
	var priced := NetworkTime.price([["A", "B", gc, "land"]], {"A": "X", "B": "X"}, {}, {}, {}, [])
	if int(priced["gaps"]) != 1 or not is_equal_approx(float(priced["hours"][0]), gc * NK.DETOUR / NK.ROAD_KMH):
		_fail("an edge no data prices: gaps %s, hours %s" % [priced["gaps"], priced["hours"]])
	var probe := FaultLoader.new()
	NetworkLoader.check_gaps(probe, NK.GAP_EDGES_MAX)
	if not probe.errors.is_empty():
		_fail("the gap cap refused %d edges, the cap itself" % NK.GAP_EDGES_MAX)
	NetworkLoader.check_gaps(probe, NK.GAP_EDGES_MAX + 1)
	if probe.errors.size() != 1:
		_fail("%d gap edges loaded with no error" % (NK.GAP_EDGES_MAX + 1))
	_check_empty_graph_refused()
	var rows := [{"a": "A", "b": "Z", "km": 10.0, "speed": {"160-200": 1.0}}]
	var profiles := NetworkTime._nation_profiles(rows, {"A": "X"})
	if profiles.has(""):
		_fail("a region in no nation built the '' profile: %s" % [profiles.keys()])


## A graph file with `edges: []` is refused at load, where the absent file is: before
## #537's follow-up it loaded clean and only a priced trip push_error'd (city_hours).
func _check_empty_graph_refused() -> void:
	var path := "user://test_network_graph.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))  # an interrupted run's
	# A bad row errors once and not again as "no edges"; a good row loads clean.
	for case in [[[], 1], [[["A"]], 1], [[["A", "B", 10.0, "land"]], 0]]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"edges": case[0], "endowment": {"A": 1.0, "B": 1.0}}))
		f.close()
		var probe := FaultLoader.new()
		RegionsLoader.load_region_graph(probe, path)
		if probe.errors.size() != int(case[1]):
			_fail("a graph of %d edges loaded with errors %s" % [(case[0] as Array).size(), probe.errors])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


class FaultLoader extends RefCounted:
	var errors: Array[String] = []
	var region_graph: Dictionary = {}


## THE MODE TABLE IS REFUSED LOUDLY, as the graph is: a mode the code names but the file
## lacks, a cell gone missing or a cell in another unit would price a line, or route it,
## by a figure nobody wrote. The real file loads all of them; each broken copy names itself.
func _check_modes_refused() -> void:
	var real = JSON.parse_string(FileAccess.get_file_as_string("res://data/network/modes.json"))
	var ok := {"errors": [] as Array[String], "line_modes": {}}
	NetworkLoader.load_modes(ok, "res://data/network/modes.json")
	if not ok["errors"].is_empty() or ok["line_modes"].size() != 3:
		_fail("the real mode table: %s, %d modes" % [ok["errors"], ok["line_modes"].size()])
	var broken: Array = []
	var no_mode = real.duplicate(true)
	no_mode["modes"].erase("rail")
	broken.append(["no rail", no_mode])
	var no_cell = real.duplicate(true)
	no_cell["modes"]["high_speed"].erase("tunnel_per_km")
	broken.append(["no tunnel cell", no_cell])
	var unit = real.duplicate(true)
	unit["modes"]["motorway"]["price_per_km"]["unit"] = "EUR_per_km"
	broken.append(["wrong unit", unit])
	var zero = real.duplicate(true)
	zero["modes"]["rail"]["price_per_km"]["value"] = 0
	broken.append(["zero price", zero])
	DirAccess.make_dir_recursive_absolute("user://modes_check")
	for b in broken:
		var f := FileAccess.open("user://modes_check/modes.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(b[1]))
		f.close()
		var stub := {"errors": [] as Array[String], "line_modes": {}}
		NetworkLoader.load_modes(stub, "user://modes_check/modes.json")
		if stub["errors"].is_empty():
			_fail("a mode table with %s loaded without an error" % b[0])
		if not stub["line_modes"].is_empty():
			_fail("a mode table with %s left modes behind: %s" % [b[0], stub["line_modes"].keys()])
	DirAccess.remove_absolute("user://modes_check/modes.json")
	DirAccess.remove_absolute("user://modes_check")
