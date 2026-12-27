@tool
class_name QuillSettingsManager

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")

# Setting path -> the property that mirrors it. The order is the order they're first written in.
const GENERAL_PROPERTIES: Dictionary[StringName, StringName] = {
	Constants.OUTLINE_POSITION_RIGHT: &"is_outline_right",
	Constants.HIDE_PRIVATE_MEMBERS: &"hide_private_members",
	Constants.SCRIPT_LIST_VISIBLE: &"is_script_list_visible",
	Constants.AUTO_NAVIGATE_IN_FS: &"is_auto_navigate_in_fs",
	Constants.AUTO_CLOSE_SCRIPTS: &"is_auto_close_scripts",
	Constants.MINIMALISM: &"is_minimalism",
	Constants.SCRIPT_TABS_VISIBLE: &"is_script_tabs_visible",
	Constants.HIDE_OUTLINE_PANEL: &"is_outline_hidden",
	Constants.SHOW_BREADCRUMBS: &"show_breadcrumbs",
	Constants.OUTLINE_FOLLOW_CURSOR: &"is_outline_follow_cursor",
	Constants.SCAN_ADDONS: &"scan_addons",
	Constants.FADE_ON_SCRIPT_SWITCH: &"fade_on_script_switch",
	Constants.SHOW_TODOS: &"show_todos",
	Constants.SHOW_SCENE_USAGES: &"show_scene_usages",
	Constants.SESSION_PER_BRANCH: &"session_per_branch",
	Constants.SESSION_CLOSE_OTHERS: &"session_close_others",
	Constants.ZEN_FULLSCREEN: &"zen_fullscreen",
	Constants.STICKY_SCROLL: &"sticky_scroll",
	Constants.GIT_MARKERS: &"git_markers",
	Constants.RENAME_ENABLED: &"rename_enabled",
	Constants.PEEK_ENABLED: &"peek_enabled",
	Constants.LAST_EDIT_ENABLED: &"last_edit_enabled",
	Constants.DRAG_TO_SPLIT: &"drag_to_split",
	Constants.REOPEN_SPLIT: &"reopen_split",
	Constants.USAGES_PREVIEW: &"usages_preview",
	Constants.QUICK_PREFIXES: &"quick_prefixes",
	Constants.QUICK_UNDERLINES: &"quick_underlines",
}
const CATEGORY_PROPERTIES: Dictionary[StringName, StringName] = {
	Constants.SHOW_FUNCS: &"show_funcs",
	Constants.SHOW_SIGNALS: &"show_signals",
	Constants.SHOW_CONSTANTS: &"show_constants",
	Constants.SHOW_EXPORTED: &"show_exported",
	Constants.SHOW_PROPERTIES: &"show_properties",
	Constants.SHOW_CLASSES: &"show_classes",
	Constants.SHOW_ENGINE_FUNCS: &"show_engine_funcs",
}

# Defaults are in Constants.SETTING_DEFAULTS.
var is_outline_right: bool
var is_script_list_visible: bool
var hide_private_members: bool
var is_auto_navigate_in_fs: bool
var is_auto_close_scripts: bool
var is_minimalism: bool
var is_script_tabs_visible: bool
var is_outline_hidden: bool
var show_breadcrumbs: bool
var is_outline_follow_cursor: bool
var scan_addons: bool
var fade_on_script_switch: bool
var show_todos: bool
var show_scene_usages: bool
var sticky_scroll: bool
var git_markers: bool
var rename_enabled: bool
var peek_enabled: bool
var last_edit_enabled: bool
var drag_to_split: bool
var reopen_split: bool
var usages_preview: bool
var quick_prefixes: bool
var quick_underlines: bool
var session_per_branch: bool
var session_close_others: bool
var zen_fullscreen: bool
var outline_order: PackedStringArray

var suppress_settings_sync: bool = false

var show_funcs: bool
var show_signals: bool
var show_constants: bool
var show_exported: bool
var show_properties: bool
var show_classes: bool
var show_engine_funcs: bool
var collapsed_categories: PackedStringArray
var bookmarks: Array

func _init() -> void:
	for properties: Dictionary in [GENERAL_PROPERTIES, CATEGORY_PROPERTIES]:
		for setting: StringName in properties:
			set(properties[setting], Constants.SETTING_DEFAULTS[setting])

func init_settings():
	_read_all()

func init_outline_order():
	var editor_settings: EditorSettings = get_editor_settings()
	if editor_settings.has_setting(Constants.OUTLINE_ORDER):
		outline_order = editor_settings.get_setting(Constants.OUTLINE_ORDER)
	else:
		outline_order = Constants.DEFAULT_OUTLINE_ORDER.duplicate()
		editor_settings.set_setting(Constants.OUTLINE_ORDER, outline_order)


func sync_settings(changed_settings: PackedStringArray):
	if suppress_settings_sync:
		return

	for setting: String in changed_settings:
		var path: StringName = StringName(setting)
		if path == Constants.OUTLINE_COLLAPSED:
			collapsed_categories = load_collapsed_categories()
		elif path == Constants.OUTLINE_ORDER:
			init_outline_order()
		elif GENERAL_PROPERTIES.has(path):
			_read(path, GENERAL_PROPERTIES[path])
		elif CATEGORY_PROPERTIES.has(path):
			_read(path, CATEGORY_PROPERTIES[path])

func sync_settings_all():
	if not suppress_settings_sync:
		_read_all()

func _read_all() -> void:
	for setting: StringName in GENERAL_PROPERTIES:
		_read(setting, GENERAL_PROPERTIES[setting])
	init_outline_order()
	collapsed_categories = load_collapsed_categories()
	bookmarks = load_bookmarks()
	for setting: StringName in CATEGORY_PROPERTIES:
		_read(setting, CATEGORY_PROPERTIES[setting])

