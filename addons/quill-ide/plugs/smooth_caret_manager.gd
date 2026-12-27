@tool
extends RefCounted

## Puts a smooth caret overlay on each script editor as it's opened, and keeps them in step with
## the Quill/SmoothCaret settings.

const SmoothCaret = preload("res://addons/quill-ide/plugs/smooth_caret.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")

var enabled: bool = Constants.DEFAULT_CARET_ENABLED
var config: Dictionary = {
	&"mode": Constants.DEFAULT_CARET_MODE,
	&"motion": Constants.DEFAULT_CARET_MOTION,
	&"duration": Constants.DEFAULT_CARET_DURATION,
	&"speed": Constants.DEFAULT_CARET_SPEED,
	# Moves caused by typing/deleting.
	&"typing_duration": Constants.DEFAULT_CARET_TYPING_DURATION,
	&"blink_style": Constants.DEFAULT_CARET_BLINK,
	&"smooth_scroll": Constants.DEFAULT_CARET_SMOOTH_SCROLL,
}
var overlays: Array[SmoothCaret] = []

func init():
	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	_migrate(editor_settings)
	_register(editor_settings, Constants.CARET_ENABLED, enabled, TYPE_BOOL, PROPERTY_HINT_NONE, "")
	_register(editor_settings, Constants.CARET_MODE, config[&"mode"], TYPE_INT, PROPERTY_HINT_ENUM, "Off, Always, Only when moving (not while typing)")
	_register(editor_settings, Constants.CARET_MOTION, config[&"motion"], TYPE_INT, PROPERTY_HINT_ENUM, "Ease out, Glide (fixed time), Trail, Smooth (VS Code)")
	_register(editor_settings, Constants.CARET_DURATION_MS, roundi(config[&"duration"] * 1000.0), TYPE_INT, PROPERTY_HINT_RANGE, "30,400,10,suffix:ms")
	_register(editor_settings, Constants.CARET_SPEED, config[&"speed"], TYPE_FLOAT, PROPERTY_HINT_RANGE, "5,60,1")
	_register(editor_settings, Constants.CARET_TYPING_DURATION_MS, roundi(config[&"typing_duration"] * 1000.0), TYPE_INT, PROPERTY_HINT_RANGE, "0,150,5,suffix:ms")
	_register(editor_settings, Constants.CARET_BLINK_STYLE, config[&"blink_style"], TYPE_INT, PROPERTY_HINT_ENUM, "Solid, Fade")
	_register(editor_settings, Constants.CARET_SMOOTH_SCROLL, config[&"smooth_scroll"], TYPE_BOOL, PROPERTY_HINT_NONE, "")
	_read_settings()

	# Not editor_script_changed: Godot emits it before the new editor is current (so restored tabs
	# were skipped), and not at all for text files. Watching for the editors themselves covers both.
	var tree: SceneTree = EditorInterface.get_base_control().get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	_attach_all()

# Safe to call more than once.
func cleanup():
	var tree: SceneTree = EditorInterface.get_base_control().get_tree()
	if tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)
	_detach_all()

func handle_settings_change(changed_settings: PackedStringArray):
	for setting: String in changed_settings:
		if setting.begins_with(Constants.GODOT_CODE_THEME_ROOT):
			_refresh_colors.call_deferred()
			break

	var ours: bool = false
	for setting: String in changed_settings:
		if setting.begins_with(Constants.CARET_ROOT):
			ours = true
			break
	if not ours:
		return
	_read_settings()

	if not _is_active():
		_detach_all()
		return
	_forget_closed()
	for overlay: SmoothCaret in overlays:
		overlay.configure(config)
	_attach_all()

func _is_active() -> bool:
	return enabled and config[&"mode"] != Constants.CaretMode.OFF

func _read_settings():
	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	enabled = editor_settings.get_setting(Constants.CARET_ENABLED)
	config[&"mode"] = editor_settings.get_setting(Constants.CARET_MODE)
	config[&"motion"] = editor_settings.get_setting(Constants.CARET_MOTION)
	config[&"duration"] = editor_settings.get_setting(Constants.CARET_DURATION_MS) / 1000.0
	config[&"speed"] = editor_settings.get_setting(Constants.CARET_SPEED)
	config[&"typing_duration"] = editor_settings.get_setting(Constants.CARET_TYPING_DURATION_MS) / 1000.0
	config[&"blink_style"] = editor_settings.get_setting(Constants.CARET_BLINK_STYLE)
	config[&"smooth_scroll"] = editor_settings.get_setting(Constants.CARET_SMOOTH_SCROLL)

func _on_node_added(node: Node) -> void:
	if node is CodeEdit and EditorInterface.get_script_editor().is_ancestor_of(node):
		# Deferred: the editor is still being built at this point. Passed as an id because it may be
		# closed again before the call arrives.
		_attach_by_id.call_deferred(node.get_instance_id())

func _attach_by_id(id: int) -> void:
	var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
	if code_edit and code_edit.is_inside_tree():
		_attach(code_edit)

func _attach_all() -> void:
	for code_edit: Node in EditorInterface.get_script_editor().find_children("*", "CodeEdit", true, false):
		_attach(code_edit as CodeEdit)

func _attach(code_edit: CodeEdit) -> void:
	if not _is_active():
		return

	var existing: Node = code_edit.get_node_or_null(NodePath(Constants.CARET_NAME))
	if existing and overlays.has(existing):
		return
	if existing:
		# Left behind by an instance that never cleaned up. Its caret colour is unreliable, so the
		# new overlay falls back to the editor setting for it.
		code_edit.remove_child(existing)
		existing.queue_free()

	_forget_closed()
	var overlay: SmoothCaret = SmoothCaret.new()
	overlay.attach(code_edit, config)
	overlays.append(overlay)

# Loop variables here are untyped on purpose: an overlay freed along with its editor would error
# the moment it's assigned to a typed variable, before is_instance_valid could check it.
func _detach_all():
	for overlay: Variant in overlays:
		if is_instance_valid(overlay):
			overlay.detach()
	overlays.clear()

# Deferred by the caller: picking a colour theme rewrites the colours after the signal.
func _refresh_colors() -> void:
	_forget_closed()
	for overlay: SmoothCaret in overlays:
		overlay.refresh_color()

# Overlays die with their editor when a script is closed.
func _forget_closed():
	overlays.assign(overlays.filter(func(overlay: Variant) -> bool: return is_instance_valid(overlay)))

# Settings are stored once written, so new defaults alone would never reach an existing install.
# Only values still equal to the old default are replaced; anything you changed is kept.
func _migrate(editor_settings: EditorSettings) -> void:
	var stored: int = editor_settings.get_setting(Constants.CARET_VERSION) if editor_settings.has_setting(Constants.CARET_VERSION) else 1
	if stored >= Constants.CARET_CURRENT_VERSION:
		return
	for setting: StringName in Constants.CARET_V1_DEFAULTS:
		var change: Array = Constants.CARET_V1_DEFAULTS[setting]
		if editor_settings.has_setting(setting) and editor_settings.get_setting(setting) == change[0]:
			editor_settings.set_setting(setting, change[1])
	editor_settings.set_setting(Constants.CARET_VERSION, Constants.CARET_CURRENT_VERSION)

func _register(editor_settings: EditorSettings, setting: StringName, default_value: Variant, type: int, hint: int, hint_string: String):
	if not editor_settings.has_setting(setting):
		editor_settings.set_setting(setting, default_value)
	editor_settings.set_initial_value(setting, default_value, false)
	editor_settings.add_property_info({ "name": setting, "type": type, "hint": hint, "hint_string": hint_string })
