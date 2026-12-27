@tool
class_name IndentGuidelinesManager

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")

# Setting path -> [property, type, hint, hint string]. The order is the order they're registered in.
const SETTING_INFO: Dictionary[StringName, Array] = {
	Constants.GUIDELINES_DRAW: [&"draw_guidelines", TYPE_BOOL],
	Constants.GUIDELINES_SHOW_TAB_MARKERS: [&"show_tab_markers", TYPE_BOOL],
	Constants.GUIDELINES_COLOR: [&"guideline_color", TYPE_COLOR],
	Constants.GUIDELINES_ACTIVE_COLOR: [&"guideline_active_color", TYPE_COLOR],
	Constants.GUIDELINES_STYLE: [&"guidelines_style", TYPE_INT, PROPERTY_HINT_ENUM, "Line, Closed line"],
	Constants.GUIDELINES_DRAW_SIDE: [&"guideline_drawside", TYPE_INT, PROPERTY_HINT_ENUM, "Left, Middle, Right"],
	Constants.GUIDELINES_WIDTH: [&"guideline_width", TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.5,5.0,0.5"],
	Constants.GUIDELINES_Y_OFFSET: [&"guideline_y_offset", TYPE_FLOAT, PROPERTY_HINT_RANGE, "-10,10,0.5"],
	Constants.GUIDELINES_DRAW_ROOT_GUIDES: [&"guideline_draw_root_guides", TYPE_BOOL],
	Constants.GUIDELINES_ACTIVE_WIDTH: [&"guideline_active_width", TYPE_FLOAT, PROPERTY_HINT_RANGE, "0.5,6.0,0.5"],
	Constants.GUIDELINES_KEEP_CARET: [&"guideline_keep_caret", TYPE_BOOL],
	Constants.RAINBOW_MODE: [&"rainbow_mode", TYPE_INT, PROPERTY_HINT_ENUM, "Off, By keyword, By depth"],
	Constants.FOLDMARKS_DRAW: [&"draw_foldmarks", TYPE_BOOL],
	Constants.FOLDMARKS_COLOR: [&"foldmark_color", TYPE_COLOR],
	Constants.FOLDMARKS_WIDTH: [&"foldmark_width", TYPE_FLOAT, PROPERTY_HINT_RANGE, "1,10,0.5"],
	Constants.FOLDMARKS_X_OFFSET: [&"foldmark_x_offset", TYPE_FLOAT, PROPERTY_HINT_RANGE, "-20,20,1"],
	Constants.FOLDMARKS_Y_OFFSET: [&"foldmark_y_offset", TYPE_FLOAT, PROPERTY_HINT_RANGE, "-10,10,0.5"],
	Constants.COMPLETION_LINES: [&"tweak_completion_lines", TYPE_INT, PROPERTY_HINT_RANGE, "0,20,1"],
	Constants.COMPLETION_MAX_WIDTH: [&"tweak_completion_max_width", TYPE_INT, PROPERTY_HINT_RANGE, "10,100,1"],
}

var draw_guidelines: bool = Constants.DEFAULT_DRAW_GUIDELINES
var show_tab_markers: bool = Constants.DEFAULT_SHOW_TAB_MARKERS
var guideline_color: Color = Constants.DEFAULT_GUIDELINE_COLOR
var guideline_active_color: Color = Constants.DEFAULT_GUIDELINE_ACTIVE_COLOR
var guidelines_style: Constants.GuidelinesStyle = Constants.DEFAULT_GUIDELINE_STYLE
var guideline_drawside: Constants.GuidelinesOffset = Constants.DEFAULT_GUIDELINE_SIDE
var guideline_width: float = Constants.DEFAULT_GUIDELINE_WIDTH
var guideline_keep_caret: bool = Constants.DEFAULT_KEEP_CARET
var guideline_y_offset: float
var guideline_draw_root_guides: bool = Constants.DEFAULT_DRAW_ROOT_GUIDES
var guideline_active_width: float = Constants.DEFAULT_GUIDELINE_ACTIVE_WIDTH

var draw_foldmarks: bool = Constants.DEFAULT_DRAW_FOLDMARKS
var foldmark_color: Color = Constants.DEFAULT_FOLDMARK_COLOR
var foldmark_width: float = Constants.DEFAULT_FOLDMARK_WIDTH
var foldmark_x_offset: float = Constants.DEFAULT_FOLDMARK_X_OFFSET
var foldmark_y_offset: float

var tweak_completion_lines: int = Constants.DEFAULT_COMPLETION_LINES
var tweak_completion_max_width: int = Constants.DEFAULT_COMPLETION_MAX_WIDTH
var rainbow_mode: Constants.RainbowMode = Constants.DEFAULT_RAINBOW_MODE


var ids_code_edits: Array[int]
var rids_code_edits: Array[RID]
var bound_draw_callables: Dictionary = {}

func _init() -> void:
	var new_layout: bool = Engine.get_version_info().hex >= Constants.VERSION_4_4
	guideline_y_offset = Constants.GUIDELINE_Y_OFFSET_4_4 if new_layout else Constants.GUIDELINE_Y_OFFSET_OLD
	foldmark_y_offset = Constants.FOLDMARK_Y_OFFSET_4_4 if new_layout else Constants.FOLDMARK_Y_OFFSET_OLD

func init() -> void:
	if not Engine.is_editor_hint():
		return

	_register_settings()

	# Watch for the editors themselves: editor_script_changed arrives before the new editor is
	# current (so restored tabs were skipped), and not at all for text files.
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	var tree: SceneTree = EditorInterface.get_base_control().get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	# Godot can finish setting an editor up only once it's first shown, restoring Draw Tabs.
	if not script_editor.editor_script_changed.is_connected(_on_script_changed):
		script_editor.editor_script_changed.connect(_on_script_changed)
	for code_edit: Node in script_editor.find_children("*", "CodeEdit", true, false):
		_attach(code_edit as CodeEdit)

# Safe to call more than once.
func cleanup() -> void:
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	if script_editor.editor_script_changed.is_connected(_on_script_changed):
		script_editor.editor_script_changed.disconnect(_on_script_changed)
	var tree: SceneTree = EditorInterface.get_base_control().get_tree()
	if tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)

	var godot_draw_tabs: bool = EditorInterface.get_editor_settings().get_setting(Constants.GODOT_DRAW_TABS)
	for i: int in len(ids_code_edits):
		var code_edit: CodeEdit = instance_from_id(ids_code_edits[i])
		if code_edit != null:
			# Hand tab markers back to Godot's setting.
			code_edit.draw_tabs = godot_draw_tabs
			var id: int = ids_code_edits[i]
			if bound_draw_callables.has(id):
				var bound_fn: Callable = bound_draw_callables[id]
				if code_edit.draw.is_connected(bound_fn):
					code_edit.draw.disconnect(bound_fn)
				bound_draw_callables.erase(id)
			code_edit.remove_theme_constant_override(&"completion_lines")
			code_edit.remove_theme_constant_override(&"completion_max_width")
		if rids_code_edits[i].is_valid():
			RenderingServer.free_rid(rids_code_edits[i])
	ids_code_edits.clear()
	rids_code_edits.clear()

