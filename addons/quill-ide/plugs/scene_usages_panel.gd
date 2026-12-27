@tool
extends VBoxContainer

## The scenes and nodes that use the script you're looking at. Click one to open it.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const SceneFile = preload("res://addons/quill-ide/plugs/scene_file.gd")

var header_label: Label
var toggle_btn: Button
var items_tree: Tree
var expanded: bool = true
var script_path: String = ""
var count: int = 0

func init(header_style_normal: StyleBox, header_style_hover: StyleBox, header_style_pressed: StyleBox):
	name = Constants.SCENE_USAGES_NAME
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var header: HBoxContainer = HBoxContainer.new()
	header.custom_minimum_size.y = Constants.SECTION_HEADER_HEIGHT
	add_child(header)

	header_label = Label.new()
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_label.add_theme_font_size_override("font_size", Constants.SECTION_FONT_SIZE)
	header.add_child(header_label)

	toggle_btn = Button.new()
	toggle_btn.custom_minimum_size.x = Constants.SMALL_BUTTON_WIDTH
	toggle_btn.add_theme_stylebox_override("normal", header_style_normal)
	toggle_btn.add_theme_stylebox_override("hover", header_style_hover)
	toggle_btn.add_theme_stylebox_override("pressed", header_style_pressed)
	toggle_btn.pressed.connect(func():
		expanded = not expanded
		_update_size())
	header.add_child(toggle_btn)

	items_tree = Tree.new()
	items_tree.hide_root = true
	items_tree.allow_reselect = true
	items_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items_tree.item_selected.connect(_on_item_selected)
	add_child(items_tree)
	_update_size()

func show_script(path: String):
	script_path = path
	refresh()

func refresh():
	if not items_tree:
		return
	items_tree.clear()
	var root: TreeItem = items_tree.create_item()
	count = 0
	if not script_path.is_empty() and not script_path.contains(Constants.SUB_RESOURCE_MARKER):
		for usage: Dictionary in SceneFile.users_of(script_path):
			var item: TreeItem = items_tree.create_item(root)
			item.set_text(0, "%s  ›  %s" % [usage[&"scene"].get_file(), usage[&"label"]])
			item.set_tooltip_text(0, "%s\n%s" % [usage[&"scene"], usage[&"node"]])
			item.set_metadata(0, usage)
			count += 1
			if count >= Constants.SCENE_USAGES_LIMIT:
				break
	_update_size()

func _update_size():
	header_label.text = "Used in scenes (%d)" % count
	items_tree.visible = expanded and count > 0
	toggle_btn.visible = count > 0
	toggle_btn.text = "Hide" if expanded else "Show"
	custom_minimum_size.y = Constants.SCENE_USAGES_MAX_HEIGHT if items_tree.visible else Constants.SECTION_HEADER_HEIGHT

func _on_item_selected():
	var item: TreeItem = items_tree.get_selected()
	if item and item.get_metadata(0) != null:
		ProjectFiles.open_scene_node(item.get_metadata(0)[&"scene"], item.get_metadata(0)[&"node"])
