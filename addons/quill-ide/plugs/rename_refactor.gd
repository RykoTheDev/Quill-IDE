@tool
extends RefCounted

## Works out every place a rename touches, and applies the chosen ones. No UI here.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const CodeScanner = preload("res://addons/quill-ide/plugs/code_scanner.gd")
const Definitions = preload("res://addons/quill-ide/plugs/definitions.gd")
const SymbolParser = preload("res://addons/quill-ide/plugs/symbol_parser.gd")
const SceneFile = preload("res://addons/quill-ide/plugs/scene_file.gd")

const RESERVED: PackedStringArray = [
	"if", "elif", "else", "for", "while", "match", "when", "break", "continue", "pass", "return",
	"class", "class_name", "extends", "is", "in", "as", "self", "super", "signal", "func", "static",
	"const", "enum", "var", "breakpoint", "preload", "await", "yield", "assert", "void", "PI", "TAU",
	"INF", "NAN", "true", "false", "null", "not", "and", "or", "int", "float", "bool", "String",
]

# Called by the engine, or part of how Object works. Virtuals aren't all in ClassDB's lookups.
const ENGINE_CALLBACKS: PackedStringArray = [
	"_init", "_static_init", "_notification", "_get", "_set", "_get_property_list", "_to_string",
	"_property_can_revert", "_property_get_revert", "_validate_property", "_iter_init",
	"_iter_next", "_iter_get",
]

## { error } or { word, local, scope, home, hits: [{ path, line, column, text, checked, note }] }
## line_of_caret is in script_path.
static func plan(word: String, script_path: String, lines: PackedStringArray, line_of_caret: int, column_of_caret: int = -1) -> Dictionary:
	var symbols: Array[Dictionary] = SymbolParser.parse(lines)
	var scope: PackedInt32Array = Definitions.local_range(lines, symbols, word, line_of_caret)
	var include_addons: bool = script_path.begins_with(Constants.ADDONS_DIR)
	var hits: Array[Dictionary] = []

	var code: PackedStringArray = CodeScanner.code_lines(lines)
	# The mention under the caret decides: "self.name" is the member even beside a local "name".
	var on_object: bool = false
	for found: Dictionary in CodeScanner.find(lines, word):
		if found[&"line"] != line_of_caret:
			continue
		if column_of_caret == -1 or (column_of_caret >= found[&"column"] and column_of_caret <= found[&"column"] + word.length()):
			on_object = code[line_of_caret].substr(0, found[&"column"]).ends_with(".")
			break
	if not scope.is_empty() and not on_object:
		for found: Dictionary in CodeScanner.find(lines, word):
			if found[&"line"] < scope[0] or found[&"line"] > scope[1]:
				continue
			if code[found[&"line"]].substr(0, found[&"column"]).ends_with("."):
				continue
			_add_script_hit(hits, script_path, lines, found, word, false)
		return { &"word": word, &"local": true, &"scope": scope, &"home": script_path, &"hits": hits }

	var members: Array[Dictionary] = Definitions.find_members(word, script_path, include_addons)
	if members.is_empty():
		return { &"error": "'%s' isn't declared in this project's scripts, so it can't be renamed." % word }
	for member: Dictionary in members:
		if member[&"kind"] == SymbolParser.KIND_CLASS_NAME:
			return { &"error": "Renaming a class_name isn't supported." }
		if _is_engine_member(member[&"path"], word):
			return { &"error": "'%s' belongs to the engine; renaming it would stop Godot calling it." % word }

	var declaring: Dictionary = {}
	for member: Dictionary in members:
		declaring[member[&"path"]] = true
	# The script you're in if it declares it, else the first one that does.
	var home: String = script_path if declaring.has(script_path) else members[0][&"path"]
	# If that only overrides it, the rename belongs to the base that declares it first.
	for base: String in _base_scripts(home):
		if declaring.has(base):
			home = base
	# Scripts extending it share the name, overrides included.
	var family: Dictionary = { home: true }
	for path: String in ProjectFiles.find_files(["gd"], include_addons):
		if _base_scripts(path).has(home):
			family[path] = true

	var exported: bool = false
	var is_signal: bool = false
	var is_func: bool = false
	for symbol: Dictionary in SymbolParser.parse(CodeScanner.current_lines(home)):
		if symbol[&"name"] == word:
			exported = exported or symbol[&"exported"]
			is_func = is_func or symbol[&"kind"] == SymbolParser.KIND_FUNC
			is_signal = is_signal or symbol[&"kind"] == SymbolParser.KIND_SIGNAL

	# "%name" is a node only where a value can start; "a%name" is a remainder.
	var node_path: RegEx = RegEx.create_from_string("(\\$|(^|[\\s(\\[{=,:])%)[\\w/]*$")
	var key_before: RegEx = RegEx.create_from_string("[{,]\\s*$")
	var key_after: RegEx = RegEx.create_from_string("^\\s*=(?!=)")
	for path: String in ProjectFiles.find_files(["gd"], include_addons):
		var text_lines: PackedStringArray = CodeScanner.current_lines(path)
		var text_code: PackedStringArray = CodeScanner.code_lines(text_lines)
		var other: bool = declaring.has(path) and not family.has(path)
		for found: Dictionary in CodeScanner.find(text_lines, word):
			_add_script_hit(hits, path, text_lines, found, word, other)
			if found[&"kind"] != CodeScanner.Kind.CODE:
				continue
			var before: String = text_lines[found[&"line"]].substr(0, found[&"column"])
			if key_before.search(before) and key_after.search(text_lines[found[&"line"]].substr(found[&"column"] + word.length())):
				hits.back()[&"checked"] = false
				hits.back()[&"note"] = "a dictionary key"
			if node_path.search(before):
				hits.back()[&"checked"] = false
				hits.back()[&"note"] = "part of a node path"

	for path: String in ProjectFiles.find_files(["tscn", "tres"], include_addons):
		var text_lines: PackedStringArray = read_text(path).split("\n")
		# Node path -> whether that node runs one of the family's scripts.
		var nodes: Dictionary = {}
		var property: RegEx = RegEx.create_from_string("^%s\\b(?= = )" % word)
		for member_path: String in family:
			for block: Dictionary in SceneFile.blocks(text_lines, member_path, SceneFile.uid_of(member_path)):
				nodes[block[&"node"]] = nodes.get(block[&"node"], false) or block[&"uses_script"]
				if not exported:
					continue
				for i: int in range(block[&"start"] + 1, block[&"end"]):
					if property.search(text_lines[i]) and not _has_hit(hits, path, i):
						hits.append(_hit(path, i, 0, text_lines[i], false, "saved value, but the node may use another script"))
					if property.search(text_lines[i]) and block[&"uses_script"]:
						_confirm_hit(hits, path, i, "saved value")
		if is_signal or is_func:
			_add_connections(hits, path, text_lines, word, is_signal, nodes)

	# The scripts whose classes hold the member: nothing in them may already use the new name.
	var related: PackedStringArray = _base_scripts(home)
	related.append_array(PackedStringArray(family.keys()))
	for hit: Dictionary in hits:
		hit[&"section"] = _section(hit)
	return { &"word": word, &"local": false, &"scope": PackedInt32Array(), &"home": home, &"related": related, &"hits": hits }

