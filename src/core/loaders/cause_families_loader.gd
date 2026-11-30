extends RefCounted

## data/cause-families.json: the families approval's causes are drawn in, in the file's
## order, and the rules that put a row of the split in one (Opinion.family_of reads them).


static func load_cause_families(loader, path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var parsed = null if text == "" else JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or typeof((parsed as Dictionary).get("families")) != TYPE_ARRAY:
		loader.errors.append("%s: could not read the table, expected {\"families\": [...]}" % path)
		return
	var ids := {}
	var rules := {}
	for family in parsed["families"]:
		if typeof(family) != TYPE_DICTIONARY or String(family.get("id", "")) == "" \
				or String(family.get("name", "")) == "" or typeof(family.get("rows")) != TYPE_ARRAY:
			loader.errors.append("%s: a family needs an id, a name and rows" % path)
			continue
		var id := String(family["id"])
		if ids.has(id):
			loader.errors.append("%s: duplicate family id '%s'" % [path, id])
		ids[id] = true
		for row in family["rows"]:
			if rules.has(row):
				loader.errors.append("%s: row '%s' is in two families" % [path, row])
			rules[row] = id
	var fallback := String(parsed.get("fallback", ""))
	if not ids.has(fallback):
		loader.errors.append("%s: the fallback '%s' names no family" % [path, fallback])
	var baseline := String(parsed.get("baseline", ""))
	if baseline == "" or rules.has(baseline):
		loader.errors.append("%s: the baseline '%s' must name a row no family holds" % [path, baseline])
	loader.cause_families = {"families": parsed["families"], "rules": rules, "fallback": fallback, "baseline": baseline}
