@tool
extends EditorPlugin

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")
const QuillSettingsManager = preload("uid://cuc2uwqgbhjmi")
const TabManager = preload("uid://rcrd4dy7nevv")
const OutlineManager = preload("uid://p1uc0k4gy6jr")
const IconManager = preload("uid://dqgi3yvglh3w4")
const IndentGuidelinesManager = preload("res://addons/quill-ide/plugs/indent_guidelines.gd")
const BreadcrumbBar = preload("res://addons/quill-ide/plugs/breadcrumbs.gd")
const NavigationHistory = preload("res://addons/quill-ide/plugs/history.gd")
const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const SymbolParser = preload("res://addons/quill-ide/plugs/symbol_parser.gd")
const UsagesPopup = preload("res://addons/quill-ide/plugs/usages_popup.gd")
const SmoothCaretManager = preload("res://addons/quill-ide/plugs/smooth_caret_manager.gd")
const EditorOverlays = preload("res://addons/quill-ide/plugs/editor_overlays.gd")
const PeekPopup = preload("res://addons/quill-ide/plugs/peek_popup.gd")
const RenameDialog = preload("res://addons/quill-ide/plugs/rename_dialog.gd")
const TabExtras = preload("res://addons/quill-ide/plugs/tab_extras.gd")
const SplitView = preload("res://addons/quill-ide/plugs/split_view.gd")
const ZenMode = preload("res://addons/quill-ide/plugs/zen_mode.gd")
const ScriptFade = preload("res://addons/quill-ide/plugs/script_fade.gd")

const QUICK_OPEN_SCENE: PackedScene = preload("res://addons/quill-ide/plugs/quick_open.tscn")
var settings_manager: QuillSettingsManager
var tab_manager: TabManager
var outline_manager: OutlineManager
var icon_manager: IconManager
var indent_guidelines_manager: IndentGuidelinesManager
var breadcrumb_bar: BreadcrumbBar
var navigation_history: NavigationHistory
var history_back_btn: Button
var history_forward_btn: Button
var usages_popup: UsagesPopup
var smooth_caret_manager: SmoothCaretManager
var editor_overlays: EditorOverlays
var peek_popup: PeekPopup
var rename_dialog: RenameDialog
var tab_extras: TabExtras
var split_view: SplitView
var zen_mode: ZenMode
var script_fade: ScriptFade

# Setting path -> Shortcut.
var shortcuts: Dictionary[StringName, Shortcut] = {}

var quick_open_popup: QuickOpenPopup
var quick_open_tween: Tween

