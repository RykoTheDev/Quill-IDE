@tool
extends PopupPanel
class_name QuickOpenPopup

const SymbolParser = preload("res://addons/quill-ide/plugs/symbol_parser.gd")
const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")

enum Category {
	ALL = 0, SCENES = 1, GDSCRIPTS = 2, RESOURCES = 3
}


@onready var filter_bar: TabBar = %FilterBar
@onready var search_option_btn: OptionButton = %SearchOptionBtn
@onready var filter_txt: LineEdit = %FilterTxt
@onready var files_list: ItemList = %FilesList


var plugin: EditorPlugin

var scenes: Array[FileData]
var scripts: Array[FileData]
var resources: Array[FileData]
var others: Array[FileData]

var all_files: Array[FileData]

var is_rebuild_cache: bool = true

# Built the first time you type @ after the popup opens, so it's fresh but not rebuilt per key.
var symbols: Array[SymbolData] = []
var symbols_dirty: bool = true


func _ready() -> void:
	popup_window = true

	filter_bar.clear_tabs()
	filter_bar.add_tab(&"All")
	filter_bar.add_tab(&"Scenes")
	filter_bar.add_tab(&"Scripts")
	filter_bar.add_tab(&"Resources")
	filter_bar.add_tab(&"Others")
	filter_bar.current_tab = 0
	filter_bar.tab_alignment = TabBar.ALIGNMENT_LEFT

	search_option_btn.clear()
	search_option_btn.add_item(&"Hide Addons", 0)
	search_option_btn.add_item(&"Show Addons", 1)
	search_option_btn.selected = load_show_addons_setting()

	files_list.item_selected.connect(open_file)
	search_option_btn.item_selected.connect(_on_show_addons_changed.unbind(1))
	search_option_btn.item_selected.connect(rebuild_cache_and_ui.unbind(1))
	filter_txt.text_changed.connect(fill_files_list.unbind(1))

	filter_bar.tab_changed.connect(change_fill_files_list.unbind(1))

	about_to_popup.connect(on_show)

	var file_system: EditorFileSystem = EditorInterface.get_resource_filesystem()
	file_system.filesystem_changed.connect(schedule_rebuild)

	filter_txt.gui_input.connect(navigate_in_files_list)
	files_list.draw.connect(draw_match_underlines)

func load_show_addons_setting() -> int:
	if (plugin != null and plugin.has_meta(Constants.SHOW_ADDONS_META)):
		return 1 if plugin.get_meta(Constants.SHOW_ADDONS_META) else 0
	return 0

func _on_show_addons_changed():
	if (plugin != null):
		plugin.set_meta(Constants.SHOW_ADDONS_META, search_option_btn.get_selected_id() == 1)

func _shortcut_input(event: InputEvent) -> void:
	if (!event.is_pressed() || event.is_echo()):
		return

	if (plugin.matches(Constants.TAB_CYCLE_FORWARD, event)):
		get_viewport().set_input_as_handled()

		var new_tab: int = filter_bar.current_tab + 1
		if (new_tab == filter_bar.get_tab_count()):
			new_tab = 0
		filter_bar.current_tab = new_tab
	elif (plugin.matches(Constants.TAB_CYCLE_BACKWARD, event)):
		get_viewport().set_input_as_handled()

		var new_tab: int = filter_bar.current_tab - 1
		if (new_tab == -1):
			new_tab = filter_bar.get_tab_count() - 1
		filter_bar.current_tab = new_tab


func _input(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed and not event.is_echo()):
		if (event.keycode == KEY_ESCAPE):
			var viewport: Viewport = get_viewport()
			hide()
			if (viewport != null):
				viewport.set_input_as_handled()

func navigate_in_files_list(event: InputEvent):
	UiUtils.navigate_on_list(event, files_list, open_file, true)

func set_category(category: Category):
	var old_tab: int = filter_bar.current_tab
	filter_bar.current_tab = category

	if (old_tab == category):
		fill_files_list()

	focus_and_select_first()

