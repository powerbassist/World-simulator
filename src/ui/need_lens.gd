extends RefCounted

## The need lenses -- V5.4 A1 (docs/design/v5.4-need-lenses.md, the author's pick of 2026-12-11, "A puis C"):
## the Regions tab's Map chips gain one lens per unit type the nation's data offers (hospital beds,
## pupils per teacher), and the map tints by it. A pure read over the sim's public figures; the tab
## (region_panel.gd), the list (need_lens_list.gd) and the map (map_regions.gd) draw it.
##
## ONE rule for "behind": the warning card's (Units.band: the nation's few furthest behind, each at least
## a set share behind), never RegionTint's 5 % and 15 %, so the map and the card cannot disagree. Its two
## constants are still the stand-ins "pending the author's table"; the lens inherits them and says so in
## the list's own sentence, which reads them from units_constants.gd.
## The chips are the data's, never a list: a nation without a school type shows no school chip.

const Units = preload("res://src/sim/units.gd")
const UK = preload("res://src/sim/units_constants.gd")
const UnitPrice = preload("res://src/sim/unit_price.gd")
const UnitEnvelope = preload("res://src/sim/unit_envelope.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Strings = preload("res://src/ui/strings.gd")
const Num = preload("res://src/ui/num.gd")

## A lens is a measure of the tab ("jobless", "per_head", "change") with this before its type.
const PREFIX := "unit:"
## Behind, and behind with a build under way: a glyph beside the tone so the map never rests on colour
## alone (the tint's rule); the hatch (region_hatch.gd) is the pattern for the second.
const BEHIND := "▲ "
const NONE := Color(0, 0, 0, 0)


static func measure_of(type_id: String) -> String:
	return PREFIX + type_id


static func is_lens(measure: String) -> bool:
	return measure.begins_with(PREFIX)


static func type_of(measure: String) -> String:
	return measure.trim_prefix(PREFIX)


## The unit types the nation's data offers, in the catalogue's order (id order): a stock file names it.
static func types(loader, nation_id: String) -> Array:
	var out: Array = []
	for row in Units.catalogue(loader):
		var id := String(row["id"])
		if loader.unit_types.has(id) and Units.offered(loader, nation_id, id):
			out.append(id)
	return out


## The chip's words: the type's own name.
static func label(loader, type_id: String) -> String:
	return Strings.row_name("units", Units.row(loader, type_id))


## What the figure counts ("beds per 1 000 inhabitants").
static func unit_text(loader, type_id: String) -> String:
	var row: Dictionary = Units.row(loader, type_id)
	return Strings.row("units", type_id, "figure.unit", String((row.get("figure", {}) as Dictionary).get("unit", "")))


## ONE pass over the sim's figures for a lens, read once a refresh and handed to the tint, the hatch and the
## list (they each read the band and the regions' figures; three passes a click was the pass-2 nit):
## {national, band, rows, by_id}. `rows` are the regions that hold the type, worst first (ties to the
## regions' file order), each {id, region, figure, gap (a share of the nation's, negative when ahead),
## marked (in the warning's band), opens (the month its build under way opens, -1 for none)}.
static func read(ns, loader, regions: Array, type_id: String) -> Dictionary:
	var national := Units.national_figure(ns, loader, type_id)
	var shown := Units.preview(ns, loader, type_id, {})
	var gap := Units.gaps(ns, loader, type_id)
	var band := Units.band(ns, loader, type_id)
	var under_way := building(ns, type_id)
	var keyed: Array = []
	for i in regions.size():
		var id := String(regions[i].id)
		if gap.has(id) and shown.has(id):
			keyed.append([float(gap[id]), i, {"id": id, "region": regions[i], "figure": float(shown[id]), "gap": float(gap[id]),
				"marked": band.has(id), "opens": int(under_way.get(id, -1))}])
	keyed.sort_custom(func(a, b) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var rows: Array = keyed.map(func(k): return k[2])
	var by_id := {}
	for row in rows:
		by_id[row["id"]] = row
	return {"national": national, "band": band, "rows": rows, "by_id": by_id}


## Region id -> the month (absolute, UnitPrice.now's count) its build under way opens; the earliest when
## two programmes build there. A programme of another type, or one already open, is not a build under way.
static func building(ns, type_id: String) -> Dictionary:
	var out := {}
	for p in ns.unit_programmes:
		if String(p.get("type", "")) != type_id or String(p.get("state", "")) != UK.STATE_BUILDING:
			continue
		var opens := UnitPrice.opens_at(p)
		for r in p.get("rows", []):
			var id := String(r.get("region", ""))
			if not out.has(id) or opens < int(out[id]):
				out[id] = opens
	return out


## The year a build opens in.
static func opens_year(opens: int) -> int:
	return UnitEnvelope.year_of(opens)


## The banded regions with a build under way: the map hatches them, "behind, a build is under way".
static func hatched(lens: Dictionary) -> Array:
	var out: Array = []
	for row in lens["rows"]:
		if bool(row["marked"]) and int(row["opens"]) >= 0:
			out.append(String(row["id"]))
	return out


## A gap as words, + is worse whichever way the figure reads; the build sheet and its pointer's tag.
static func gap_words(gap: float) -> String:
	var pct := Num.f(absf(gap) * 100.0, 0)
	if pct == Num.f(0.0, 0):
		return Strings.t("Level with the nation")
	return (Strings.t("%s%% behind the nation") if gap > 0.0 else Strings.t("%s%% ahead of the nation")) % pct


## What the map's marks mean, under the list and on the build sheet: the short key, its threshold on the hover.
static func legend_words() -> String:
	return Strings.t("%s Marked: furthest behind. Striped: a build is under way.") % BEHIND.strip_edges()


static func legend_tip() -> String:
	return Strings.t("Marked: the regions furthest behind, %d at most, each at least %s%% behind the nation.") % [
		UK.UNIT_REGION_WORST, Num.f(UK.UNIT_REGION_BAND * 100.0, 0)]


## region id -> {tone, label} for the map's overlay: the banded regions in BAD with their glyph, every
## region holding the type with its figure printed.
static func tint(lens: Dictionary, regions: Array) -> Dictionary:
	var out := {}
	for region in regions:
		var id := String(region.id)
		var row: Dictionary = lens["by_id"].get(id, {})
		if row.is_empty():
			out[id] = {"tone": NONE, "label": ""}
		elif bool(row["marked"]):
			out[id] = {"tone": UiTheme.BAD, "label": BEHIND + Num.f(float(row["figure"]), 2)}
		else:
			out[id] = {"tone": NONE, "label": Num.f(float(row["figure"]), 2)}
	return out
