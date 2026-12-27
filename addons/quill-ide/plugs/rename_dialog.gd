@tool
extends ConfirmationDialog

## Rename across the project: type the new name, untick anything that shouldn't change, apply.
## Open scripts are edited in their editor, then everything is saved so files and scenes agree.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")
const Definitions = preload("res://addons/quill-ide/plugs/definitions.gd")
const Rename = preload("res://addons/quill-ide/plugs/rename_refactor.gd")

var name_edit: LineEdit
var status_label: Label
var hits_tree: Tree
var undo_btn: Button
var plan: Dictionary = {}
# What plan() was asked, to ask again after saving.
var request: Array = []
var split_view: RefCounted
# path -> [text before, text after] of the last rename.
var last_rename: Dictionary = {}

func _init():
	name = Constants.RENAME_DIALOG_NAME
	title = "Rename"
	ok_button_text = "Rename"
	var vbox: VBoxContainer = VBoxContainer.new()
	add_child(vbox)
	name_edit = LineEdit.new()
	name_edit.text_changed.connect(_validate.unbind(1))
	vbox.add_child(name_edit)
	register_text_enter(name_edit)
	hits_tree = Tree.new()
	hits_tree.hide_root = true
	hits_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hits_tree.custom_minimum_size = Constants.USAGES_TREE_MIN_SIZE
	hits_tree.item_edited.connect(_on_item_edited)
	vbox.add_child(hits_tree)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Without a width, a wrapping label asks for enormous height.
	status_label.custom_minimum_size.x = Constants.USAGES_DIALOG_SIZE.x * 0.9
	vbox.add_child(status_label)
	undo_btn = add_button("Undo last rename", true, "undo")
	custom_action.connect(func(action: StringName):
		if action == &"undo":
			hide()
			undo())
	confirmed.connect(_apply)

func start(code_edit: CodeEdit, script_path: String):
	var target: Dictionary = Definitions.word_at(code_edit)
	if target.is_empty():
		ProjectFiles.toast("Put the caret on a name to rename it.")
		return
	request = [target[&"word"], script_path, code_edit, code_edit.get_caret_line(), code_edit.get_caret_column()]
	plan = Rename.plan(target[&"word"], script_path, code_edit.text.split("\n"), code_edit.get_caret_line(), code_edit.get_caret_column())
	if plan.has(&"error"):
		ProjectFiles.toast(plan[&"error"])
		return
	title = "Rename '%s'%s" % [plan[&"word"], " (local)" if plan[&"local"] else ""]
	_fill()
	name_edit.text = plan[&"word"]
	undo_btn.visible = not last_rename.is_empty()
	_validate()
	popup_centered(Vector2i(Constants.USAGES_DIALOG_SIZE * EditorInterface.get_editor_scale()))
	name_edit.grab_focus()
	name_edit.select_all()

func _fill():
	hits_tree.clear()
	var root: TreeItem = hits_tree.create_item()
	var files: Dictionary = {}
	for hit: Dictionary in plan[&"hits"]:
		var path: String = hit[&"path"]
		if not files.has(path):
			files[path] = hits_tree.create_item(root)
			files[path].set_text(0, path.trim_prefix("res://"))
		var item: TreeItem = hits_tree.create_item(files[path])
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, true)
		item.set_checked(0, hit[&"checked"])
		var note: String = "   — " + hit[&"note"] if not hit[&"note"].is_empty() else ""
		item.set_text(0, "%d:  %s%s" % [hit[&"line"] + 1, hit[&"text"], note])
		if not hit[&"checked"]:
			item.set_custom_color(0, Constants.DIMMED_RESULT_COLOR)
		item.set_metadata(0, hit)

func _on_item_edited():
	var item: TreeItem = hits_tree.get_edited()
	item.get_metadata(0)[&"checked"] = item.is_checked(0)
	item.clear_custom_color(0) if item.is_checked(0) else item.set_custom_color(0, Constants.DIMMED_RESULT_COLOR)
	_validate()

func _chosen() -> Array:
	return plan[&"hits"].filter(func(hit: Dictionary) -> bool: return hit[&"checked"])

func _validate():
	var error: String = Rename.check_name(plan, name_edit.text)
	get_ok_button().disabled = not error.is_empty() or _chosen().is_empty()
	status_label.text = error if not error.is_empty() else "%d of %d places will change. Open scripts and scenes are saved as part of this." % [_chosen().size(), plan[&"hits"].size()]