# What a hit belongs to, so it's still recognised after saving moves lines: the [header] above it in
# a scene or resource, else the line number.
static func _section(hit: Dictionary) -> String:
	if hit[&"path"].get_extension() == "gd":
		return str(hit[&"line"])
	var lines: PackedStringArray = read_text(hit[&"path"]).split("\n")
	for i: int in range(mini(hit[&"line"], lines.size() - 1), -1, -1):
		if lines[i].begins_with("["):
			return lines[i].strip_edges()
	return ""

# A connection is only ours if the node on the renamed side runs one of the family's scripts.
static func _add_connections(hits: Array[Dictionary], path: String, lines: PackedStringArray, word: String, is_signal: bool, nodes: Dictionary):
	var attribute: RegEx = RegEx.create_from_string("\\b(signal|from|to|method)=\"([^\"]*)\"")
	var wanted: String = "signal" if is_signal else "method"
	var side: String = "from" if is_signal else "to"
	for i: int in lines.size():
		if not lines[i].begins_with("[connection "):
			continue
		var values: Dictionary = {}
		for found: RegExMatch in attribute.search_all(lines[i]):
			values[found.get_string(1)] = found
		if not values.has(wanted) or values[wanted].get_string(2) != word:
			continue
		var node: String = values[side].get_string(2) if values.has(side) else ""
		var ours: bool = nodes.get(node, false)
		hits.append(_hit(path, i, values[wanted].get_start(2), lines[i], ours, "scene connection" if ours else "connection on a node that may use another script"))

static func _has_hit(hits: Array[Dictionary], path: String, line: int) -> bool:
	return hits.any(func(hit: Dictionary) -> bool: return hit[&"path"] == path and hit[&"line"] == line)

static func _confirm_hit(hits: Array[Dictionary], path: String, line: int, note: String):
	for hit: Dictionary in hits:
		if hit[&"path"] == path and hit[&"line"] == line:
			hit[&"checked"] = true
			hit[&"note"] = note

# The scripts this one extends, nearest first.
static func _base_scripts(path: String) -> PackedStringArray:
	var bases: PackedStringArray = []
	var script: Script = load(path) as Script if ResourceLoader.exists(path) else null
	while script and script.get_base_script():
		script = script.get_base_script()
		bases.append(script.resource_path)
	return bases

static func _add_script_hit(hits: Array[Dictionary], path: String, lines: PackedStringArray, found: Dictionary, word: String, other_declares: bool):
	var note: String = ""
	var checked: bool = true
	if found[&"kind"] == CodeScanner.Kind.STRING:
		note = "in a string"
		checked = false
	elif found[&"kind"] == CodeScanner.Kind.COMMENT:
		note = "in a comment"
		checked = false
	elif other_declares:
		note = "this script declares its own '%s'" % word
		checked = false
	hits.append(_hit(path, found[&"line"], found[&"column"], lines[found[&"line"]], checked, note))