func handle_settings_change(changed_settings: PackedStringArray) -> void:
	var needs_redraw: bool = false
	for setting: String in changed_settings:
		if not setting.begins_with(Constants.INDENT_ROOT):
			continue
		needs_redraw = true
		_sync_setting(StringName(setting))

	# Deferred so it lands after Godot's own update; later re-applies are caught in _draw_appendix.
	if needs_redraw or changed_settings.has(Constants.GODOT_DRAW_TABS):
		_apply_tab_markers_to_all.call_deferred()

	if needs_redraw:
		for i: int in len(ids_code_edits):
			var code_edit: CodeEdit = instance_from_id(ids_code_edits[i])
			if code_edit != null:
				code_edit.add_theme_constant_override(&"completion_lines", tweak_completion_lines)
				code_edit.add_theme_constant_override(&"completion_max_width", tweak_completion_max_width)
				code_edit.queue_redraw()

# Tab markers and guides mark the same thing, so with guides on, the markers are just noise.
# Godot's setting still decides when guides are off, or when show_tab_markers asks for both.
func _apply_tab_markers(code_edit: CodeEdit) -> void:
	var godot_draw_tabs: bool = EditorInterface.get_editor_settings().get_setting(Constants.GODOT_DRAW_TABS)
	code_edit.draw_tabs = godot_draw_tabs and (show_tab_markers or not draw_guidelines)

