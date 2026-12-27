@tool
extends PanelContainer

## Shown over the right or bottom edge of the code while a script tab is being dragged.
## Dropping the tab there opens its script in the split view.

const Constants = preload("res://addons/quill-ide/plugs/constants.gd")

signal dropped(tab_index: int, vertical: bool)

var tab_container: TabContainer
var vertical: bool = false
var enabled: bool = true

func setup(container: TabContainer, is_vertical: bool):
	tab_container = container
	vertical = is_vertical
	name = Constants.DROP_ZONE_NAME + ("Bottom" if vertical else "Right")
	visible = false
	var label: Label = Label.new()
	label.text = "Split below" if vertical else "Split right"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	modulate.a = Constants.DROP_ZONE_ALPHA

func _notification(what: int):
	if what == NOTIFICATION_DRAG_BEGIN:
		if not enabled or _tab_of(get_viewport().gui_get_drag_data()) == -1 or not is_instance_valid(tab_container) or not tab_container.is_visible_in_tree():
			return
		var rect: Rect2 = tab_container.get_global_rect()
		var share: float = Constants.DROP_ZONE_SHARE
		if vertical:
			position = Vector2(rect.position.x, rect.end.y - rect.size.y * share)
			size = Vector2(rect.size.x * (1.0 - share), rect.size.y * share)
		else:
			position = Vector2(rect.end.x - rect.size.x * share, rect.position.y)
			size = Vector2(rect.size.x * share, rect.size.y)
		# Deferred: reordering now makes Godot skip the other zone's notification.
		move_to_front.call_deferred()
		visible = true
	elif what == NOTIFICATION_DRAG_END:
		visible = false

# The tab index a drag carries, or -1 if it isn't one of the script tabs.
func _tab_of(data: Variant) -> int:
	if not data is Dictionary or not is_instance_valid(tab_container):
		return -1
	var index: int = data.get("tabc_element", data.get("tab_index", -1))
	var source: Node = get_node_or_null(NodePath(data.get("from_path", "")))
	if source != tab_container and source != tab_container.get_tab_bar():
		return -1
	return index

func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return _tab_of(data) != -1

func _drop_data(_at: Vector2, data: Variant):
	visible = false
	dropped.emit.call_deferred(_tab_of(data), vertical)