static func _hit(path: String, line: int, column: int, text: String, checked: bool, note: String) -> Dictionary:
	return { &"path": path, &"line": line, &"column": column, &"text": text.strip_edges(), &"checked": checked, &"note": note }

static func _is_engine_member(path: String, word: String) -> bool:
	if ENGINE_CALLBACKS.has(word):
		return true
	if not ResourceLoader.exists(path):
		return false
	var script: Script = load(path) as Script
	return script != null and _class_has(script.get_instance_base_type(), word)

static func _class_has(base: StringName, word: String) -> bool:
	# A script that doesn't parse has no base to ask about.
	if not ClassDB.class_exists(base):
		return false
	if ClassDB.class_has_signal(base, word):
		return true
	# The list includes virtuals such as _ready, which class_has_method() doesn't.
	for method: Dictionary in ClassDB.class_get_method_list(base):
		if method["name"] == word:
			return true
	for property: Dictionary in ClassDB.class_get_property_list(base):
		if property["name"] == word:
			return true
	return false

## Why new_name can't be used, or "". found_plan is what plan() returned.
static func check_name(found_plan: Dictionary, new_name: String) -> String:
	var word: String = found_plan[&"word"]
	if new_name == word:
		return "That's the current name."
	if not new_name.is_valid_identifier() or RESERVED.has(new_name):
		return "'%s' isn't a usable name." % new_name

	if found_plan[&"local"]:
		# Only this function matters: taken if it already uses the new name on its own.
		var lines: PackedStringArray = CodeScanner.current_lines(found_plan[&"home"])
		var scope: PackedInt32Array = found_plan[&"scope"]
		var code: PackedStringArray = CodeScanner.code_lines(lines)
		for found: Dictionary in CodeScanner.find(lines, new_name):
			if found[&"line"] >= scope[0] and found[&"line"] <= scope[1] and found[&"kind"] == CodeScanner.Kind.CODE and not code[found[&"line"]].substr(0, found[&"column"]).ends_with("."):
				return "This function already uses '%s'." % new_name
		return ""

	for path: String in found_plan[&"related"]:
		var symbols: Array[Dictionary] = SymbolParser.parse(CodeScanner.current_lines(path))
		for symbol: Dictionary in symbols:
			var parent: int = symbol[&"parent"]
			if symbol[&"name"] == new_name and (parent == -1 or symbols[parent][&"kind"] != SymbolParser.KIND_FUNC):
				return "%s already declares '%s'." % [path.get_file(), new_name]
		if _is_engine_member(path, new_name):
			return "'%s' is already taken by the engine." % new_name

	# A local of that name would take over the renamed member.
	var files: Dictionary = {}
	for hit: Dictionary in found_plan[&"hits"]:
		if hit[&"path"].get_extension() == "gd":
			if not files.has(hit[&"path"]):
				files[hit[&"path"]] = []
			files[hit[&"path"]].append(hit[&"line"])
	for path: String in files:
		var lines: PackedStringArray = CodeScanner.current_lines(path)
		# Most files never mention it, and need no closer look.
		if CodeScanner.find(lines, new_name).is_empty():
			continue
		var code: PackedStringArray = CodeScanner.code_lines(lines)
		var symbols: Array[Dictionary] = SymbolParser.parse(lines)
		# One look per function, however many hits it holds.
		for symbol: Dictionary in symbols:
			if symbol[&"kind"] != SymbolParser.KIND_FUNC:
				continue
			for line: int in files[path]:
				if line >= symbol[&"line"] and line <= symbol[&"end_line"]:
					if not Definitions.local_range(lines, [symbol], new_name, line, code).is_empty():
						return "%s has a local '%s' where '%s' is used." % [path.get_file(), new_name, word]
					break
	return ""

## The file exactly as stored: line endings stay as they are.
static func read_text(path: String) -> String:
	return FileAccess.get_file_as_bytes(path).get_string_from_utf8()

## Replaces word at each hit. Empty string if any hit no longer matches the text.
static func replaced(text: String, hits: Array, word: String, new_name: String) -> String:
	var lines: PackedStringArray = text.split("\n")
	var ordered: Array = hits.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a[&"line"] > b[&"line"] if a[&"line"] != b[&"line"] else a[&"column"] > b[&"column"])
	for hit: Dictionary in ordered:
		if hit[&"line"] >= lines.size() or lines[hit[&"line"]].substr(hit[&"column"], word.length()) != word:
			return ""
		var line: String = lines[hit[&"line"]]
		lines[hit[&"line"]] = line.substr(0, hit[&"column"]) + new_name + line.substr(hit[&"column"] + word.length())
	return "\n".join(lines)

static func write_text(path: String, text: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(text.to_utf8_buffer())
	var ok: bool = file.get_error() == OK
	file.close()
	return ok