func _apply_tab_markers_to_all() -> void:
	for id: int in ids_code_edits:
		var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
		if code_edit != null:
			_apply_tab_markers(code_edit)

func _register_settings() -> void:
	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()

	var stored_version: int = editor_settings.get_setting(Constants.INDENT_VERSION) if editor_settings.has_setting(Constants.INDENT_VERSION) else 0
	if stored_version < Constants.INDENT_CURRENT_VERSION:
		_migrate_settings(editor_settings)
		editor_settings.set_setting(Constants.INDENT_VERSION, Constants.INDENT_CURRENT_VERSION)

	for setting: StringName in SETTING_INFO:
		_register_setting(editor_settings, setting, SETTING_INFO[setting])

func _migrate_settings(editor_settings: EditorSettings) -> void:
	for old_path: String in Constants.INDENT_RENAMES:
		if editor_settings.has_setting(old_path):
			var val: Variant = editor_settings.get_setting(old_path)
			editor_settings.erase(old_path)
			editor_settings.set_setting(Constants.INDENT_RENAMES[old_path], val)

	# v3: rainbow on/off became a mode, and "on" meant colour by keyword.
	if editor_settings.has_setting(Constants.RAINBOW_ENABLED_OLD):
		var was_enabled: bool = editor_settings.get_setting(Constants.RAINBOW_ENABLED_OLD)
		editor_settings.erase(Constants.RAINBOW_ENABLED_OLD)
		if not editor_settings.has_setting(Constants.RAINBOW_MODE):
			editor_settings.set_setting(Constants.RAINBOW_MODE, Constants.RainbowMode.KEYWORD if was_enabled else Constants.RainbowMode.OFF)

# info is a SETTING_INFO entry.
func _register_setting(editor_settings: EditorSettings, setting_name: StringName, info: Array) -> void:
	var default_value: Variant = get(info[0])
	if not editor_settings.has_setting(setting_name):
		editor_settings.set_setting(setting_name, default_value)
		editor_settings.set_initial_value(setting_name, default_value, false)

	if info.size() > 2:
		editor_settings.add_property_info({
			"name": setting_name,
			"type": info[1],
			"hint": info[2],
			"hint_string": info[3],
		})

	_sync_setting(setting_name)

func _sync_setting(setting_name: StringName) -> void:
	var editor_settings: EditorSettings = EditorInterface.get_editor_settings()
	if SETTING_INFO.has(setting_name) and editor_settings.has_setting(setting_name):
		var property: StringName = SETTING_INFO[setting_name][0]
		var value: Variant = editor_settings.get_setting(setting_name)
		# set() turns a wrong type into zero without a word; keep the current value instead.
		var numbers: Array[int] = [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]
		if typeof(value) == typeof(get(property)) or (typeof(value) in numbers and typeof(get(property)) in numbers):
			set(property, value)
		else:
			push_error("Quill IDE: ignoring a setting of the wrong type: %s" % setting_name)


func scaled(p_val: float) -> float:
	const editor_scale: int = 100
	return p_val * (float(editor_scale) / 100.0)

# Given a folded line, returns the first line after the fold (regions, multiline
# strings/comments, or a normal indented block).
func get_next_unfolded_line(code_edit: CodeEdit, line: int) -> int:
	var p_lines_to: int = code_edit.get_line_count()

	if code_edit.is_line_code_region_start(line):
		var region_level: int = 0
		for i: int in range(line + 1, p_lines_to):
			if code_edit.is_line_code_region_start(i): region_level += 1
			if code_edit.is_line_code_region_end(i):
				if region_level == 0:
					line = i
					break
				region_level -= 1
	else:
		var start_in_comment: int = code_edit.is_in_comment(line)
		var start_in_string: int = code_edit.is_in_string(line) if start_in_comment == -1 else -1
		if start_in_string != -1 or start_in_comment != -1:
			var end_line: int = code_edit.get_delimiter_end_position(line, code_edit.get_line(line).length() - 1).y
			# The end can be this line, or -1 (a bare "#", or a quote not closed yet). Returning
			# anything not past this line would make build_lines() loop for ever.
			if end_line > line:
				line = end_line
			else:
				for i: int in range(line + 1, p_lines_to):
					if start_in_string != -1 and code_edit.is_in_string(i) == -1: break
					if start_in_comment != -1 and code_edit.is_in_comment(i) == -1: break
					line = i
		else:
			var start_indent = code_edit.get_indent_level(line)
			for i: int in range(line + 1, p_lines_to):
				if code_edit.get_line(i).strip_edges().is_empty(): continue
				if code_edit.get_indent_level(i) > start_indent:
					line = i
					continue
				elif code_edit.is_in_comment(i) == -1 and code_edit.is_in_string(i) == -1:
					break
	return line + 1