func _enter_tree() -> void:
	_init_shortcuts()

	icon_manager = IconManager.new()
	icon_manager.init_icons()

	settings_manager = QuillSettingsManager.new()
	settings_manager.init_settings()

	indent_guidelines_manager = IndentGuidelinesManager.new()
	indent_guidelines_manager.init()

	smooth_caret_manager = SmoothCaretManager.new()
	smooth_caret_manager.init()

	zen_mode = ZenMode.new()
	zen_mode.init(settings_manager, hide_bottom_panel)

	# Each of these hooks into the editor's own UI. If one can't find what it needs (usually after
	# an engine update moved things around) only that feature is switched off, and we say so once.
	var failed_features: PackedStringArray = []

	tab_manager = TabManager.new()
	if tab_manager.init(settings_manager, icon_manager):
		tab_manager.update_tabs()
	else:
		tab_manager.cleanup()
		tab_manager = null
		failed_features.append("Script tabs")

	# Before the breadcrumbs: this unwraps the tabs if a dead instance left them inside its split,
	# and the breadcrumbs need the tabs back in their normal parent.
	var tab_containers: Array[Node] = EditorInterface.get_script_editor().find_children("*", "TabContainer", true, false)
	if not tab_containers.is_empty():
		split_view = SplitView.new()
		split_view.init(tab_containers[0])
		split_view.set_drag_to_split(settings_manager.drag_to_split)
		script_fade = ScriptFade.new()
		script_fade.init(tab_containers[0], settings_manager)
	else:
		failed_features.append("Split view")

	if tab_manager:
		tab_extras = TabExtras.new()
		tab_extras.init(tab_manager, settings_manager)
		if split_view:
			tab_extras.split_requested.connect(split_view.open)

	outline_manager = OutlineManager.new()
	if not outline_manager.init(settings_manager, icon_manager):
		outline_manager.cleanup()
		outline_manager = null
		failed_features.append("Outline")

	breadcrumb_bar = BreadcrumbBar.new()
	if not breadcrumb_bar.init(settings_manager, icon_manager):
		breadcrumb_bar.free()
		breadcrumb_bar = null
		failed_features.append("Breadcrumbs")

	if tab_manager and outline_manager:
		tab_manager.script_tab_changed.connect(outline_manager._on_active_script_changed)
	if tab_manager and breadcrumb_bar:
		tab_manager.script_tab_changed.connect(breadcrumb_bar._on_active_script_changed)
	if breadcrumb_bar and outline_manager:
		breadcrumb_bar.top_level_symbol_changed.connect(outline_manager.follow_symbol)

	var base_control: Control = EditorInterface.get_base_control()
	var stale_popup: Node = base_control.get_node_or_null(NodePath(Constants.USAGES_POPUP_NAME))
	if stale_popup:
		base_control.remove_child(stale_popup)
		stale_popup.queue_free()
	usages_popup = UsagesPopup.new()
	base_control.add_child(usages_popup)
	if outline_manager:
		outline_manager.find_usages_requested.connect(usages_popup.show_usages)

	editor_overlays = EditorOverlays.new()
	editor_overlays.init(settings_manager)

	for stale_name: String in [Constants.PEEK_POPUP_NAME, Constants.RENAME_DIALOG_NAME]:
		UiUtils.free_named(base_control, stale_name)
	peek_popup = PeekPopup.new()
	base_control.add_child(peek_popup)
	rename_dialog = RenameDialog.new()
	rename_dialog.split_view = split_view
	base_control.add_child(rename_dialog)

	navigation_history = NavigationHistory.new()
	navigation_history.init()
	if not scene_changed.is_connected(_on_scene_changed):
		scene_changed.connect(_on_scene_changed)
	if not resource_saved.is_connected(_on_resource_saved):
		resource_saved.connect(_on_resource_saved)
	if breadcrumb_bar:
		_add_history_buttons()

	var file_system: EditorFileSystem = EditorInterface.get_resource_filesystem()
	if not file_system.filesystem_changed.is_connected(schedule_update):
		file_system.filesystem_changed.connect(schedule_update)

	var dock: FileSystemDock = EditorInterface.get_file_system_dock()
	if not dock.files_moved.is_connected(_on_files_moved):
		dock.files_moved.connect(_on_files_moved)
	if not dock.folder_moved.is_connected(_on_folder_moved):
		dock.folder_moved.connect(_on_folder_moved)

	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	if not editor_settings.settings_changed.is_connected(_on_settings_changed):
		editor_settings.settings_changed.connect(_on_settings_changed)

	if not failed_features.is_empty():
		ProjectFiles.toast("Quill IDE couldn't find parts of the script editor it needs, so these are turned off: %s. Everything else works. (Usually caused by a Godot update; restarting the editor can also help.)" % ", ".join(failed_features))

