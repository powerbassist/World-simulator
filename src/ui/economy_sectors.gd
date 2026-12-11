extends RefCounted

## The Economy page's last sheet (the spec's section 2, sheet 6): where output comes from, as shares of the whole, and
## the regions' spread, with a door to the screen of the sectors and one to the regions'.

const PanelKit = preload("res://src/ui/panel_kit.gd")
const ChartKit = preload("res://src/ui/chart_kit.gd")
const EconomyRows = preload("res://src/ui/economy_rows.gd")
const Labels = preload("res://src/ui/labels.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")
const Migration = preload("res://src/sim/migration.gd")
const Regions = preload("res://src/sim/regions.gd")


static func fill(body: Control, state, loader, on_door: Callable) -> void:
	var ns = state.player()
	# Largest first, as a share: the question a sector list answers is "what is this economy made of", and an alphabetical
	# list of absolute figures answers nothing without the division done in the player's head.
	var total := 0.0
	for value in ns.sector_output.values():
		total += float(value)
	if total > 0.0:
		var ordered: Array = ns.sector_output.keys()
		ordered.sort_custom(func(a, b): return float(ns.sector_output[a]) > float(ns.sector_output[b]))
		var rows: Array = []
		for sector in ordered:
			rows.append({"label": Labels.sector(String(sector)), "value": 100.0 * float(ns.sector_output[sector]) / total})
		ChartKit.bars(body, Strings.t("Share of output"), rows, {"unit": "%", "figure": func(v: float) -> String: return "%.0f" % v})
	_regions(body, state, loader, ns)
	EconomyRows.foot(body, ["companies", "region"], on_door)


## The best and worst regions on output per head, and on reach into the national market. Never silent: every nation has
## regions and a spread, so a line that hid at zero would be a line that never appeared (V2.5, V2.7).
static func _regions(body: Control, state, loader, ns) -> void:
	var regions: Array = loader.regions.get(ns.id, [])
	if regions.is_empty():
		return
	var lo := 999.0
	var hi := 0.0
	var richest := ""
	var poorest := ""
	for region in regions:
		var v: float = Regions.gdp_per_head_index(ns, regions, region.id, Migration.region_share(ns, region.id))
		if v <= 0.0:
			continue
		if v < lo:
			lo = v
			poorest = region.region_name
		if v > hi:
			hi = v
			richest = region.region_name
	if hi > 0.0:
		PanelKit.line(body, Strings.t("Regions: %s produces x%s the national output per head, %s x%s.") % [richest, Num.f(hi, 2), poorest, Num.f(lo, 2)])
	var access: Dictionary = Regions.accessibility_for(ns, regions, state.region_graph)
	var a_lo := INF
	var a_hi := -INF
	var best := ""
	var worst := ""
	for region in regions:
		var v: float = float(access.get(region.id, 1.0))
		if v < a_lo:
			a_lo = v
			worst = region.region_name
		if v > a_hi:
			a_hi = v
			best = region.region_name
	if a_hi > 0.0 and best != "":
		PanelKit.line(body, Strings.t("Reach: %s sits x%s the national market, %s x%s.") % [best, Num.f(a_hi, 2), worst, Num.f(a_lo, 2)])
