extends RefCounted

## The keyboard's place on the Books across a rebuild: the page is rebuilt under a focus left on a lever or in a field
## (finances_panel.gd _holding), and the arrows should still find it. A button's focus is not kept: code focus on a
## verb would make the next Space press it.


## null where there is no place to keep; else the row whose own bar it is, or the editor's part by name. The same one is
## given back: on another the next arrow or digit would change another figure.
static func of(ctx: Dictionary, held: Control, editor) -> Variant:
	if not (held is Slider or held is LineEdit):
		return null
	var rows: Dictionary = ctx.get("rows", {})
	for id in rows:
		if rows[id]["bar"] == held:
			return {"row": id}
	if not is_instance_valid(editor):
		return null
	for part: String in ["_slider", "_box", "_brackets", "_brackets_box"]:
		if editor.get(part) == held:
			return {"part": part, "clicked": held.get_meta(&"clicked", false)}  # Enter still lets a clicked box go
	return {"part": "share"} if held.has_meta(&"amount") and editor.is_ancestor_of(held) else null


## `place` is of()'s answer. Once the rebuilt page is laid out, and only if nothing took the keyboard meanwhile. The page
## is not scrolled to it: the clock turns months under a player who is reading elsewhere.
static func find(page: Control, place: Variant) -> void:
	if place == null:
		return
	for _i in 2:
		if not page.is_inside_tree():
			return
		await page.get_tree().process_frame
	if not page.is_inside_tree() or page.get_viewport().gui_get_focus_owner() != null:
		return
	var editor = page._editor
	var to: Control = null
	if place.has("row"):
		to = (page._ctx.get("rows", {}) as Dictionary).get(place["row"], {}).get("bar")
	elif is_instance_valid(editor):
		if place["part"] == "share":
			var shares: Array = editor.find_children("*", "HSlider", true, false).filter(func(bar) -> bool: return bar.has_meta(&"amount"))
			to = null if shares.is_empty() else shares[0]
		else:
			to = editor.get(place["part"])
	if is_instance_valid(to):
		to.grab_focus()
		to.set_meta(&"clicked", place.get("clicked", false))
	elif is_instance_valid(editor):
		editor.focus_lever()
