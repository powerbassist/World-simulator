extends RefCounted

## A how-to a player is told once, the first time the gesture is theirs, and never again.
## The author, 2026-12-15: sentences that explain a screen are not static text; a
## how-to appears at first use and goes at the first gesture.
##
## One key per hint, kept in the settings file beside the text size and the language,
## never in a save: a profile that has been told is told for good, whatever game it plays.
## glossary_hint.gd keeps its own single flag and its session rule; this one is for the
## small notes that vanish as soon as the gesture is made.

const SettingsPanel = preload("res://src/ui/settings_panel.gd")

const SECTION := "hints"  # i18n: ok a config section

## The settings file the flags live in. A test points it at a private file.
static var config_path := SettingsPanel.CONFIG_PATH


## True once the gesture the hint teaches has been made on this profile.
static func seen(key: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(config_path)  # an absent file is a profile that has seen nothing
	return bool(cfg.get_value(SECTION, key, false))


## The gesture was made: the hint is gone for good.
static func mark(key: String) -> void:
	if seen(key):
		return
	var cfg := ConfigFile.new()
	cfg.load(config_path)
	cfg.set_value(SECTION, key, true)
	cfg.save(config_path)
