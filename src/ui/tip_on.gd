extends RefCounted

## A definition that used to be a standing sentence, reachable on hover instead.
## A Label ignores the pointer by default, so a tooltip set on one never shows; this
## is the one place that sets both (the author, 2026-12-15: no static explainers).


static func put(control: Control, text: String) -> Control:
	control.tooltip_text = text  # i18n: row-ok the caller passes shown text
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	return control
