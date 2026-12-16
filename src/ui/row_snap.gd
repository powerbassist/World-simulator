extends MarginContainer

## A scroll area that ends between two rows wherever it is scrolled to: it gives up the part of a row its edge would
## cut (Design, kept from #468: the bill rail's list was cut across a row).

const RingScroll = preload("res://src/ui/ring_scroll.gd")

## The tallest row given up, in shares of the view.
const TALLEST := 0.2

var scroll := RingScroll.new()
var _content: Control
var _rows: Array[Container] = []
## [what was asked for beside the scroll bar, the room there was] when the bar was last tried away.
var _tried := Vector2.ZERO
var _holds := 0  # frames it has fitted without its bar since that try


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


## Keeps the bar's room or gives it up, for a caller that asks once a frame. Never on auto: the bar narrows the text,
## which can wrap shorter and hide it, which widens the text again, in one frame and without end: the engine crashed on it
## (the income tax, pseudolocalized at 1080). So where it fits beside its bar, the bar goes once; back over the same need
## and room, it stays.
func settle_bar(need: float, room: float) -> void:
	var shown := scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_RESERVE
	var goes := need <= room and not (shown and _tried.is_equal_approx(Vector2(need, room)))
	if shown and goes:
		_tried = Vector2(need, room)
		_holds = 0
	elif goes:
		# The try held (three frames, as the wrap can settle late): kept, it would leave the bar for good once a passing
		# overflow came back over the same need and room.
		_holds += 1
		if _holds == 3:
			_tried = Vector2.ZERO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if goes else ScrollContainer.SCROLL_MODE_RESERVE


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