# Builds one guide per open indent level for the given line range. tmp_lines holds the
# guides still "open"; when the indent drops, the deeper ones are closed off into output.
# Line numbers in the output are visual (folded lines collapsed), not source lines.
func build_lines(code_edit: CodeEdit, p_lines_from: int, p_lines_to: int, output: Array[LineInCodeEditor], foldedlines: PackedInt32Array) -> void:
	var indent_size: int = code_edit.indent_size
	var skiped_lines: int = 0
	# Screen positions count rows, not lines: a wrapped line takes several.
	var next_row: int = 0
	var skiped_rows: int = 0
	var tmp_lines: Array[LineInCodeEditor]
	var skip_was_folded: bool = false
	var line: int = p_lines_from

	while line < p_lines_to:
		var row: int = next_row
		var rows: int = 1 + code_edit.get_line_wrap_count(line)
		next_row += rows
		var current_line_indent: int = code_edit.get_indent_level(line)
		var current_indent_level: int = current_line_indent / indent_size

		var current_line_folded: bool = code_edit.is_line_folded(line)
		# Blank lines, and comments at or left of the open block, shouldn't cut a guide short.
		if not current_line_folded:
			if code_edit.get_line(line).strip_edges().length() == 0 \
				or (current_indent_level <= len(tmp_lines) and code_edit.is_in_comment(line) != -1):
					# is_in_comment() with no column is only true when the whole line is a comment.
					skiped_rows += rows
					skiped_lines += 1
					line += 1
					continue

		for i: int in range(current_indent_level, len(tmp_lines)):
			var v: LineInCodeEditor = tmp_lines[i]
			v.lineno_to = line - skiped_lines - 1
			v.close_width = code_edit.get_indent_level(v.lineno_to) - v.indent
			if skip_was_folded: v.close_width -= indent_size
			output.append(v)

		if current_indent_level < len(tmp_lines): tmp_lines.resize(current_indent_level)

		for i: int in current_indent_level:
			if len(tmp_lines) <= i:
				var l: LineInCodeEditor = LineInCodeEditor.new()
				l.start_x = row - skiped_rows
				l.height = rows + skiped_rows
				l.indent = i * indent_size
				l.lineno_from = line - skiped_lines
				l.lineno_to = p_lines_to - 1
				l.source_lineno = line
				tmp_lines.append(l)
			else:
				tmp_lines[i].height += rows + skiped_rows

		skiped_lines = 0
		skiped_rows = 0
		skip_was_folded = current_line_folded
		if skip_was_folded:
			foldedlines.append(row)
			line = get_next_unfolded_line(code_edit, line) - 1
		line += 1

	var lines_count = code_edit.get_line_count()
	for i: int in len(tmp_lines):
		var v: LineInCodeEditor = tmp_lines[i]
		if p_lines_to == lines_count:
			v.lineno_to -= skiped_lines
			v.close_width = code_edit.get_indent_level(v.lineno_to) - v.indent
			if skip_was_folded: v.close_width -= indent_size
		else:
			v.lineno_to = p_lines_to - 1
			v.height += 1
		output.append(v)

func _on_node_added(node: Node) -> void:
	if node is CodeEdit and EditorInterface.get_script_editor().is_ancestor_of(node):
		# Deferred: the editor is still being built. By id, as it may close before the call.
		_attach_by_id.call_deferred(node.get_instance_id())

func _attach_by_id(id: int) -> void:
	var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
	if code_edit and code_edit.is_inside_tree():
		_attach(code_edit)

func _on_script_changed(_script: Script) -> void:
	_apply_tab_markers_to_all.call_deferred()

