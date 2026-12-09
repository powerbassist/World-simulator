extends SceneTree

## Headless test: godot --headless --script res://tests/test_credits.gd
## Non-zero exit on any failure.
##
## V5.4b legend C, the credit strip's table (docs/design/v5.4b-legend-c.md 4): ATTRIBUTION.md
## holds the credit text each licence asks for, one `Credit:` line per source, and
## data/credits.json holds one row per source with that text and the map layers it covers.
## Two copies of a legal string drift, so every line must have a row and every row a line, and
## a layer the map draws must have a source: a new layer with no credit fails here.

const MapNet = preload("res://src/ui/map_net.gd")

const MARK := "Credit: "
## The ids a row may name: MapNet's mesh and badge layers, and the three it does not own.
const EXTRA_LAYERS := ["ground", "border", "landcover"]

var _failures := 0


func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/credits.json"))
	_check(typeof(parsed) == TYPE_DICTIONARY, "credits.json parses as an object")
	var rows: Array = parsed.get("sources", []) if typeof(parsed) == TYPE_DICTIONARY else []
	_check(not rows.is_empty(), "credits.json has sources")

	var drawn: Array = []
	for layer in MapNet.LAYERS:
		drawn.append(String(layer.get("row", layer["id"])))  # a layer under another's switch is credited as that switch
	for badge in MapNet.BADGES:
		drawn.append(String(badge["id"]))
	var known: Array = drawn + EXTRA_LAYERS
	var lines: Array = _credit_lines()
	var by_credit := {}
	var ids := {}
	var covered := {}
	for row in rows:
		var id := String(row.get("id", ""))
		_check(id != "" and not ids.has(id), "source id %s is set and appears once" % id)
		ids[id] = true
		_check(String(row.get("name", "")) != "", "%s has a name" % id)
		var credit := String(row.get("credit", ""))
		_check(credit != "" and not by_credit.has(credit), "%s has its own credit text" % id)
		by_credit[credit] = id
		_check(lines.has(credit), "%s: its credit text is a Credit: line of ATTRIBUTION.md" % id)
		_check(row.get("layers") is Array, "%s lists its layers" % id)
		for layer in row.get("layers", []):
			covered[String(layer)] = true
			_check(known.has(String(layer)), "%s: %s is a layer id" % [id, layer])
	for line in lines:
		_check(by_credit.has(line), "the Credit: line \"%s\" has a row in credits.json" % String(line).left(40))
	_check(lines.size() == rows.size(), "%d Credit: lines for %d rows" % [lines.size(), rows.size()])

	for layer in drawn:
		_check(covered.has(layer), "the drawn layer %s has a credited source" % layer)

	quit(1 if _failures > 0 else 0)


## The text after "Credit: " on every line of ATTRIBUTION.md that starts with it, in file order.
func _credit_lines() -> Array:
	var out: Array = []
	for line in FileAccess.get_file_as_string("res://ATTRIBUTION.md").split("\n"):
		if line.begins_with(MARK):
			out.append(line.substr(MARK.length()).strip_edges())
	return out


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
