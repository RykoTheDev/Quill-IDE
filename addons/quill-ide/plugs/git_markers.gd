@tool
extends Control

## Coloured bars down the left of a script for lines added, changed or deleted since the last
## commit. Click a bar to revert that block (undo works).

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const LineDiff = preload("res://addons/quill-ide/plugs/line_diff.gd")

# Warned once per editor run.
static var ownership_warned: bool = false
static var git_missing: bool = false

var code_edit: CodeEdit
var enabled: bool = true
var path: String = ""
var has_base: bool = false
var base: PackedStringArray = []
var hunks: Array[Dictionary] = []
var thread: Thread
var refetch: bool = false
var diff_timer: Timer
var menu: PopupMenu
var menu_hunk: Dictionary = {}
var menu_version: int = 0

func setup(editor: CodeEdit):
	code_edit = editor
	name = Constants.GIT_MARKERS_NAME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	diff_timer = Timer.new()
	diff_timer.one_shot = true
	diff_timer.wait_time = Constants.GIT_DIFF_DELAY_SECONDS
	diff_timer.timeout.connect(_diff)
	add_child(diff_timer)
	menu = PopupMenu.new()
	menu.id_pressed.connect(_on_menu_id_pressed)
	add_child(menu)
	code_edit.draw.connect(queue_redraw)
	code_edit.text_changed.connect(_schedule_diff)
	code_edit.gui_input.connect(_on_code_gui_input)

## Reads the committed version again (git runs on a thread).
func fetch(script_path: String):
	path = script_path
	if thread:
		refetch = true
		return
	if not enabled or git_missing or path.is_empty() or path.contains(Constants.SUB_RESOURCE_MARKER):
		_on_fetched(false, "")
		return
	thread = Thread.new()
	thread.start(_run_git.bind(ProjectSettings.globalize_path(path)))

func _run_git(file: String):
	var arguments: PackedStringArray = ["-C", file.get_base_dir(), "--no-pager", "show", "HEAD:./" + file.get_file()]
	# Through a pipe to get the bytes: OS.execute() decodes with the system code page on Windows.
	# Non-blocking, so both pipes drain together: git stalls if either one fills up.
	var process: Dictionary = OS.execute_with_pipe("git", arguments, false)
	if process.is_empty():
		git_missing = true
		_finish.call_deferred(false, "")
		return
	var pid: int = process["pid"]
	var bytes: PackedByteArray = []
	var errors: PackedByteArray = []
	var deadline: int = Time.get_ticks_msec() + Constants.GIT_TIMEOUT_MS
	while true:
		# Asked before reading, so nothing written just before it ended is missed.
		var running: bool = OS.is_process_running(pid)
		var chunk: PackedByteArray = process["stdio"].get_buffer(65536)
		var error_chunk: PackedByteArray = process["stderr"].get_buffer(65536)
		bytes.append_array(chunk)
		errors.append_array(error_chunk)
		if Time.get_ticks_msec() > deadline:
			OS.kill(pid)
			_finish.call_deferred(false, "")
			return
		if chunk.is_empty() and error_chunk.is_empty():
			if not running:
				break
			OS.delay_msec(5)
	var ok: bool = OS.get_process_exit_code(pid) == 0
	if not ok:
		_warn_if_refused.call_deferred(errors.get_string_from_utf8(), file.get_base_dir())
	_finish.call_deferred(ok, bytes.get_string_from_utf8())

# Git refuses folders owned by another account. That's its safety check, so we only say how to
# allow this one.
func _warn_if_refused(message: String, folder: String):
	if ownership_warned or not message.contains("safe.directory"):
		return
	ownership_warned = true
	ProjectFiles.toast("Change markers are off: git doesn't trust this folder's owner. If it's yours, run:  git config --global --add safe.directory \"%s\"  (details: %s)" % [ProjectSettings.globalize_path("res://").trim_suffix("/"), folder])

func _finish(ok: bool, text: String):
	if thread:
		thread.wait_to_finish()
		thread = null
	if refetch:
		refetch = false
		fetch(path)
		return
	_on_fetched(ok, text)

func _on_fetched(ok: bool, text: String):
	has_base = ok
	base = text.replace("\r", "").split("\n") if ok else PackedStringArray()
	_diff()

func _schedule_diff():
	if has_base:
		diff_timer.start()

func _diff():
	hunks.clear()
	if has_base and enabled and is_instance_valid(code_edit):
		hunks = LineDiff.hunks(base, code_edit.text.split("\n"))
	queue_redraw()