func open_file(index: int):
	var metadata: Variant = files_list.get_item_metadata(index)
	if (metadata == null):
		return
	if (metadata is Dictionary):
		open_symbol(metadata)
		return

	var file: String = metadata
	if (plugin != null && plugin.navigation_history != null):
		plugin.navigation_history.record_recent_file(file)

	if (ResourceLoader.exists(file)):
		var res: Resource = load(file)

		if (res is Script):
			EditorInterface.edit_script(res)
			EditorInterface.set_main_screen_editor.call_deferred(&"Script")
		else:
			EditorInterface.edit_resource(res)

		if (res is PackedScene):
			EditorInterface.open_scene_from_path(file)

			var root: Node = EditorInterface.get_edited_scene_root()
			if (root is Node3D):
				EditorInterface.set_main_screen_editor.call_deferred(&"3D")
			else:
				EditorInterface.set_main_screen_editor.call_deferred(&"2D")
	else:
		EditorInterface.select_file(file)

	hide.call_deferred()

func schedule_rebuild():
	is_rebuild_cache = true

func on_show():
	search_option_btn.selected = load_show_addons_setting()
	symbols_dirty = true
	filter_txt.placeholder_text = "Search files   %s symbols" % Constants.SYMBOL_PREFIX
	if (_setting(Constants.QUICK_PREFIXES)):
		filter_txt.placeholder_text += "   %s TODOs   %s line" % [Constants.TODO_PREFIX, Constants.LINE_PREFIX]

	if (is_rebuild_cache):
		rebuild_cache()

	fill_files_list()
	filter_txt.select_all()

func rebuild_cache():
	is_rebuild_cache = false

	all_files.clear()
	scenes.clear()
	scripts.clear()
	resources.clear()
	others.clear()

	build_file_cache()

func rebuild_cache_and_ui():
	symbols_dirty = true
	rebuild_cache()
	fill_files_list()

	focus_and_select_first()

func focus_and_select_first():
	filter_txt.grab_focus()

	if (files_list.item_count > 0):
		# The top recent file is usually the one you're already in, so start on the next one.
		var index: int = 0
		if (filter_txt.text.is_empty() && files_list.item_count > 1 && files_list.get_item_metadata(0) == get_current_file()):
			index = 1
		files_list.select(index)

func get_current_file() -> String:
	var script: Script = EditorInterface.get_script_editor().get_current_script()
	if (script == null or not EditorInterface.get_script_editor().is_visible_in_tree()):
		var scene_root: Node = EditorInterface.get_edited_scene_root()
		return scene_root.scene_file_path if scene_root != null else ""
	return script.resource_path

func build_file_cache():
	var dir: EditorFileSystemDirectory = EditorInterface.get_resource_filesystem().get_filesystem()
	build_file_cache_dir(dir)

	scenes.sort_custom(sort_by_filter)
	scripts.sort_custom(sort_by_filter)
	resources.sort_custom(sort_by_filter)
	others.sort_custom(sort_by_filter)

	all_files.append_array(scenes)
	all_files.append_array(scripts)
	all_files.append_array(resources)
	all_files.append_array(others)

func build_file_cache_dir(dir: EditorFileSystemDirectory):
	for index: int in dir.get_subdir_count():
		build_file_cache_dir(dir.get_subdir(index))

	for index: int in dir.get_file_count():
		var file: String = dir.get_file_path(index)
		if (search_option_btn.get_selected_id() == 0 && file.begins_with(Constants.ADDONS_PREFIX)):
			continue

		var last_delimiter: int = file.rfind(&"/")

		var file_name: String = file.substr(last_delimiter + 1)
		# Show the folder after the name, e.g. "player.gd - (scripts/actors)".
		var root_length: int = "res://".length()
		var file_structure: String = ""
		if (file_name.length() + root_length != file.length()):
			file_structure = Constants.QUICK_OPEN_FOLDER_SEPARATOR + "(" + file.substr(root_length, last_delimiter - root_length) + ")"

		var file_data: FileData = FileData.new()
		file_data.file = file
		file_data.file_name = file_name
		file_data.file_name_structure = file_name + file_structure
		file_data.file_type = dir.get_file_type(index)

		if (file_data.file_type == &"Resource"):
			file_data.file_type = &"Object"

		match (file.get_extension()):
			&"tscn": scenes.append(file_data)
			&"gd": scripts.append(file_data)
			&"tres": resources.append(file_data)
			&"gdshader": resources.append(file_data)
			_: others.append(file_data)

func change_fill_files_list():
	fill_files_list()

	focus_and_select_first()

