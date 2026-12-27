@tool
extends PopupPanel

## Shows the definition of the name under the caret without leaving your place. Esc closes it,
## "Go to" opens it.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const CodeScanner = preload("res://addons/quill-ide/plugs/code_scanner.gd")
const Definitions = preload("res://addons/quill-ide/plugs/definitions.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")

var title_label: Label
var next_btn: Button
var view: CodeEdit
var found: Array[Dictionary] = []
var shown: int = 0

func _init():
	name = Constants.PEEK_POPUP_NAME
	var vbox: VBoxContainer = VBoxContainer.new()
	add_child(vbox)
	var header: HBoxContainer = HBoxContainer.new()
	vbox.add_child(header)
	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	header.add_child(title_label)
	next_btn = Button.new()
	next_btn.text = "Next"
	next_btn.tooltip_text = "Another declaration with this name"
	next_btn.pressed.connect(func(): _show((shown + 1) % found.size()))
	header.add_child(next_btn)
	var go_btn: Button = Button.new()
	go_btn.text = "Go to"
	go_btn.pressed.connect(_go)
	header.add_child(go_btn)
	view = CodeEdit.new()
	view.editable = false
	view.gutters_draw_line_numbers = true
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(view)

func peek(code_edit: CodeEdit, script_path: String):
	var target: Dictionary = Definitions.word_at(code_edit)
	if target.is_empty():
		ProjectFiles.toast("Put the caret on a name to peek at it.")
		return
	var preferred: String = Definitions.script_for_qualifier(target[&"qualifier"])
	found = Definitions.find_members(target[&"word"], preferred if not preferred.is_empty() else script_path, script_path.begins_with(Constants.ADDONS_DIR))
	# A local shadows any member of the same name.
	if target[&"qualifier"].is_empty():
		var lines: PackedStringArray = code_edit.text.split("\n")
		var symbols: Array[Dictionary] = preload("res://addons/quill-ide/plugs/symbol_parser.gd").parse(lines, code_edit.indent_size)
		var scope: PackedInt32Array = Definitions.local_range(lines, symbols, target[&"word"], code_edit.get_caret_line())
		if not scope.is_empty():
			found = [{ &"path": script_path, &"line": scope[0], &"end_line": scope[1] }]
	if found.is_empty():
		ProjectFiles.toast("No declaration of '%s' in this project's scripts." % target[&"word"])
		return

	view.add_theme_font_override(&"font", code_edit.get_theme_font(&"font"))
	view.add_theme_font_size_override(&"font_size", code_edit.get_theme_font_size(&"font_size"))
	view.indent_size = code_edit.indent_size
	if code_edit.syntax_highlighter:
		view.syntax_highlighter = code_edit.syntax_highlighter.duplicate()
	_show(0)
	var scale: float = EditorInterface.get_editor_scale()
	var at: Vector2 = code_edit.get_screen_position() + code_edit.get_caret_draw_pos()
	popup(Rect2i(Vector2i(at), Vector2i(Constants.PEEK_SIZE * scale)))
	view.grab_focus()

func _show(index: int):
	shown = index
	var declaration: Dictionary = found[index]
	var lines: PackedStringArray = CodeScanner.current_lines(declaration[&"path"])
	var first: int = declaration[&"line"]
	while first > 0 and (lines[first - 1].strip_edges().begins_with("#") or lines[first - 1].strip_edges().begins_with("@")):
		first -= 1
	var last: int = mini(maxi(declaration[&"end_line"], declaration[&"line"]), lines.size() - 1)
	view.text = "\n".join(lines.slice(first, last + 1))
	view.set_line_as_first_visible(0)
	title_label.text = "%s:%d%s" % [declaration[&"path"].trim_prefix("res://"), declaration[&"line"] + 1, "   (%d of %d)" % [index + 1, found.size()] if found.size() > 1 else ""]
	next_btn.visible = found.size() > 1

func _go():
	hide()
	ProjectFiles.open_script_at(found[shown][&"path"], found[shown][&"line"])
