@tool
extends RefCounted

## Small editor UI helpers shared by several features.

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")

# Missing nodes are reported once by the plugin as a toast, so no error here.
static func find_or_null(nodes: Array[Node], index: int = 0) -> Node:
	if index >= nodes.size():
		return null
	return nodes[index]

static func free_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.get_parent():
		node.get_parent().remove_child(node)
	if not node.is_queued_for_deletion():
		node.queue_free()

## Removes a child left behind by an instance that never cleaned up.
static func free_named(parent: Node, node_name: StringName) -> void:
	free_node(parent.get_node_or_null(NodePath(node_name)))

## The CodeEdit of the script editor's current tab, or null.
static func current_code_edit() -> CodeEdit:
	var editor_base: ScriptEditorBase = EditorInterface.get_script_editor().get_current_editor()
	if editor_base and editor_base.get_base_editor() is CodeEdit:
		return editor_base.get_base_editor()
	return null

## Open editors that hold a script, in the same order as ScriptEditor.get_open_scripts().
## get_open_scripts() leaves out text files, so their editors are skipped here too.
static func open_script_editors() -> Array[ScriptEditorBase]:
	var result: Array[ScriptEditorBase] = []
	for editor: ScriptEditorBase in EditorInterface.get_script_editor().get_open_script_editors():
		if editor.get_class() != &"TextEditor":
			result.append(editor)
	return result

## Arrow and page keys for a list that's driven from a filter box.
## accept_empty_submit: swallow Enter even when nothing is selected.
static func navigate_on_list(event: InputEvent, list: ItemList, submit: Callable, accept_empty_submit: bool = false) -> void:
	if event.is_action_pressed(&"ui_text_submit"):
		if accept_empty_submit:
			list.accept_event()
		var index: int = _selected_index(list)
		if index == -1:
			return
		submit.call(index)
		list.accept_event()
	elif event.is_action_pressed(&"ui_down", true):
		var index: int = _selected_index(list)
		if index != list.item_count - 1:
			_move_selection(list, index, 1)
	elif event.is_action_pressed(&"ui_up", true):
		var index: int = _selected_index(list)
		if index > 0:
			_move_selection(list, index, -1)
	elif event.is_action_pressed(&"ui_page_down", true):
		var index: int = _selected_index(list)
		if index != list.item_count - 1:
			_move_selection(list, index, Constants.LIST_PAGE_STEP)
	elif event.is_action_pressed(&"ui_page_up", true):
		var index: int = _selected_index(list)
		if index > 0:
			_move_selection(list, index, -Constants.LIST_PAGE_STEP)
	elif event is InputEventKey and list.item_count > 0 and not list.is_anything_selected():
		list.select(0)

static func _selected_index(list: ItemList) -> int:
	var items: PackedInt32Array = list.get_selected_items()
	return -1 if items.is_empty() else items[0]

static func _move_selection(list: ItemList, index: int, amount: int) -> void:
	list.select(clampi(index + amount, 0, list.item_count - 1))
	list.ensure_current_is_visible()
	list.accept_event()