func fill_files_list():
	files_list.clear()

	if (_setting(Constants.QUICK_PREFIXES) and filter_txt.text.begins_with(Constants.LINE_PREFIX)):
		fill_line_item(filter_txt.text.substr(Constants.LINE_PREFIX.length()).strip_edges())
		return

	if (_setting(Constants.QUICK_PREFIXES) and filter_txt.text.begins_with(Constants.TODO_PREFIX)):
		fill_todos_list(filter_txt.text.substr(Constants.TODO_PREFIX.length()).strip_edges())
		return

	if (filter_txt.text.begins_with(Constants.SYMBOL_PREFIX)):
		fill_symbols_list(filter_txt.text.substr(Constants.SYMBOL_PREFIX.length()).strip_edges())
		return

	if (filter_bar.current_tab == 0):
		fill_files_list_with(all_files, sort_by_order_filter)
	elif (filter_bar.current_tab == 1):
		fill_files_list_with(scenes, sort_by_filter)
	elif (filter_bar.current_tab == 2):
		fill_files_list_with(scripts, sort_by_filter)
	elif (filter_bar.current_tab == 3):
		fill_files_list_with(resources, sort_by_filter)
	elif (filter_bar.current_tab == 4):
		fill_files_list_with(others, sort_by_filter)

func fill_files_list_with(files: Array[FileData], comparator: Callable):
	var filter_text: String = filter_txt.text

	if (!filter_text.is_empty()):
		# A copy: the cached lists must keep their own order for the empty search.
		files = files.duplicate()
		files.sort_custom(comparator)

	# Empty search: recent files go on top.
	var recent: Dictionary[String, bool] = {}
	if (filter_text.is_empty() && plugin != null && plugin.navigation_history != null):
		var by_path: Dictionary[String, FileData] = {}
		for file_data: FileData in files:
			by_path[file_data.file] = file_data

		var recent_color: Color = EditorInterface.get_editor_settings().get_setting(Constants.GODOT_ACCENT_COLOR)
		recent_color.a = Constants.RECENT_FILE_BG_ALPHA
		for path: String in plugin.navigation_history.recent_files:
			if (by_path.has(path)):
				recent[path] = true
				add_file_item(by_path[path])
				files_list.set_item_custom_bg_color(files_list.item_count - 1, recent_color)
				files_list.set_item_tooltip(files_list.item_count - 1, path + "\n(Recently opened)")

	for file_data: FileData in files:
		var file: String = file_data.file
		if (recent.has(file)):
			continue
		if (filter_text.is_empty() || filter_text.is_subsequence_ofn(file)):
			add_file_item(file_data)

func add_file_item(file_data: FileData):
	var icon: Texture2D = EditorInterface.get_base_control().get_theme_icon(file_data.file_type, &"EditorIcons")

	files_list.add_item(file_data.file_name_structure, icon)
	files_list.set_item_metadata(files_list.item_count - 1, file_data.file)
	files_list.set_item_tooltip(files_list.item_count - 1, file_data.file)

func sort_by_order_filter(file_data1: FileData, file_data2: FileData) -> bool:
	var order1: int = Constants.FILE_TYPE_ORDER.get(file_data1.file_type, Constants.FILE_TYPE_ORDER.size())
	var order2: int = Constants.FILE_TYPE_ORDER.get(file_data2.file_type, Constants.FILE_TYPE_ORDER.size())

	if (order1 != order2):
		return order1 < order2

	return sort_by_filter(file_data1, file_data2)

# Files whose names start with the typed text float up; ties fall back to alphabetical.
func sort_by_filter(file_data1: FileData, file_data2: FileData) -> bool:
	var filter_text: String = filter_txt.text

	var name1: String = file_data1.file_name
	var name2: String = file_data2.file_name

	for index: int in filter_text.length():
		var a_oob: bool = index >= name1.length()
		var b_oob: bool = index >= name2.length()

		if (a_oob && b_oob):
			return false
		elif (a_oob):
			return true
		elif (b_oob):
			return false

		var char: String = filter_text[index]
		var a_match: bool = char == name1[index]
		var b_match: bool = char == name2[index]

		if (a_match && !b_match):
			return true
		elif (b_match && !a_match):
			return false

	return name1 < name2

#region Line, TODOs and match highlighting
func fill_line_item(number: String):
	var script: Script = EditorInterface.get_script_editor().get_current_script()
	if (script == null or number.length() > 9 or not number.is_valid_int() or number.to_int() < 1):
		return
	files_list.add_item("Go to line %d in %s" % [number.to_int(), script.resource_path.get_file()])
	files_list.set_item_metadata(0, { &"path": script.resource_path, &"line": number.to_int() - 1 })
	files_list.select(0)