func _exit_tree() -> void:
	if zen_mode:
		zen_mode.cleanup()
		zen_mode = null

	var file_system: EditorFileSystem = EditorInterface.get_resource_filesystem()
	if file_system and file_system.filesystem_changed.is_connected(schedule_update):
		file_system.filesystem_changed.disconnect(schedule_update)

	var dock: FileSystemDock = EditorInterface.get_file_system_dock()
	if dock and dock.files_moved.is_connected(_on_files_moved):
		dock.files_moved.disconnect(_on_files_moved)
	if dock and dock.folder_moved.is_connected(_on_folder_moved):
		dock.folder_moved.disconnect(_on_folder_moved)

	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	if editor_settings and editor_settings.settings_changed.is_connected(_on_settings_changed):
		editor_settings.settings_changed.disconnect(_on_settings_changed)

	if indent_guidelines_manager:
		indent_guidelines_manager.cleanup()
		indent_guidelines_manager = null
	if editor_overlays:
		editor_overlays.cleanup()
		editor_overlays = null
	UiUtils.free_node(peek_popup)
	UiUtils.free_node(rename_dialog)
	peek_popup = null
	rename_dialog = null
	if smooth_caret_manager:
		smooth_caret_manager.cleanup()
		smooth_caret_manager = null

	if scene_changed.is_connected(_on_scene_changed):
		scene_changed.disconnect(_on_scene_changed)
	if resource_saved.is_connected(_on_resource_saved):
		resource_saved.disconnect(_on_resource_saved)
	# Saves unsaved pane edits and puts the tabs back in their own parent.
	if split_view:
		split_view.cleanup()
		split_view = null
	if tab_extras:
		tab_extras.cleanup()
		tab_extras = null
	if navigation_history:
		navigation_history.cleanup()
		navigation_history = null
	if breadcrumb_bar:
		breadcrumb_bar.cleanup()
		breadcrumb_bar = null
	if outline_manager:
		outline_manager.cleanup()
		outline_manager = null
	if script_fade:
		script_fade.cleanup()
		script_fade = null
	if tab_manager:
		tab_manager.cleanup()
		tab_manager = null
	if is_instance_valid(quick_open_popup):
		quick_open_popup.free()
	quick_open_popup = null
	if is_instance_valid(usages_popup):
		usages_popup.queue_free()
	usages_popup = null

# Godot calls these for Save All, Run and quitting, so the split pane is saved with everything else.
func _save_external_data() -> void:
	if split_view:
		split_view.save()

func _get_unsaved_status(for_scene: String) -> String:
	if for_scene.is_empty() and split_view:
		return split_view.unsaved_status()
	return ""

func _disable_plugin() -> void:
	if split_view:
		split_view.save()

# Pins, groups, sessions and bookmarks are kept by path, so they follow renames and moves.
func _on_files_moved(old_path: String, new_path: String) -> void:
	if settings_manager:
		settings_manager.rename_path(old_path, new_path)
	if tab_extras:
		tab_extras.rename_path(old_path, new_path)
	schedule_update()

func _on_folder_moved(old_folder: String, new_folder: String) -> void:
	_on_files_moved(old_folder.trim_suffix("/") + "/", new_folder.trim_suffix("/") + "/")

func _process(delta: float) -> void:
	update_editor()
	set_process(false)

## Whether the event is the one bound to this shortcut setting.
func matches(setting: StringName, event: InputEvent) -> bool:
	var shortcut: Shortcut = shortcuts.get(setting)
	return shortcut != null and shortcut.matches_event(event)

func _shortcut_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return

	# Quick open is a double tap (Shift by default): the first press starts a short timer,
	# and a second press while it's still running opens the popup.
	if matches(Constants.OPEN_QUICK_SEARCH_POPUP, event):
		if quick_open_tween != null and quick_open_tween.is_running():
			get_viewport().set_input_as_handled()
			quick_open_tween.kill()
			quick_open_tween = create_tween()
			quick_open_tween.tween_interval(Constants.QUICK_OPEN_DELAY_SECONDS)
			quick_open_tween.tween_callback(open_quick_search_popup)
		else:
			quick_open_tween = create_tween()
			quick_open_tween.tween_interval(Constants.DOUBLE_TAP_SECONDS)
		quick_open_tween.tween_callback(func(): quick_open_tween = null)
	elif matches(Constants.OPEN_QUICK_SEARCH_POPUP_SCENES, event):
		get_viewport().set_input_as_handled()
		open_quick_search_popup(QuickOpenPopup.Category.SCENES)
	elif matches(Constants.OPEN_QUICK_SEARCH_POPUP_GDSCRIPTS, event):
		get_viewport().set_input_as_handled()
		open_quick_search_popup(QuickOpenPopup.Category.GDSCRIPTS)
	elif matches(Constants.OPEN_QUICK_SEARCH_POPUP_RESOURCES, event):
		get_viewport().set_input_as_handled()
		open_quick_search_popup(QuickOpenPopup.Category.RESOURCES)

