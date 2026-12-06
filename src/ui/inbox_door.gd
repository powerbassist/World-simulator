extends RefCounted

## A decision answered in its file only (the author's pick B, 2026-12-05): the row's answers stay for the page
## (inbox_files.gd), the card says what silence does and opens it. Out of inbox.gd, at its size limit.

const UiTheme = preload("res://src/ui/ui_theme.gd")
const ActsOn = preload("res://src/ui/acts_on.gd")
const Strings = preload("res://src/ui/strings.gd")


static func build(column: Control, first: Dictionary, open_file: Callable) -> void:
	var silence := Label.new()
	silence.text = String(first["behind_open"])  # i18n: row-ok routed by the pusher
	silence.theme_type_variation = UiTheme.CAPTION
	silence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	silence.visible = silence.text != ""
	column.add_child(silence)
	var open := Button.new()
	open.text = Strings.t("Open")
	open.theme_type_variation = UiTheme.SUBROW_BUTTON
	open.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ActsOn.tag(open, [first["acts_on"]])
	open.pressed.connect(open_file)
	column.add_child(open)
