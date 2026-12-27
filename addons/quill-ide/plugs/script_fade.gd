@tool
extends RefCounted

## Fades the new script in when the script editor switches to another one.

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")

var _tabs: TabContainer
var _settings_manager: QuillSettingsManager
var _shown: Control
var _tween: Tween

func init(tabs: TabContainer, settings_manager: QuillSettingsManager) -> void:
	_tabs = tabs
	_settings_manager = settings_manager
	_shown = tabs.get_current_tab_control()
	tabs.tab_changed.connect(_on_tab_changed)

# Safe to call more than once.
func cleanup() -> void:
	_stop()
	if is_instance_valid(_tabs) and _tabs.tab_changed.is_connected(_on_tab_changed):
		_tabs.tab_changed.disconnect(_on_tab_changed)
	_tabs = null

# The TabContainer's signal rather than ScriptEditor.editor_script_changed, which fires before the
# new editor is current and not at all for text files or help pages.
func _on_tab_changed(_index: int) -> void:
	# Deferred: closing a background tab switches to it and back within one call, which must not count.
	_fade_if_switched.call_deferred()

func _fade_if_switched() -> void:
	if not is_instance_valid(_tabs):
		return
	var current: Control = _tabs.get_current_tab_control()
	# The signal also fires when the same editor only moves to another index.
	# is_same, because the last one shown may have been freed since.
	if is_same(current, _shown):
		return
	_stop()
	_shown = current
	if current == null or not _settings_manager.fade_on_script_switch:
		return
	current.modulate.a = 0.0
	_tween = current.create_tween()
	_tween.tween_property(current, ^"modulate:a", 1.0, Constants.SCRIPT_FADE_SECONDS)

# Never leaves an editor half transparent.
func _stop() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	if is_instance_valid(_shown):
		_shown.modulate.a = 1.0