func _input(event: InputEvent) -> void:
	# Any other key in between cancels the double tap.
	if (event is InputEventKey):
		if shortcuts.get(Constants.OPEN_QUICK_SEARCH_POPUP) and not matches(Constants.OPEN_QUICK_SEARCH_POPUP, event):
			if (quick_open_tween != null):
				quick_open_tween.kill()
				quick_open_tween = null

	_handle_navigation_input(event)

# This lives in _input so we see these before Godot's own script history does.
# It uses the same keys and mouse buttons, and otherwise both would fire.
func _handle_navigation_input(event: InputEvent) -> void:
	if (!event.is_pressed() || event.is_echo()):
		return
	if (!EditorInterface.get_script_editor().is_visible_in_tree()):
		return

	var handled: bool = true
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_XBUTTON1) or matches(Constants.HISTORY_BACK, event):
		if navigation_history: navigation_history.go_back()
	elif (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_XBUTTON2) or matches(Constants.HISTORY_FORWARD, event):
		if navigation_history: navigation_history.go_forward()
	elif matches(Constants.TOGGLE_BOOKMARK, event):
		_toggle_bookmark_at_caret()
	elif matches(Constants.NEXT_BOOKMARK, event):
		if outline_manager: outline_manager.goto_next_bookmark(1)
	elif matches(Constants.PREVIOUS_BOOKMARK, event):
		if outline_manager: outline_manager.goto_next_bookmark(-1)
	elif matches(Constants.FIND_USAGES, event):
		_find_usages_at_caret()
	elif matches(Constants.TOGGLE_PIN, event):
		if tab_extras: tab_extras.toggle_pin_current()
	elif matches(Constants.TOGGLE_SPLIT, event):
		if split_view: split_view.toggle()
	elif matches(Constants.LAST_EDIT, event) and settings_manager.last_edit_enabled:
		if editor_overlays: editor_overlays.go_to_last_edit()
	elif matches(Constants.PEEK_DEFINITION, event) and settings_manager.peek_enabled:
		_peek_or_rename(false)
	elif matches(Constants.RENAME_SYMBOL, event) and settings_manager.rename_enabled:
		_peek_or_rename(true)
	elif matches(Constants.TOGGLE_ZEN, event):
		if zen_mode: zen_mode.toggle()
	else:
		handled = false

	if handled:
		get_viewport().set_input_as_handled()

func _toggle_bookmark_at_caret() -> void:
	if not outline_manager or not breadcrumb_bar:
		return
	var symbol: Dictionary = breadcrumb_bar.get_top_level_symbol()
	if symbol.is_empty():
		return

	# Bookmarks find their line again by the outline's type/modifier, so convert to that.
	var type: StringName = symbol[&"kind"]
	var modifier: StringName = &""
	if type == SymbolParser.KIND_VAR and symbol[&"exported"]:
		modifier = &"@export"
	elif type == SymbolParser.KIND_ENUM:
		type = &"const"
		modifier = &"enum"
	outline_manager.toggle_bookmark(symbol[&"name"], type, modifier)

# Usages of the word under the caret. If it's declared in this script we know whether it's a
# signal or a function, which narrows down the scene connections we look at.
func _find_usages_at_caret() -> void:
	if not is_instance_valid(usages_popup):
		return
	var code_edit: CodeEdit = UiUtils.current_code_edit()
	if not code_edit:
		return
	var word: String = code_edit.get_word_under_caret()
	if word.is_empty() or not word.is_valid_identifier():
		return

	var kind: StringName = &""
	for symbol: Dictionary in SymbolParser.parse(code_edit.text.split("\n"), code_edit.indent_size):
		if symbol[&"name"] == word:
			kind = symbol[&"kind"]
			break
	var script: Script = EditorInterface.get_script_editor().get_current_script()
	usages_popup.show_usages(word, kind, script.resource_path if script else "")

func _peek_or_rename(rename: bool) -> void:
	var code_edit: CodeEdit = UiUtils.current_code_edit()
	var script: Script = EditorInterface.get_script_editor().get_current_script()
	if not code_edit or not script:
		return
	if rename:
		rename_dialog.start(code_edit, script.resource_path)
	else:
		peek_popup.peek(code_edit, script.resource_path)

