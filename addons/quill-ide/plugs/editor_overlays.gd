@tool
extends RefCounted

## Puts sticky scroll and change markers on every script editor, and remembers where you last
## typed.

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")
const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const StickyScroll = preload("res://addons/quill-ide/plugs/sticky_scroll.gd")
const GitMarkers = preload("res://addons/quill-ide/plugs/git_markers.gd")

var settings_manager: QuillSettingsManager
# Instance id of each hooked CodeEdit -> [sticky, markers].
var attached: Dictionary = {}
var last_edit: Dictionary = {}
# A deferred attach can still arrive after cleanup().
var active: bool = true

func init(settings_mgr: QuillSettingsManager):
	settings_manager = settings_mgr
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	var tree: SceneTree = EditorInterface.get_base_control().get_tree()
	tree.node_added.connect(_on_node_added)
	script_editor.editor_script_changed.connect(_on_script_changed)
	for code_edit: Node in script_editor.find_children("*", "CodeEdit", true, false):
		_attach(code_edit.get_instance_id())

func cleanup():
	active = false
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	var tree: SceneTree = EditorInterface.get_base_control().get_tree()
	if tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)
	if script_editor.editor_script_changed.is_connected(_on_script_changed):
		script_editor.editor_script_changed.disconnect(_on_script_changed)
	for id: int in attached:
		var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
		if not code_edit:
			continue
		for overlay: Control in attached[id]:
			_disconnect_all(code_edit, overlay)
			UiUtils.free_node(overlay)
		for connection: Dictionary in code_edit.text_changed.get_connections():
			if connection[&"callable"].get_object() == self:
				code_edit.text_changed.disconnect(connection[&"callable"])
	attached.clear()

func _disconnect_all(code_edit: CodeEdit, target: Object):
	for signal_name: StringName in [&"draw", &"text_changed", &"caret_changed", &"gui_input"]:
		for connection: Dictionary in code_edit.get_signal_connection_list(signal_name):
			if connection[&"callable"].get_object() == target:
				code_edit.disconnect(signal_name, connection[&"callable"])

func handle_settings_change():
	for id: int in attached:
		if instance_from_id(id):
			_apply_settings(attached[id])
	_on_script_changed(null)

## Reads the committed version again for every open script, e.g. after a save.
func refresh_markers():
	for id: int in attached:
		var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
		if code_edit:
			attached[id][1].fetch(_path_of(code_edit))

## Back to the last place you typed.
func go_to_last_edit():
	if last_edit.is_empty() or not ResourceLoader.exists(last_edit[&"path"]):
		ProjectFiles.toast("Nothing edited yet this session.")
		return
	ProjectFiles.open_script_at(last_edit[&"path"], last_edit[&"line"], last_edit[&"column"])

func _on_node_added(node: Node):
	if node is CodeEdit and EditorInterface.get_script_editor().is_ancestor_of(node):
		# Deferred: the editor is still being built.
		_attach.call_deferred(node.get_instance_id())

func _attach(id: int):
	var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
	if not active or not code_edit or not code_edit.is_inside_tree() or attached.has(id):
		return
	# The split pane's editor is ours and gets neither.
	var split: Node = code_edit.get_parent()
	while split:
		if split.name == Constants.SPLIT_PANE_NAME:
			return
		split = split.get_parent()
	for stale: StringName in [Constants.STICKY_NAME, Constants.GIT_MARKERS_NAME]:
		UiUtils.free_named(code_edit, stale)
	var markers: Control = GitMarkers.new()
	markers.setup(code_edit)
	code_edit.add_child(markers)
	var sticky: Control = StickyScroll.new()
	sticky.setup(code_edit)
	code_edit.add_child(sticky)
	attached[id] = [sticky, markers]
	code_edit.text_changed.connect(_on_text_changed.bind(id))
	_apply_settings(attached[id])
	markers.fetch.call_deferred(_path_of(code_edit))

func _apply_settings(overlays: Array):
	overlays[0].enabled = settings_manager.sticky_scroll
	overlays[0].cache_key = []
	overlays[0].refresh()
	overlays[1].enabled = settings_manager.git_markers
	overlays[1]._diff()

func _on_script_changed(_script: Script):
	var code_edit: CodeEdit = UiUtils.current_code_edit()
	if not code_edit:
		return
	_attach(code_edit.get_instance_id())
	if attached.has(code_edit.get_instance_id()):
		attached[code_edit.get_instance_id()][1].fetch(_path_of(code_edit))

func _path_of(code_edit: CodeEdit) -> String:
	var scripts: Array[Script] = EditorInterface.get_script_editor().get_open_scripts()
	var editors: Array[ScriptEditorBase] = UiUtils.open_script_editors()
	for i: int in mini(scripts.size(), editors.size()):
		if editors[i].get_base_editor() == code_edit:
			return scripts[i].resource_path
	return ""

func _on_text_changed(id: int):
	var code_edit: CodeEdit = instance_from_id(id) as CodeEdit
	if not code_edit or not code_edit.has_focus():
		return
	var path: String = _path_of(code_edit)
	if not path.is_empty():
		last_edit = { &"path": path, &"line": code_edit.get_caret_line(), &"column": code_edit.get_caret_column() }
