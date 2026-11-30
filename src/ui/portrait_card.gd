extends PanelContainer

## The player, bottom-left, for the whole game -- U5a.
##
## This is the piece that makes the difference the session was asked for: the
## game was a dashboard over a country, and a dashboard has no one sitting at
## it. A face in the corner of every screen is what turns "France's approval is
## 50%" into "they are at 50% with me".
##
## Reads state, never writes it. The approval shown is the *polled* figure, the
## same one top_bar.gd and polling_panel.gd show -- a president reads the polls,
## not the model, and three surfaces disagreeing about the number would be worse
## than any of them being wrong.
##
## The bust is art where art exists, and the drawn silhouette where it does not
## -- V2.3's split. The placeholder this card shipped alone at U5a moved into
## src/ui/portrait.gd and became the FALLBACK every surface shares: a portrait
## is found by the person's own id, the register is the list, and a person the
## art run has not reached reads as "your character goes here" rather than as a
## broken image. docs/tiers/v2.md §3's warning box owns the reasoning.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ApprovalCard = preload("res://src/ui/approval_card.gd")
const ScreenStack = preload("res://src/ui/screen_stack.gd")
const Flag = preload("res://src/ui/flag.gd")
const Portrait = preload("res://src/ui/portrait.gd")
const PollNoise = preload("res://src/ui/poll_noise.gd")
const PollingPanel = preload("res://src/ui/polling_panel.gd")
const MoodIcon = preload("res://src/ui/mood_icon.gd")
const PanelKit = preload("res://src/ui/panel_kit.gd")
const President = preload("res://src/sim/president.gd")
const StripReadings = preload("res://src/ui/strip_readings.gd")

## Its height only since V5.1-c2.3: the card heads the sidebar and takes the
## sidebar's width, and its 268 px floor would have widened the sidebar past the
## workspace's edge. The leader's line wraps instead.
const CARD_SIZE := Vector2(0, 96)
const FLAG_SIZE := Vector2(30, 20)

var _state
var _loader
var _leader_id := ""
var _emotion: int = -1  # Portrait.Emotion; -1 forces the first swap

var _bust: Control
var _approval_label: Label
var _leader_label: RichTextLabel
var _nation_label: Label
var _flag: Control
var _mood_icon: Control
var _open: Callable
## The figure is the door to the approval card (approval_card.gd), made at setup() on the stack.
var approval_button: Button
var card: ApprovalCard


func _ready() -> void:
	theme_type_variation = UiTheme.PLATE
	custom_minimum_size = CARD_SIZE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)

	# The silhouette from the first frame: no leader id exists until setup()
	# brings the loader, and an empty id is exactly the fallback path.
	_bust = Portrait.framed_for("", Vector2(54, 74))
	_bust.custom_minimum_size = Vector2(54, 74)
	row.add_child(_bust)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 1)
	row.add_child(column)

	var approval_row := HBoxContainer.new()
	approval_row.add_theme_constant_override("separation", 8)
	column.add_child(approval_row)

	_approval_label = Label.new()
	_approval_label.theme_type_variation = UiTheme.HERO
	# V5.3 (the bar rebuild): approval left the figure strip, and its reason -- which issues
	# weigh on it -- left with it, so the card keeps the tip. Read on hover, not every day.
	_approval_label.mouse_filter = Control.MOUSE_FILTER_PASS
	approval_row.add_child(_approval_label)

	# A button behind the figure, over its whole rect: the tip, and the click that opens the card.
	approval_button = Button.new()
	approval_button.theme_type_variation = UiTheme.GHOST
	approval_button.show_behind_parent = true
	approval_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	approval_button.accessibility_name = tr("Approval card")
	approval_button.mouse_entered.connect(func() -> void:
		if _state != null and _state.player() != null:
			var tip := String(StripReadings.read("approval", _state, _loader)["tip"])
			var click := tr("Click: open or close the approval card")
			approval_button.tooltip_text = "%s\n%s" % [tip, click])
	approval_button.pressed.connect(func() -> void:
		if card != null:
			card.toggle())
	_approval_label.add_child(approval_button)

	# V5.1-0c. The mood, beside the number it reads from.
	_mood_icon = MoodIcon.new()
	_mood_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	approval_row.add_child(_mood_icon)

	var approval_caption := Label.new()
	approval_caption.text = tr("APPROVAL")
	approval_caption.theme_type_variation = UiTheme.MICRO
	column.add_child(approval_caption)

	# A rich line since V5.1-d1b2 (G9): the president's own name opens their card.
	_leader_label = PanelKit.TermText.new()
	_leader_label.theme_type_variation = UiTheme.RICH_CAPTION
	column.add_child(_leader_label)

	var nation_row := HBoxContainer.new()
	nation_row.add_theme_constant_override("separation", 7)
	column.add_child(nation_row)

	_flag = Flag.new()
	_flag.custom_minimum_size = FLAG_SIZE
	_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nation_row.add_child(_flag)

	_nation_label = Label.new()
	_nation_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nation_row.add_child(_nation_label)


