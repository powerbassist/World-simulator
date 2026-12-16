extends MarginContainer

## A scroll area that ends between two rows wherever it is scrolled to: it gives up the part of a row its edge would
## cut (Design, kept from #468: the bill rail's list was cut across a row).

const RingScroll = preload("res://src/ui/ring_scroll.gd")

## The tallest row given up, in shares of the view.
const TALLEST := 0.2

var scroll := RingScroll.new()
var _content: Control
var _rows: Array[Container] = []


## `content` goes in the scroll area.
func hold(content: Control) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_content = content
	scroll.add_child(content)
	resized.connect(_ask)
	content.sort_children.connect(_ask)
	scroll.get_v_scroll_bar().value_changed.connect(_ask.unbind(1))  # a hand, or the focus, scrolled it


## `rows` is a container under the content whose children are rows; there may be several.
func between(rows: Container) -> void:
	_rows.append(rows)
	rows.sort_children.connect(_ask)


func _ask() -> void:
	_snap.call_deferred()  # after the containers have placed their rows


## From this node's own height, never the shortened one, so the answer does not feed itself.
func _snap() -> void:
	if _rows.is_empty():
		return
	# The foot of what shows, in the content's own terms.
	var foot := scroll.scroll_vertical + size.y - 2.0 * RingScroll.ROOM
	var cut := 0.0
	var rows := []
	for box in _rows:
		rows.append_array(box.get_children())
	for row: Control in rows:
		var top := row.global_position.y - _content.global_position.y
		# Only while a row's height is left: a shorter view is better clipped than given up (it would show nothing).
		# A tall one (a row's open lever) is clipped too: given up whole, what the player just opened would vanish.
		if row.is_visible_in_tree() and top < foot + RingScroll.ROOM and top + row.size.y > foot and top - scroll.scroll_vertical >= row.size.y and row.size.y <= size.y * TALLEST:
			cut = foot + RingScroll.ROOM - top  # the ring's room too: the next row's first pixels would show in it
	add_theme_constant_override("margin_bottom", ceili(cut))
