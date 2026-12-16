extends RefCounted

## The keyboard's place on the Books across a rebuild: the page is rebuilt under a focus left on a lever or in a field
## (finances_panel.gd _holding), and the arrows should still find it. A verb's focus is not kept: code focus on it would
## make the next Space press it. A rate's steppers and the move's pickers are not verbs, and are.

## The sectors' move: its share and its two pickers, by the meta each wears.
const MARKS := [&"amount", &"from", &"to"]
const STEPPERS := [&"StepDown", &"StepUp"]


## null where there is no place to keep; else the row whose own bar it is, or the open editor's row and the part of it.
static func of(ctx: Dictionary, held: Control, editor) -> Variant:
	if held == null:
		return null
	var rows: Dictionary = ctx.get("rows", {})
	for id in rows:
		if rows[id]["bar"] == held:
			return {"row": id}
	if not is_instance_valid(editor):
		return null
	var out := {"channel": editor.channel, "key": editor.key}
	for part: String in ["_slider", "_box", "_brackets", "_brackets_box"]:
		if editor.get(part) == held:
			return out.merged({"part": part, "clicked": held.get_meta(&"clicked", false)})  # Enter still lets a clicked box go
	if not editor.is_ancestor_of(held):
		return null
	for mark in MARKS:
		if held.has_meta(mark):
			return out.merged({"mark": mark})
	return out.merged({"stepper": held.name}) if held.name in STEPPERS else null


## `place` is of()'s answer. Once the rebuilt page is laid out, and only if nothing took the keyboard meanwhile. The page
## is not scrolled to it: the clock turns months under a player who is reading elsewhere. The same figure or none: on
## another the next arrow or digit would move one the player did not choose. `page` is untyped: a quit or a load may have
## freed it, and a freed one cannot be passed as a Control.
static func find(page, place: Variant) -> void:
	if place == null:
		return
	for _i in 2:
		if not is_instance_valid(page) or not page.is_inside_tree():
			return
		await page.get_tree().process_frame
	if not is_instance_valid(page) or not page.is_inside_tree() or page.get_viewport().gui_get_focus_owner() != null:
		return
	var editor = page._editor
	var to: Control = null
	if place.has("row"):
		to = (page._ctx.get("rows", {}) as Dictionary).get(place["row"], {}).get("bar")
	elif not is_instance_valid(editor) or editor.channel != place["channel"] or editor.key != place["key"]:
		return
	elif place.has("part"):
		to = editor.get(place["part"])
	else:
		var same: Array = editor.find_children("*", "", true, false).filter(func(node) -> bool:
			return node.has_meta(place["mark"]) if place.has("mark") else node.name == place["stepper"])
		to = null if same.is_empty() else same[0]
	if is_instance_valid(to):
		to.grab_focus()
		to.set_meta(&"clicked", place.get("clicked", false))
