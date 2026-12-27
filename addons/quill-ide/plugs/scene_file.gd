@tool
extends RefCounted

## Reads .tscn / .tres as text (nothing gets loaded or instanced) to find which nodes use a script.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")

# "scene|script" -> [modified time, users]: reading every scene on each tab switch is slow.
static var cache: Dictionary = {}

## [{ scene, node, label }] for every node whose script is script_path.
static func users_of(script_path: String) -> Array[Dictionary]:
	var users: Array[Dictionary] = []
	var uid: String = uid_of(script_path)
	for path: String in ProjectFiles.find_files(["tscn"], true):
		var key: String = path + "|" + script_path
		var time: int = FileAccess.get_modified_time(path)
		if cache.has(key) and cache[key][0] == time:
			users.append_array(cache[key][1])
			continue
		var mine: Array[Dictionary] = []
		cache[key] = [time, mine]
		var text: String = FileAccess.get_file_as_string(path)
		if not text.contains("\"%s\"" % script_path) and (uid.is_empty() or not text.contains(uid)):
			continue
		for block: Dictionary in blocks(text.split("\n"), script_path, uid):
			if block[&"uses_script"] and not block[&"node"].is_empty():
				mine.append({ &"scene": path, &"node": block[&"node"], &"label": block[&"name"] })
		users.append_array(mine)
	return users

static func uid_of(script_path: String) -> String:
	var id: int = ResourceLoader.get_resource_uid(script_path)
	return "" if id == ResourceUID.INVALID_ID else ResourceUID.id_to_text(id)

## The [node], [resource] and [sub_resource] sections of a scene or resource file:
## [{ start, end, node, name, uses_script }] with end exclusive. node is "" for a resource.
static func blocks(lines: PackedStringArray, script_path: String, uid: String, depth: int = 0) -> Array[Dictionary]:
	var attribute: RegEx = RegEx.create_from_string("(\\w+)=\"([^\"]*)\"")
	var script_id: String = ""
	# ext_resource id -> path, for the scenes that nodes are instances of.
	var externals: Dictionary = {}
	var found: Array[Dictionary] = []
	var block: Dictionary = {}
	for i: int in lines.size():
		var line: String = lines[i].trim_suffix("\r")
		if line.begins_with("["):
			if not block.is_empty():
				block[&"end"] = i
				block = {}
			var values: Dictionary = {}
			for match: RegExMatch in attribute.search_all(line):
				values[match.get_string(1)] = match.get_string(2)
			if line.begins_with("[ext_resource "):
				externals[values.get("id", "")] = values.get("path", "")
				if values.get("path", "") == script_path or (not uid.is_empty() and values.get("uid", "") == uid):
					script_id = values.get("id", "")
			elif line.begins_with("[node ") or line.begins_with("[resource]") or line.begins_with("[sub_resource "):
				var node: String = ""
				if line.begins_with("[node "):
					var parent: String = values.get("parent", "")
					node = "." if parent.is_empty() else (values.get("name", "") if parent == "." else parent + "/" + values.get("name", ""))
				block = { &"start": i, &"end": lines.size(), &"node": node, &"name": values.get("name", ""), &"uses_script": false }
				var instance: int = line.find("instance=ExtResource(\"")
				if instance != -1:
					var id: String = line.substr(instance).get_slice("\"", 1)
					block[&"uses_script"] = _root_uses(externals.get(id, ""), script_path, uid, depth + 1)
				found.append(block)
		elif not block.is_empty() and line.begins_with("script = "):
			# Its own script replaces whatever the instanced scene had.
			block[&"uses_script"] = not script_id.is_empty() and line == "script = ExtResource(\"%s\")" % script_id
	return found

# Whether the root node of an instanced scene runs the script.
static func _root_uses(scene_path: String, script_path: String, uid: String, depth: int) -> bool:
	if depth > 8 or scene_path.get_extension() != "tscn" or not FileAccess.file_exists(scene_path):
		return false
	for block: Dictionary in blocks(FileAccess.get_file_as_string(scene_path).split("\n"), script_path, uid, depth):
		if block[&"node"] == ".":
			return block[&"uses_script"]
	return false