func fill_todos_list(query: String):
	var include_addons: bool = search_option_btn.get_selected_id() == 1
	var tag_regex: RegEx = RegEx.create_from_string("#\\s*(%s)\\b:?\\s*(.*)$" % "|".join(Constants.TODO_TAG_COLORS.keys()))
	for path: String in ProjectFiles.find_files(["gd"], include_addons):
		var lines: PackedStringArray = ProjectFiles.read_lines(path)
		for i: int in lines.size():
			if (files_list.item_count >= Constants.MAX_SYMBOL_RESULTS):
				return
			if not lines[i].contains("#"):
				continue
			var result: RegExMatch = tag_regex.search(lines[i])
			if (result == null):
				continue
			var label: String = "%s  %s" % [result.get_string(1), result.get_string(2).strip_edges()]
			label += Constants.QUICK_OPEN_FOLDER_SEPARATOR + path.get_file() + ":" + str(i + 1)
			if (not query.is_empty() and not query.is_subsequence_ofn(label)):
				continue
			files_list.add_item(label)
			var index: int = files_list.item_count - 1
			files_list.set_item_metadata(index, { &"path": path, &"line": i })
			files_list.set_item_custom_fg_color(index, Constants.TODO_TAG_COLORS.get(result.get_string(1), Color.WHITE))
			files_list.set_item_tooltip(index, "%s:%d" % [path, i + 1])

# Which characters of the label the query landed on: a solid run if there is one, else letters in order.
static func match_positions(label: String, query: String) -> PackedInt32Array:
	var positions: PackedInt32Array = []
	if (query.is_empty()):
		return positions
	var lower: String = label.to_lower()
	var wanted: String = query.to_lower()
	var start: int = lower.find(wanted)
	if (start != -1):
		for i: int in wanted.length():
			positions.append(start + i)
		return positions
	var at: int = 0
	for c: String in wanted:
		at = lower.find(c, at)
		if (at == -1):
			return PackedInt32Array()
		positions.append(at)
		at += 1
	return positions

func _setting(path: StringName) -> bool:
	return EditorInterface.get_editor_settings().get_setting(path)

func typed_query() -> String:
	var text: String = filter_txt.text
	var prefixes: Array = [Constants.SYMBOL_PREFIX]
	if (_setting(Constants.QUICK_PREFIXES)):
		prefixes.append_array([Constants.TODO_PREFIX, Constants.LINE_PREFIX])
	for prefix: String in prefixes:
		if (text.begins_with(prefix)):
			return "" if prefix == Constants.LINE_PREFIX else text.substr(prefix.length()).strip_edges()
	return text

