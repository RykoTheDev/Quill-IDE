@tool
extends Control

## The func / class / if lines you've scrolled past, pinned to the top of a code editor.
## Click one to jump to it.

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const CodeScanner = preload("res://addons/quill-ide/plugs/code_scanner.gd")

var code_edit: CodeEdit
var lines: PackedInt32Array = []
var enabled: bool = true
var cache_key: Array = []

func setup(editor: CodeEdit):
	code_edit = editor
	name = Constants.STICKY_NAME
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	code_edit.draw.connect(refresh)
	code_edit.caret_changed.connect(_keep_caret_visible)

func refresh():
	if not is_instance_valid(code_edit):
		return
	var key: Array = [code_edit.get_first_visible_line(), code_edit.get_version(), code_edit.scroll_horizontal, code_edit.size, enabled]
	if key == cache_key:
		return
	cache_key = key

	lines = PackedInt32Array()
	if enabled and code_edit.has_comment_delimiter("#") and code_edit.get_first_visible_line() > 0:
		var first: int = code_edit.get_first_visible_line()
		lines = headers_above(code_edit, first)
		# A header can also be hiding just underneath the pinned rows.
		var deeper: PackedInt32Array = headers_above(code_edit, mini(first + lines.size(), code_edit.get_line_count() - 1))
		# Only if it adds to them: past the end of a block it would drop the ones we have.
		if deeper.size() > lines.size() and deeper.slice(0, lines.size()) == lines:
			lines = deeper
		if lines.size() > Constants.STICKY_MAX_LINES:
			lines = lines.slice(lines.size() - Constants.STICKY_MAX_LINES)

	visible = not lines.is_empty()
	set_deferred(&"size", Vector2(_text_right_edge(), lines.size() * code_edit.get_line_height()))
	queue_redraw()

## The lines opening the blocks around a line, outermost first.
static func headers_above(editor: CodeEdit, line: int) -> PackedInt32Array:
	var found: PackedInt32Array = []
	# The indent of the first real line from here down is the depth we're at.
	var at: int = line
	while at < editor.get_line_count() - 1 and _is_filler(editor.get_line(at)):
		at += 1
	var depth: int = editor.get_indent_level(at)
	var i: int = line - 1
	var stop: int = maxi(0, line - Constants.STICKY_SCAN_LIMIT)
	while i >= stop and depth > 0:
		var text: String = editor.get_line(i)
		if _is_filler(text) or editor.get_indent_level(i) >= depth:
			i -= 1
			continue
		# ") -> void:" closes a header spread over several lines; show the line that started it.
		var closer: String = text.strip_edges()
		var start: int = i
		if closer.begins_with(")") or closer.begins_with("]"):
			var indent: int = editor.get_indent_level(i)
			while start > stop:
				start -= 1
				if not _is_filler(editor.get_line(start)) and editor.get_indent_level(start) <= indent:
					break
		depth = editor.get_indent_level(start)
		if opens_block(text):
			found.append(start)
		i = start - 1
	found.reverse()
	return found

static func _is_filler(text: String) -> bool:
	var stripped: String = text.strip_edges()
	return stripped.is_empty() or stripped.begins_with("#")

static func opens_block(text: String) -> bool:
	var code: String = text
	for span: Array in CodeScanner._spans(text, "")[0]:
		if span[2] == CodeScanner.Kind.COMMENT:
			code = text.substr(0, span[0])
	return code.strip_edges().ends_with(":")

# The pinned rows would cover a caret that moves up into them, so scroll a bit further.
func _keep_caret_visible():
	if not visible or not is_instance_valid(code_edit) or not code_edit.has_focus() or code_edit.has_selection():
		return
	var rows: float = code_edit.get_scroll_pos_for_line(code_edit.get_caret_line(), code_edit.get_caret_wrap_index()) - code_edit.scroll_vertical
	if rows >= 0.0 and rows < lines.size():
		code_edit.scroll_vertical = maxf(0.0, code_edit.scroll_vertical - (lines.size() - rows))

func _text_right_edge() -> float:
	var right: float = code_edit.size.x
	if code_edit.is_drawing_minimap():
		right -= code_edit.minimap_width
	if code_edit.get_v_scroll_bar().visible:
		right -= code_edit.get_v_scroll_bar().size.x
	return right

func _draw():
	if lines.is_empty() or not is_instance_valid(code_edit):
		return
	var font: Font = code_edit.get_theme_font(&"font")
	var font_size: int = code_edit.get_theme_font_size(&"font_size")
	var row: float = code_edit.get_line_height()
	var ascent: float = font.get_ascent(font_size) + (row - font.get_height(font_size)) / 2.0
	var background: Color = code_edit.get_theme_color(&"background_color")
	if background.a < 1.0:
		background = EditorInterface.get_base_control().get_theme_color(&"base_color", &"Editor").blend(background)
	var font_color: Color = code_edit.get_theme_color(&"font_color")
	var number_color: Color = code_edit.get_theme_color(&"line_number_color")
	var left: float = code_edit.get_theme_stylebox(&"normal").get_offset().x + code_edit.get_total_gutter_width()
	var tab: String = " ".repeat(code_edit.indent_size)

	draw_rect(Rect2(Vector2.ZERO, size), background)
	for i: int in lines.size():
		var text: String = code_edit.get_line(lines[i])
		var colors: Dictionary = code_edit.syntax_highlighter.get_line_syntax_highlighting(lines[i]) if code_edit.syntax_highlighter else {}
		var columns: Array = colors.keys()
		columns.sort()
		if columns.is_empty() or columns[0] != 0:
			columns.push_front(0)
		var x: float = left - code_edit.scroll_horizontal
		var y: float = i * row + ascent
		for c: int in columns.size():
			var end: int = columns[c + 1] if c + 1 < columns.size() else text.length()
			var part: String = text.substr(columns[c], end - columns[c]).replace("\t", tab)
			var color: Color = colors[columns[c]].get("color", font_color) if colors.has(columns[c]) else font_color
			draw_string(font, Vector2(x, y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			x += font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		# Covers text scrolled sideways under the line number.
		draw_rect(Rect2(0, i * row, left, row), background)
		draw_string(font, Vector2(0, y), str(lines[i] + 1), HORIZONTAL_ALIGNMENT_RIGHT, left - Constants.STICKY_NUMBER_PADDING, font_size, number_color)
	draw_line(Vector2(0, size.y), Vector2(size.x, size.y), Color(font_color, Constants.STICKY_BORDER_ALPHA), 1.0)

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		var index: int = int(event.position.y / code_edit.get_line_height())
		if index >= 0 and index < lines.size():
			var line: int = lines[index]
			code_edit.set_caret_line(line)
			code_edit.set_caret_column(code_edit.get_first_non_whitespace_column(line))
			code_edit.center_viewport_to_caret()
			code_edit.grab_focus()
	elif event is InputEventMouseButton:
		# Scrolling over the pinned rows still scrolls the code.
		if event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var step: float = -3.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 3.0
			code_edit.scroll_vertical += step * event.factor if event.factor > 0.0 else step
			accept_event()