func _read(setting: StringName, property: StringName) -> void:
	set(property, get_setting(setting, get(property)))

# Also writes the default the first time, so the setting shows up in Editor Settings.
func get_setting(property: StringName, alt: bool) -> bool:
	var editor_settings: EditorSettings = get_editor_settings()
	if editor_settings.has_setting(property):
		return editor_settings.get_setting(property)
	else:
		editor_settings.set_setting(property, alt)
		return alt

func set_setting(property: StringName, value: bool):
	var editor_settings: EditorSettings = get_editor_settings()
	# Our own write would come straight back through settings_changed, so mute that.
	suppress_settings_sync = true
	editor_settings.set_setting(property, value)
	suppress_settings_sync = false

func get_editor_settings() -> EditorSettings:
	return EditorInterface.get_editor_settings()

func load_collapsed_categories() -> PackedStringArray:
	var editor_settings: EditorSettings = get_editor_settings()
	if editor_settings.has_setting(Constants.OUTLINE_COLLAPSED):
		return editor_settings.get_setting(Constants.OUTLINE_COLLAPSED)
	else:
		var default_collapsed: PackedStringArray = Constants.ALL_CATEGORIES.duplicate()
		editor_settings.set_setting(Constants.OUTLINE_COLLAPSED, default_collapsed)
		return default_collapsed

func set_category_collapsed(category_name: String, collapsed: bool):
	if collapsed:
		if not collapsed_categories.has(category_name):
			collapsed_categories.append(category_name)
	else:
		var idx: int = collapsed_categories.find(category_name)
		if idx != -1:
			collapsed_categories.remove_at(idx)

	_persist_collapsed_categories()

func set_all_categories_collapsed(collapsed: bool):
	collapsed_categories = Constants.ALL_CATEGORIES.duplicate() if collapsed else PackedStringArray()
	_persist_collapsed_categories()

func _persist_collapsed_categories():
	suppress_settings_sync = true
	get_editor_settings().set_setting(Constants.OUTLINE_COLLAPSED, collapsed_categories)
	suppress_settings_sync = false

## Bookmarks are per project. Older versions kept one list for every project in the editor
## settings; the first run here copies the entries whose file exists in this project. That old list
## is left alone, for the other projects to take theirs from.
func load_bookmarks() -> Array:
	var editor_settings: EditorSettings = get_editor_settings()
	var stored: Variant = editor_settings.get_project_metadata(Constants.PROJECT_METADATA_SECTION, Constants.BOOKMARKS_KEY, false)
	if stored is Array:
		return stored.duplicate(true)
	var migrated: Array = []
	if editor_settings.has_setting(Constants.OUTLINE_BOOKMARKS):
		for bookmark: Variant in editor_settings.get_setting(Constants.OUTLINE_BOOKMARKS):
			if not bookmark is Dictionary:
				continue
			var file: String = String(bookmark.get("script_path", "")).get_slice(Constants.SUB_RESOURCE_MARKER, 0)
			if FileAccess.file_exists(file):
				migrated.append(bookmark.duplicate(true))
	editor_settings.set_project_metadata(Constants.PROJECT_METADATA_SECTION, Constants.BOOKMARKS_KEY, migrated.duplicate(true))
	return migrated

## A file or folder (ending in "/") was renamed or moved.
func rename_path(old_path: String, new_path: String) -> void:
	for bookmark: Dictionary in bookmarks:
		bookmark[&"script_path"] = UiUtils.moved_path(bookmark[&"script_path"], old_path, new_path)
	_persist_bookmarks()

func add_bookmark(script_path: String, name: String, type: StringName, modifier: StringName) -> void:
	if is_bookmarked(script_path, name):
		return
	bookmarks.append({
		&"script_path": script_path,
		&"name": name,
		&"type": type,
		&"modifier": modifier
	})
	_persist_bookmarks()

func remove_bookmark(script_path: String, name: String) -> void:
	var idx: int = find_bookmark(script_path, name)
	if idx != -1:
		bookmarks.remove_at(idx)
		_persist_bookmarks()

func is_bookmarked(script_path: String, name: String) -> bool:
	return find_bookmark(script_path, name) != -1

func find_bookmark(script_path: String, name: String) -> int:
	for i: int in bookmarks.size():
		if bookmarks[i]["script_path"] == script_path and bookmarks[i]["name"] == name:
			return i
	return -1

func set_bookmark_label(script_path: String, name: String, label: String) -> void:
	var idx: int = find_bookmark(script_path, name)
	if idx == -1:
		return
	if label.strip_edges().is_empty():
		bookmarks[idx].erase(&"label")
	else:
		bookmarks[idx][&"label"] = label.strip_edges()
	_persist_bookmarks()

func move_bookmark(script_path: String, name: String, offset: int) -> void:
	var idx: int = find_bookmark(script_path, name)
	var new_idx: int = idx + offset
	if idx == -1 or new_idx < 0 or new_idx >= bookmarks.size():
		return
	var bookmark: Variant = bookmarks[idx]
	bookmarks.remove_at(idx)
	bookmarks.insert(new_idx, bookmark)
	_persist_bookmarks()

func clear_all_bookmarks() -> void:
	bookmarks.clear()
	_persist_bookmarks()

func _persist_bookmarks() -> void:
	suppress_settings_sync = true
	get_editor_settings().set_project_metadata(Constants.PROJECT_METADATA_SECTION, Constants.BOOKMARKS_KEY, bookmarks.duplicate(true))
	suppress_settings_sync = false

func is_sorted() -> bool:
	return get_editor_settings().get_setting(Constants.GODOT_SORT_OUTLINE)