## Called at startup and on a load. The name, title, flag and portrait are read
## here rather than in refresh() so the per-day path stays three label writes; the
## leader is the SIM's (President.leader_id), not the nation file's. The bust slot
## holds the silhouette from _ready() until this call, since _ready() has no state.
## `open` opens a window by id, for the approval card's doors; a load keeps the one it has.
func setup(state, loader, open := Callable()) -> void:
	_state = state
	_loader = loader
	if open.is_valid():
		_open = open
	_setup_card()

	var nation = loader.nations.get(state.player_nation_id, null)
	if nation == null:
		return
	var ns = state.player()
	_leader_id = President.leader_id(ns)
	_nation_label.text = nation.nation_name
	_leader_label.set_marked("%s, %s" % [PanelKit.person(_leader_id, loader.person_name(_leader_id)), President.leader_title(ns)])
	_flag.setup(nation.flag_bands, nation.flag_layout)
	_emotion = -1
	_set_bust(Portrait.framed_for(_leader_id, Vector2(54, 74),
		Portrait.Emotion.NEUTRAL, Portrait.Scene.OFFICE))
	refresh()


## The approval card is the screen stack's child, under its scenes; a card shown alone
## (a test) has no stack and no approval card.
func _setup_card() -> void:
	var stack = get_tree().get_first_node_in_group(ScreenStack.GROUP) if is_inside_tree() else null
	if stack == null:
		return
	if card == null:
		card = ApprovalCard.new()
		stack.add_child(card)
		stack.move_child(card, 0)
		stack.watch(ScreenStack.INBOX, card, card.close)
	card.setup(_state, _open, self, approval_button)


## Swaps the bust slot in place, keeping its position in the row. The one-frame
## case this avoids is real: setup() runs before the first draw in tests, but in
## a loaded game both children would size the row for a frame.
func _set_bust(control: Control) -> void:
	if control == _bust:
		return
	var parent := _bust.get_parent()
	parent.add_child(control)
	parent.move_child(control, _bust.get_index())
	parent.remove_child(_bust)
	_bust.queue_free()
	_bust = control


func refresh() -> void:
	if _state == null:
		return
	var ns = _state.player()
	var shown := PollNoise.displayed(
		PollNoise.poll_id(_state.year, _state.month), PollingPanel.HEADLINE_KEY, ns.overall_approval_pct
	)
	_approval_label.text = "%.0f%%" % shown
	_emotion = _emotion_for(shown)
	_mood_icon.emotion = _emotion
	if card != null:
		card.refresh()


## The mood band for an approval figure -- the icon beside the number, since
## V5.1-0c; the face itself no longer changes (the author's "sometimes the
## president portrait changes"). Bands either side of 50 so a government hovering
## at the neutral point does not flicker between two icons on poll noise alone.
## STERN has no approval slot: it is the dismissal/clash face, held for later
## content rather than shaved off the neutral band.
func _emotion_for(approval: float) -> int:
	if approval >= 55.0:
		return Portrait.Emotion.PLEASED
	if approval >= 45.0:
		return Portrait.Emotion.NEUTRAL
	if approval >= 35.0:
		return Portrait.Emotion.WORRIED
	return Portrait.Emotion.WEARY