func _add_history_buttons() -> void:
	var editor_theme: Theme = EditorInterface.get_editor_theme()

	history_back_btn = Button.new()
	history_back_btn.flat = true
	history_back_btn.focus_mode = Control.FOCUS_NONE
	history_back_btn.icon = editor_theme.get_icon(&"Back", &"EditorIcons")
	history_back_btn.tooltip_text = "Go Back"
	history_back_btn.pressed.connect(navigation_history.go_back)
	breadcrumb_bar.add_leading_control(history_back_btn)

	history_forward_btn = Button.new()
	history_forward_btn.flat = true
	history_forward_btn.focus_mode = Control.FOCUS_NONE
	history_forward_btn.icon = editor_theme.get_icon(&"Forward", &"EditorIcons")
	history_forward_btn.tooltip_text = "Go Forward"
	history_forward_btn.pressed.connect(navigation_history.go_forward)
	breadcrumb_bar.add_leading_control(history_forward_btn)

	navigation_history.changed.connect(_update_history_buttons)
	_update_history_buttons()

func _update_history_buttons() -> void:
	if not navigation_history or not is_instance_valid(history_back_btn):
		return
	history_back_btn.disabled = not navigation_history.can_go_back()
	history_forward_btn.disabled = not navigation_history.can_go_forward()

# The script editor has no "script saved" signal of its own; every save goes through here.
func _on_resource_saved(resource: Resource) -> void:
	if not resource is Script:
		return
	if tab_manager:
		tab_manager.on_script_saved(resource)
	if outline_manager:
		outline_manager.on_script_saved(resource)
	if editor_overlays:
		editor_overlays.refresh_markers.call_deferred()

func _on_scene_changed(scene_root: Node) -> void:
	if navigation_history and scene_root and not scene_root.scene_file_path.is_empty():
		navigation_history.record_recent_file(scene_root.scene_file_path)
	# Signal connections shown in the outline come from the open scene.
	if outline_manager:
		outline_manager.update_outline()

func _get_window_layout(configuration: ConfigFile) -> void:
	if outline_manager and outline_manager.outline_width > 0:
		configuration.set_value(Constants.LAYOUT_SECTION, Constants.LAYOUT_OUTLINE_WIDTH_KEY, outline_manager.outline_width)

# Godot restores its own split offset around here, and that one assumes the outline is on
# the left. So put ours back right after it.
func _set_window_layout(configuration: ConfigFile) -> void:
	# Called once Godot has restored its own tabs, which the split view needs.
	if split_view:
		split_view.restore.call_deferred(settings_manager.reopen_split)
	if not outline_manager:
		return
	var width: int = configuration.get_value(Constants.LAYOUT_SECTION, Constants.LAYOUT_OUTLINE_WIDTH_KEY, 0)
	if width > 0:
		outline_manager.outline_width = width
	outline_manager.update_outline_position.call_deferred()

func schedule_update() -> void:
	set_process(true)

func update_editor() -> void:
	# A branch checkout shows up as a filesystem change.
	if tab_extras:
		tab_extras.check_branch()
	# Picks up the split pane's file being changed by something else.
	if split_view:
		split_view.on_filesystem_changed()
	if tab_manager:
		tab_manager.update_editor()
	if outline_manager:
		outline_manager.update_editor()

func _on_settings_changed() -> void:
	var changed_settings: PackedStringArray = EditorInterface.get_editor_settings().get_changed_settings()

	if settings_manager:
		settings_manager.sync_settings(changed_settings)
	if icon_manager:
		icon_manager.handle_settings_change(changed_settings)
	if indent_guidelines_manager:
		indent_guidelines_manager.handle_settings_change(changed_settings)
	if smooth_caret_manager:
		smooth_caret_manager.handle_settings_change(changed_settings)
	if tab_manager and settings_manager:
		tab_manager.handle_settings_change(changed_settings, settings_manager)
	if breadcrumb_bar:
		breadcrumb_bar.handle_settings_change()
	if split_view:
		split_view.handle_settings_change()
		split_view.set_drag_to_split(settings_manager.drag_to_split)

	if editor_overlays:
		editor_overlays.handle_settings_change()

	_sync_shortcuts(changed_settings)