func _notification(what: int):
	# A commit or checkout in another program only shows up when the editor gets focus back.
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and not path.is_empty() and is_visible_in_tree():
		fetch(path)
	elif what == NOTIFICATION_PREDELETE and thread:
		thread.wait_to_finish()
		thread = null

# The rows a block covers on screen, in pixels: (top, height). Height is 0 if it's off screen.
func _block_rect(hunk: Dictionary) -> Vector2:
	var row: float = code_edit.get_line_height()
	var first: int = mini(hunk[&"start"], code_edit.get_line_count() - 1)
	var last: int = clampi(hunk[&"start"] + hunk[&"count"] - 1, first, code_edit.get_line_count() - 1)
	var top: float = (code_edit.get_scroll_pos_for_line(first) - code_edit.scroll_vertical) * row
	var bottom: float = (code_edit.get_scroll_pos_for_line(last, code_edit.get_line_wrap_count(last)) - code_edit.scroll_vertical + 1) * row
	top += code_edit.get_theme_stylebox(&"normal").get_offset().y
	bottom += code_edit.get_theme_stylebox(&"normal").get_offset().y
	if hunk[&"count"] == 0:
		# Deleted lines: a short mark between the two rows.
		var edge: float = top if hunk[&"start"] < code_edit.get_line_count() else bottom
		return Vector2(edge - Constants.GIT_DELETED_HEIGHT / 2.0, Constants.GIT_DELETED_HEIGHT)
	return Vector2(top, bottom - top)

func _draw():
	if not is_instance_valid(code_edit):
		return
	for hunk: Dictionary in hunks:
		var block: Vector2 = _block_rect(hunk)
		if block.x > size.y or block.x + block.y < 0:
			continue
		var color: Color = Constants.GIT_CHANGED_COLOR
		if hunk[&"base_count"] == 0:
			color = Constants.GIT_ADDED_COLOR
		elif hunk[&"count"] == 0:
			color = Constants.GIT_DELETED_COLOR
		var width: float = Constants.GIT_DELETED_WIDTH if hunk[&"count"] == 0 else Constants.GIT_BAR_WIDTH
		draw_rect(Rect2(0, block.x, width, block.y), color)

func _on_code_gui_input(event: InputEvent):
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.position.x > Constants.GIT_HIT_WIDTH:
		return
	if not diff_timer.is_stopped():
		diff_timer.stop()
		_diff()
	for hunk: Dictionary in hunks:
		var block: Vector2 = _block_rect(hunk)
		if event.position.y < block.x or event.position.y > block.x + block.y:
			continue
		code_edit.accept_event()
		menu_hunk = hunk
		menu_version = code_edit.get_version()
		menu.clear()
		menu.add_item("Revert this change" if hunk[&"base_count"] > 0 else "Remove these added lines", 0)
		menu.add_item("Copy the committed lines", 1)
		menu.set_item_disabled(1, hunk[&"base_count"] == 0)
		menu.popup(Rect2i(Vector2i(code_edit.get_screen_position() + event.position), Vector2i.ZERO))
		return

func _on_menu_id_pressed(id: int):
	var old: PackedStringArray = base.slice(menu_hunk[&"base_start"], menu_hunk[&"base_start"] + menu_hunk[&"base_count"])
	if id == 1:
		DisplayServer.clipboard_set("\n".join(old))
	elif code_edit.editable and code_edit.get_version() == menu_version:
		revert(code_edit, menu_hunk, old)
		_diff()

## Puts a block back to the committed lines, as one undo step.
static func revert(editor: CodeEdit, hunk: Dictionary, old: PackedStringArray):
	var start: int = hunk[&"start"]
	var end: int = start + hunk[&"count"]
	var text: String = "\n".join(old)
	editor.begin_complex_operation()
	editor.deselect()
	if end < editor.get_line_count():
		if end > start:
			editor.remove_text(start, 0, end, 0)
		if not old.is_empty():
			editor.insert_text(text + "\n", start, 0)
	else:
		# The block runs to the end of the file: work from the end of the line before it.
		var line: int = maxi(start - 1, 0)
		var column: int = editor.get_line(line).length() if start > 0 else 0
		var last: int = editor.get_line_count() - 1
		if last > line or editor.get_line(last).length() > column:
			editor.remove_text(line, column, last, editor.get_line(last).length())
		if not old.is_empty():
			editor.insert_text(("\n" if start > 0 else "") + text, line, column)
	editor.end_complex_operation()