func _attach(code_edit: CodeEdit) -> void:
	var hooked: int = code_edit.get_instance_id()
	if bound_draw_callables.has(hooked) and code_edit.draw.is_connected(bound_draw_callables[hooked]):
		return

	if Engine.get_version_info().hex >= Constants.VERSION_4_6:
		code_edit.clip_contents = true


	# Forget editors that have been closed since.
	for i: int in range(len(ids_code_edits) - 1, -1, -1):
		var id: int = ids_code_edits[i]
		if instance_from_id(id) == null:
			if rids_code_edits[i].is_valid():
				RenderingServer.free_rid(rids_code_edits[i])
			ids_code_edits.remove_at(i)
			rids_code_edits.remove_at(i)
			bound_draw_callables.erase(id)

	# Guides go on our own canvas item parented to the CodeEdit, so we never have to
	# touch its drawing. One per editor, freed in cleanup().
	var draw_rid: RID = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(draw_rid, code_edit.get_canvas_item())

	var instance_id: int = code_edit.get_instance_id()
	ids_code_edits.push_back(instance_id)
	rids_code_edits.push_back(draw_rid)


	code_edit.add_theme_constant_override(&"completion_lines", tweak_completion_lines)
	code_edit.add_theme_constant_override(&"completion_max_width", tweak_completion_max_width)

	var bound_fn: Callable = _draw_appendix.bind(code_edit, draw_rid)
	bound_draw_callables[instance_id] = bound_fn
	code_edit.draw.connect(bound_fn)
	_apply_tab_markers(code_edit)
	code_edit.queue_redraw()

func _draw_appendix(code_edit: CodeEdit, draw_rid: RID) -> void:
	# Godot puts its Draw Tabs value back some time after many settings changes, which redraws.
	if code_edit.draw_tabs and draw_guidelines and not show_tab_markers:
		code_edit.set_deferred(&"draw_tabs", false)

	var lines_count: int = code_edit.get_line_count()
	var style_box: StyleBox = code_edit.get_theme_stylebox("normal")
	var font: Font = code_edit.get_theme_font("font")
	var font_size: int = code_edit.get_theme_font_size("font_size")
	var xmargin_beg: int = style_box.get_margin(SIDE_LEFT) + code_edit.get_total_gutter_width()
	var row_height: int = code_edit.get_line_height()
	var space_width: float = font.get_char_size(" ".unicode_at(0), font_size).x
	var indent_size: int = code_edit.indent_size

	var guideline_offset: float = [0.0, 0.5, 1.0].get(guideline_drawside) * space_width

	var v_scroll: float = code_edit.scroll_vertical
	var h_scroll: float = code_edit.scroll_horizontal

	RenderingServer.canvas_item_clear(draw_rid)

	var caret_idx: int = code_edit.get_caret_line()
	var caret_indent: int = _get_caret_indent(code_edit, caret_idx)

	# Build a bit past the bottom of the view so guides don't pop in while scrolling.
	var visible_lines_from: int = maxi(code_edit.get_first_visible_line(), 0)
	var visible_lines_to: int = mini(code_edit.get_last_full_visible_line() + int(code_edit.scroll_smooth) + Constants.GUIDE_LOOKAHEAD_LINES, lines_count)

	# How far the first built line's first row is above the top of the view, in rows. Asked of
	# the editor, because with word wrap the view can start part-way through a line.
	var vscroll_delta: float = v_scroll - code_edit.get_scroll_pos_for_line(visible_lines_from)

	if lines_count - visible_lines_to <= Constants.GUIDE_LOOKAHEAD_LINES:
		visible_lines_to = lines_count

	var output: Array[LineInCodeEditor]
	var foldedlines: PackedInt32Array
	build_lines(code_edit, visible_lines_from, visible_lines_to, output, foldedlines)

	if draw_guidelines:
		_draw_guidelines(code_edit, draw_rid, output, foldedlines, xmargin_beg, caret_idx, caret_indent, indent_size, space_width, guideline_offset, h_scroll, row_height, vscroll_delta, font, font_size)

	if draw_foldmarks:
		_draw_foldmarks(code_edit, draw_rid, foldedlines, xmargin_beg, row_height, vscroll_delta)