func _init_shortcuts() -> void:
	_replace_old_defaults()
	for setting: StringName in Constants.SHORTCUT_DEFAULTS:
		shortcuts[setting] = _ensure_shortcut(setting, Constants.SHORTCUT_DEFAULTS[setting])

# Drops stored shortcuts that are still an old default, so _ensure_shortcut writes the new one.
# Once only: after this, someone may choose an old key on purpose.
func _replace_old_defaults() -> void:
	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	if editor_settings.has_setting(Constants.SHORTCUT_VERSION) and editor_settings.get_setting(Constants.SHORTCUT_VERSION) >= Constants.SHORTCUT_CURRENT_VERSION:
		return
	for setting: StringName in Constants.OLD_SHORTCUT_DEFAULTS:
		if not editor_settings.has_setting(setting):
			continue
		var shortcut: Shortcut = editor_settings.get_setting(setting)
		if not shortcut or shortcut.events.size() != 1 or not shortcut.events[0] is InputEventKey:
			continue
		for keys: Dictionary in Constants.OLD_SHORTCUT_DEFAULTS[setting]:
			if _is_keys(shortcut.events[0], keys):
				editor_settings.erase(setting)
				break
	editor_settings.set_setting(Constants.SHORTCUT_VERSION, Constants.SHORTCUT_CURRENT_VERSION)

func _is_keys(event: InputEventKey, keys: Dictionary) -> bool:
	var command: bool = event.command_or_control_autoremap or event.ctrl_pressed or event.meta_pressed
	return event.keycode == keys[&"key"] and event.alt_pressed == keys.get(&"alt", false) \
		and event.shift_pressed == keys.get(&"shift", false) and command == keys.get(&"cmd", false)

# Gets the shortcut from editor settings, adding it with its default if it's not there yet.
func _ensure_shortcut(setting: StringName, keys: Dictionary) -> Shortcut:
	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	if not editor_settings.has_setting(setting):
		var event: InputEventKey = InputEventKey.new()
		event.device = -1
		event.keycode = keys[&"key"]
		event.alt_pressed = keys.get(&"alt", false)
		event.shift_pressed = keys.get(&"shift", false)
		event.command_or_control_autoremap = keys.get(&"cmd", false)
		# Setting ctrl_pressed is an error while autoremap is on.
		if keys.get(&"ctrl", false):
			event.ctrl_pressed = true

		var shortcut: Shortcut = Shortcut.new()
		shortcut.events = [event]
		editor_settings.set_setting(setting, shortcut)
	return editor_settings.get_setting(setting)

func _sync_shortcuts(changed_settings: PackedStringArray) -> void:
	for setting: String in changed_settings:
		if shortcuts.has(StringName(setting)):
			shortcuts[StringName(setting)] = EditorInterface.get_editor_settings().get_setting(setting)


func open_quick_search_popup(category: QuickOpenPopup.Category = QuickOpenPopup.Category.ALL) -> void:
	if (quick_open_popup != null && quick_open_popup.visible):
		quick_open_popup.set_category(category)
		return

	var pref_size: Vector2
	if (quick_open_popup == null):
		quick_open_popup = QUICK_OPEN_SCENE.instantiate()
		quick_open_popup.plugin = self
		quick_open_popup.set_unparent_when_invisible(true)
		pref_size = Constants.QUICK_OPEN_SIZE * EditorInterface.get_editor_scale()
	else:
		pref_size = quick_open_popup.size
		var parent: Node = quick_open_popup.get_parent()
		if (parent != null):
			parent.remove_child(quick_open_popup)

	var center_rect: Rect2i = get_center_editor_rect(pref_size)
	quick_open_popup.popup_exclusive_on_parent(EditorInterface.get_script_editor(), center_rect)
	quick_open_popup.position = center_rect.position
	quick_open_popup.set_category(category)

func get_center_editor_rect(pref_size: Vector2) -> Rect2i:
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	var position: Vector2 = script_editor.global_position + script_editor.size / 2 - pref_size / 2
	return Rect2i(position, pref_size)