func _apply():
	var word: String = plan[&"word"]
	var new_name: String = name_edit.text
	var by_file: Dictionary = {}
	for hit: Dictionary in _chosen():
		if not by_file.has(hit[&"path"]):
			by_file[hit[&"path"]] = []
		by_file[hit[&"path"]].append(hit)

	# Scenes get rewritten on disk, so anything unsaved in the editor has to be saved first.
	_save_everything()
	if _list_changed():
		ProjectFiles.toast("Saving added places to the list. Check it, then press Rename again.")
		name_edit.text = new_name
		_validate()
		popup_centered(size)
		return
	if split_view and not split_view.unsaved_status().is_empty() and by_file.has(split_view.path):
		ProjectFiles.toast("Save or close the split view first, it has unsaved edits to a file being renamed.")
		return

	# Work out every new text before writing anything.
	var changes: Dictionary = {}
	for path: String in by_file:
		var before: String = Rename.read_text(path)
		var after: String = Rename.replaced(before, by_file[path], word, new_name)
		if after.is_empty():
			ProjectFiles.toast("Nothing renamed: %s changed since the list was made. Try again." % path.get_file())
			return
		changes[path] = [before, after]
	var failed: PackedStringArray = _write(changes, 1)
	last_rename = changes
	if failed.is_empty():
		ProjectFiles.toast("Renamed '%s' to '%s' in %d file%s. Open Rename again to undo it." % [word, new_name, changes.size(), "" if changes.size() == 1 else "s"])
	else:
		ProjectFiles.toast("Couldn't write: %s. Use Rename > Undo last rename to put the rest back." % ", ".join(failed))

# Saving can write values and connections that weren't in the files when the list was made.
# Refills the list if so, keeping the ticks you chose.
func _list_changed() -> bool:
	var fresh: Dictionary = Rename.plan(request[0], request[1], request[2].text.split("\n"), request[3], request[4])
	if fresh.has(&"error"):
		return false
	var old: Dictionary = {}
	for hit: Dictionary in plan[&"hits"]:
		old[[hit[&"path"], hit.get(&"section", str(hit[&"line"])), hit[&"text"], hit[&"column"]]] = hit[&"checked"]
	var added: bool = false
	for hit: Dictionary in fresh[&"hits"]:
		var key: Array = [hit[&"path"], hit.get(&"section", str(hit[&"line"])), hit[&"text"], hit[&"column"]]
		if old.has(key):
			hit[&"checked"] = old[key]
		else:
			added = true
	plan = fresh
	if added:
		_fill()
	return added

func undo():
	_save_everything()
	var back: Dictionary = {}
	var skipped: PackedStringArray = []
	for path: String in last_rename:
		# Only files still exactly as the rename left them, so later work is never overwritten.
		if Rename.read_text(path) == last_rename[path][1]:
			back[path] = [last_rename[path][1], last_rename[path][0]]
		else:
			skipped.append(path.get_file())
	skipped.append_array(_write(back, 1))
	last_rename = {}
	ProjectFiles.toast("Rename undone." if skipped.is_empty() else "Rename undone, except files changed since: %s" % ", ".join(skipped))

func _save_everything():
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	if script_editor.has_method(&"save_all_scripts"):
		script_editor.call(&"save_all_scripts")
	EditorInterface.save_all_scenes()

# Puts changes[path][index] into each file and tells the editor. Returns the files that failed.
func _write(changes: Dictionary, index: int) -> PackedStringArray:
	var failed: PackedStringArray = []
	var open_scenes: PackedStringArray = EditorInterface.get_open_scenes()
	var file_system: EditorFileSystem = EditorInterface.get_resource_filesystem()
	var paths: Array = changes.keys()
	paths.sort_custom(func(a: String, b: String) -> bool: return a.get_extension() == "gd" and b.get_extension() != "gd")
	for path: String in paths:
		var text: String = changes[path][index]
		if not Rename.write_text(path, text):
			failed.append(path.get_file())
			continue
		file_system.update_file(path)
		if path.get_extension() == "gd":
			var source: String = text.replace("\r\n", "\n")
			var code_edit: CodeEdit = UiUtils.code_edit_for(path)
			if code_edit and code_edit.text != source:
				_replace_lines(code_edit, source.split("\n"))
				code_edit.tag_saved_version()
			if ResourceLoader.has_cached(path):
				var script: Script = load(path)
				script.source_code = source
				script.reload(true)
		elif path.get_extension() == "tres" and ResourceLoader.has_cached(path):
			# Into the loaded copy, or its next save would drop the renamed value.
			ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	for path: String in paths:
		if open_scenes.has(path):
			EditorInterface.reload_scene_from_path(path)
	return failed

# Only the lines that differ, as one undo step, so folds, bookmarks and the caret stay put.
func _replace_lines(code_edit: CodeEdit, lines: PackedStringArray):
	code_edit.begin_complex_operation()
	for i: int in mini(lines.size(), code_edit.get_line_count()):
		if code_edit.get_line(i) != lines[i]:
			code_edit.set_line(i, lines[i])
	code_edit.end_complex_operation()