# The caret's indent, except on a blank line, where a blank line's indent is 0 and would make the
# highlight jump around. There we take the deeper of the neighbouring code lines instead.
func _get_caret_indent(code_edit: CodeEdit, caret_line: int) -> int:
	if not code_edit.get_line(caret_line).strip_edges().is_empty():
		return code_edit.get_indent_level(caret_line)
	var line_count: int = code_edit.get_line_count()
	var next_indent: int = 0
	for i: int in range(caret_line + 1, mini(caret_line + Constants.BLANK_LINE_SCAN, line_count)):
		if not code_edit.get_line(i).strip_edges().is_empty():
			next_indent = code_edit.get_indent_level(i)
			break
	var prev_indent: int = 0
	for i: int in range(caret_line - 1, maxi(caret_line - Constants.BLANK_LINE_SCAN, -1), -1):
		if not code_edit.get_line(i).strip_edges().is_empty():
			prev_indent = code_edit.get_indent_level(i)
			break
	return maxi(next_indent, prev_indent)

func _draw_guidelines(code_edit: CodeEdit, draw_rid: RID, output: Array[LineInCodeEditor], _foldedlines: PackedInt32Array,
		xmargin_beg: int, caret_idx: int, caret_indent: int, indent_size: int, space_width: float,
		guideline_offset: float, h_scroll: float, row_height: int, vscroll_delta: float,
		font: Font, font_size: int) -> void:

	# If the caret is scrolled off screen, its block's guide would start or end at the view
	# edge and stop looking active. Build that block on its own and stretch the matching guide.
	if guideline_keep_caret:
		var caret_lines: Array[LineInCodeEditor]
		var _caret_foldedlines: PackedInt32Array

		var caret_from: int = 0
		var caret_to: int = 0
		if caret_idx < code_edit.get_first_visible_line():
			caret_from = maxi(caret_idx - 1, 0)
			caret_to = code_edit.get_first_visible_line() + 1
		elif caret_idx > code_edit.get_last_full_visible_line():
			caret_from = maxi(code_edit.get_last_full_visible_line() - 1, 0)
			caret_to = caret_idx + 1

		if caret_from != caret_to:
			build_lines(code_edit, caret_from, caret_to, caret_lines, _caret_foldedlines)
			caret_lines = caret_lines.filter(func(l: LineInCodeEditor) -> bool:
				return l.lineno_from <= caret_idx and caret_idx <= l.lineno_to and l.indent == caret_indent - indent_size
			)
			if len(caret_lines) == 1:
				var nl: LineInCodeEditor = caret_lines[0]
				for l: LineInCodeEditor in output:
					if l.lineno_from <= nl.lineno_from and nl.lineno_from <= l.lineno_to and nl.indent == l.indent:
						l.lineno_from = mini(l.lineno_from, nl.lineno_from)
						l.lineno_to = maxi(l.lineno_to, nl.lineno_to)
						break
					if l.lineno_from <= nl.lineno_to and nl.lineno_to <= l.lineno_to and nl.indent == l.indent:
						l.lineno_from = mini(l.lineno_from, nl.lineno_from)
						l.lineno_to = maxi(l.lineno_to, nl.lineno_to)
						break

	var points: PackedVector2Array
	var colors: PackedColorArray
	# The guide of the block the caret is in gets drawn separately, a bit thicker.
	var active_points: PackedVector2Array
	var active_colors: PackedColorArray
	var block_ends: PackedInt32Array

	for line_data: LineInCodeEditor in output:
		if not guideline_draw_root_guides and line_data.indent == 0:
			continue

		var _x: float = xmargin_beg - h_scroll + guideline_offset + line_data.indent * space_width
		if _x < xmargin_beg:
			continue

		var is_active: bool = caret_idx >= line_data.lineno_from and caret_idx <= line_data.lineno_to and caret_indent == line_data.indent + indent_size
		var color: Color
		match rainbow_mode:
			Constants.RainbowMode.KEYWORD:
				color = _get_rainbow_color(code_edit, line_data, caret_idx, caret_indent, indent_size)
			Constants.RainbowMode.DEPTH:
				var depth_color: Color = Constants.DEPTH_COLORS[(line_data.indent / indent_size) % Constants.DEPTH_COLORS.size()]
				color = Color(depth_color, Constants.DEPTH_ACTIVE_ALPHA if is_active else Constants.INACTIVE_GUIDE_ALPHA)
			_:
				color = guideline_active_color if is_active else guideline_color
		var line_no: int = line_data.lineno_to
		# When several blocks close on the same line, stagger the ends so the hooks don't overlap.
		var offset_y: float = scaled(minf(block_ends.count(line_no) * 2.0, font.get_height(font_size) / 2.0) + 2.0)
		var point_start: Vector2 = Vector2(_x, row_height * (line_data.start_x - vscroll_delta) + guideline_y_offset)
		var point_end: Vector2 = point_start + Vector2(0.0, row_height * line_data.height - offset_y + guideline_y_offset)
		var segments: PackedVector2Array = [point_start, point_end]

		if guidelines_style == Constants.GuidelinesStyle.LINE_CLOSE and line_data.close_width > 0:
			var point_side: Vector2 = point_end + Vector2(line_data.close_width * space_width - guideline_offset, 0.0)
			segments.append_array([point_end, point_side])
			block_ends.append(line_no)

		# Packed arrays are copied by value, so append to the real arrays explicitly.
		for i: int in segments.size() / 2:
			if is_active:
				active_colors.append(color)
			else:
				colors.append(color)
		if is_active:
			active_points.append_array(segments)
		else:
			points.append_array(segments)

	if len(points) > 0:
		RenderingServer.canvas_item_add_multiline(draw_rid, points, colors, guideline_width)
	if len(active_points) > 0:
		RenderingServer.canvas_item_add_multiline(draw_rid, active_points, active_colors, guideline_active_width)