# ItemList can't colour single letters, so the matched ones are underlined on top of it.
func draw_match_underlines():
	if (not _setting(Constants.QUICK_UNDERLINES)):
		return
	var query: String = typed_query()
	if (query.is_empty()):
		return
	var font: Font = files_list.get_theme_font(&"font")
	var font_size: int = files_list.get_theme_font_size(&"font_size")
	var color: Color = files_list.get_theme_color(&"accent_color", &"Editor")
	# get_item_rect() already includes the panel margin, not the scrolling.
	var offset: Vector2 = -Vector2(files_list.get_h_scroll_bar().value, files_list.get_v_scroll_bar().value)
	for i: int in files_list.item_count:
		var rect: Rect2 = files_list.get_item_rect(i, false)
		rect.position += offset
		if (rect.end.y < 0 or rect.position.y > files_list.size.y):
			continue
		var left: float = rect.position.x + files_list.get_theme_constant(&"h_separation") / 2.0
		if (files_list.get_item_icon(i) != null):
			left += files_list.fixed_icon_size.x + files_list.get_theme_constant(&"icon_margin")
		var label: String = files_list.get_item_text(i)
		var baseline: float = rect.end.y - Constants.MATCH_UNDERLINE_HEIGHT
		for at: int in match_positions(label, query):
			var before: float = font.get_string_size(label.substr(0, at), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var width: float = font.get_string_size(label.substr(at, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			files_list.draw_rect(Rect2(left + before, baseline, width, Constants.MATCH_UNDERLINE_HEIGHT), color)
#endregion

#region Symbols
func rebuild_symbols():
	symbols_dirty = false
	symbols.clear()

	var include_addons: bool = search_option_btn.get_selected_id() == 1
	for path: String in ProjectFiles.find_files(["gd"], include_addons):
		var parsed: Array[Dictionary] = SymbolParser.parse(ProjectFiles.read_lines(path))
		for symbol: Dictionary in parsed:
			# Skip locals: anything declared inside a function body.
			var parent: int = symbol[&"parent"]
			if (parent != -1 && parsed[parent][&"kind"] == SymbolParser.KIND_FUNC):
				continue

			var data: SymbolData = SymbolData.new()
			data.name = symbol[&"name"]
			data.kind = symbol[&"kind"]
			data.exported = symbol[&"exported"]
			data.path = path
			data.line = symbol[&"line"]
			data.owner_name = parsed[parent][&"name"] if parent != -1 else ""
			symbols.append(data)

func fill_symbols_list(query: String):
	if (symbols_dirty):
		rebuild_symbols()

	var lower_query: String = query.to_lower()
	var matches: Array[SymbolData] = []
	for data: SymbolData in symbols:
		data.score = score_symbol(data.name.to_lower(), lower_query)
		if (data.score > 0):
			matches.append(data)

	# Best match first, then shorter names, then alphabetical.
	matches.sort_custom(func(a: SymbolData, b: SymbolData) -> bool:
		if (a.score != b.score):
			return a.score > b.score
		if (a.name.length() != b.name.length()):
			return a.name.length() < b.name.length()
		return a.name.naturalnocasecmp_to(b.name) < 0)

	for i: int in mini(matches.size(), Constants.MAX_SYMBOL_RESULTS):
		var data: SymbolData = matches[i]
		var label: String = data.name + ("()" if data.kind == SymbolParser.KIND_FUNC else "")
		if (!data.owner_name.is_empty()):
			label = data.owner_name + "." + label
		label += Constants.QUICK_OPEN_FOLDER_SEPARATOR + data.path.get_file() + ":" + str(data.line + 1)

		files_list.add_item(label, get_symbol_icon(data))
		files_list.set_item_metadata(files_list.item_count - 1, { &"path": data.path, &"line": data.line })
		files_list.set_item_tooltip(files_list.item_count - 1, "%s %s\n%s:%d" % [data.kind, data.name, data.path, data.line + 1])

	if (matches.size() > Constants.MAX_SYMBOL_RESULTS):
		files_list.add_item("... %d more, keep typing to narrow it down" % (matches.size() - Constants.MAX_SYMBOL_RESULTS))
		files_list.set_item_disabled(files_list.item_count - 1, true)
		files_list.set_item_selectable(files_list.item_count - 1, false)

# 3 = name starts with the query, 2 = contains it, 1 = letters in order (fuzzy), 0 = no match.
func score_symbol(lower_name: String, lower_query: String) -> int:
	if (lower_query.is_empty()):
		return 1
	if (lower_name.begins_with(lower_query)):
		return 3
	if (lower_name.contains(lower_query)):
		return 2
	if (lower_query.is_subsequence_of(lower_name)):
		return 1
	return 0

func get_symbol_icon(data: SymbolData) -> Texture2D:
	var icons: IconManager = plugin.icon_manager if plugin != null else null
	if (icons == null):
		return null
	if (data.kind == SymbolParser.KIND_FUNC):
		return icons.get_func_icon(data.name)
	elif (data.kind == SymbolParser.KIND_SIGNAL):
		return icons.signal_icon
	elif (data.kind == SymbolParser.KIND_CLASS || data.kind == SymbolParser.KIND_CLASS_NAME):
		return icons.class_icon
	elif (data.kind == SymbolParser.KIND_CONST || data.kind == SymbolParser.KIND_ENUM):
		return icons.constant_icon
	elif (data.kind == SymbolParser.KIND_VAR):
		return icons.export_icon if data.exported else icons.property_icon
	return null

func open_symbol(metadata: Dictionary):
	var path: String = metadata[&"path"]
	if (plugin != null && plugin.navigation_history != null):
		plugin.navigation_history.record_recent_file(path)
	ProjectFiles.open_script_at(path, metadata[&"line"])
	hide.call_deferred()
#endregion

class SymbolData:
	var name: String
	var kind: StringName
	var exported: bool
	var path: String
	var line: int
	# Enclosing inner class, if any.
	var owner_name: String
	var score: int

class FileData:
	var file: String
	var file_name: String
	var file_name_structure: String
	var file_type: StringName
