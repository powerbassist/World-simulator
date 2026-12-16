extends RefCounted

## The keyboard's place on the Books across a rebuild: the page is rebuilt under a focus left on a lever or in a field
## (finances_panel.gd _holding), and the arrows should still find it. A button's focus is not kept: code focus on a
## verb would make the next Space press it.


## null where there is no place to keep; a row's id for a row's own bar; "" for the open editor's lever or field.
static func of(ctx: Dictionary, held: Control, in_editor: bool) -> Variant:
	if not (held is Slider or held is LineEdit):
		return null
	var rows: Dictionary = ctx.get("rows", {})
	for id in rows:
		if rows[id]["bar"] == held:
			return id
	return "" if in_editor else null


## `place` is of()'s answer, null for nothing to keep. Once the rebuilt page is laid out, and only if nothing took the keyboard meanwhile. The page is not scrolled to it:
## the clock turns months under a player who is reading elsewhere.
static func find(page: Control, place: Variant) -> void:
	if place == null:
		return
	var row := String(place)
	for _i in 2:
		if not page.is_inside_tree():
			return
		await page.get_tree().process_frame
	if not page.is_inside_tree() or page.get_viewport().gui_get_focus_owner() != null:
		return
	var bar = (page._ctx.get("rows", {}) as Dictionary).get(row, {}).get("bar")
	if is_instance_valid(bar):
		bar.grab_focus()
	elif is_instance_valid(page._editor):
		page._editor.focus_lever()