func _get_rainbow_color(code_edit: CodeEdit, line_data: LineInCodeEditor, caret_idx: int, caret_indent: int, indent_size: int) -> Color:
	var in_range: bool = caret_idx >= line_data.lineno_from and caret_idx <= line_data.lineno_to and caret_indent == line_data.indent + indent_size
	var is_active: bool = in_range
	var source_line: int = line_data.source_lineno if line_data.source_lineno >= 0 else line_data.lineno_from
	var line_text: String = code_edit.get_line(source_line).strip_edges()

	var keyword: String = _leading_keyword(line_text)
	var base_color: Color = Constants.KEYWORD_COLORS.get(keyword, guideline_color)

	# Caret sitting on a block header (func, if, ...) also lights up the guide below it.
	if not is_active and caret_indent == line_data.indent:
		var caret_text: String = code_edit.get_line(caret_idx).strip_edges()
		if Constants.SCOPE_KEYWORDS.has(_leading_keyword(caret_text)):
			is_active = true

	if is_active:
		return Color(
			minf(base_color.r * Constants.ACTIVE_BRIGHTEN, 1.0),
			minf(base_color.g * Constants.ACTIVE_BRIGHTEN, 1.0),
			minf(base_color.b * Constants.ACTIVE_BRIGHTEN, 1.0),
			minf(base_color.a * Constants.ACTIVE_ALPHA_BOOST, Constants.ACTIVE_MAX_ALPHA)
		)
	else:
		return Color(base_color.r, base_color.g, base_color.b, Constants.INACTIVE_GUIDE_ALPHA)

# The first word of a line, looking past "static".
func _leading_keyword(stripped: String) -> String:
	if stripped.begins_with("static "):
		stripped = stripped.trim_prefix("static ").strip_edges()
	return stripped.get_slice(" ", 0)

func _draw_foldmarks(code_edit: CodeEdit, draw_rid: RID, foldedlines: PackedInt32Array, xmargin_beg: int, row_height: int, vscroll_delta: float) -> void:
	var _x: float = xmargin_beg + foldmark_x_offset
	var fm_points: PackedVector2Array
	var fm_colors: PackedColorArray

	for internal_line: int in foldedlines:
		var point_start: Vector2 = Vector2(_x, row_height * (internal_line - vscroll_delta) + foldmark_y_offset)
		var point_end: Vector2 = point_start + Vector2(0.0, row_height + foldmark_y_offset)
		fm_points.append_array([point_start, point_end])
		fm_colors.append(foldmark_color)

	if len(fm_points) > 0:
		RenderingServer.canvas_item_add_multiline(draw_rid, fm_points, fm_colors, foldmark_width)


class LineInCodeEditor:
	var start_x: int = 0
	var height: int = 1
	var indent: int = -1
	var lineno_from: int = -1
	var lineno_to: int = -1
	var close_width: int = 0
	var source_lineno: int = -1
