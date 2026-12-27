@tool
extends RefCounted

## Finds where a name is declared, and what kind of thing the name under the caret is.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const Constants = preload("res://addons/quill-ide/plugs/constants.gd")
const CodeScanner = preload("res://addons/quill-ide/plugs/code_scanner.gd")
const SymbolParser = preload("res://addons/quill-ide/plugs/symbol_parser.gd")

## The identifier at the caret: { word, column, qualifier } where qualifier is X in "X.word".
static func word_at(code_edit: CodeEdit) -> Dictionary:
	var text: String = code_edit.get_line(code_edit.get_caret_line())
	var start: int = code_edit.get_caret_column()
	var end: int = start
	var letter: RegEx = RegEx.create_from_string("\\w")
	while start > 0 and letter.search(text[start - 1]):
		start -= 1
	while end < text.length() and letter.search(text[end]):
		end += 1
	var word: String = text.substr(start, end - start)
	if not word.is_valid_identifier():
		return {}
	var before: RegExMatch = RegEx.create_from_string("(\\w+)\\.$").search(text.substr(0, start))
	return { &"word": word, &"column": start, &"qualifier": before.get_string(1) if before else "" }

## [first, last] lines of the function at `line` if word is a local or parameter of it, else empty.
static func local_range(lines: PackedStringArray, symbols: Array[Dictionary], word: String, line: int, code: PackedStringArray = []) -> PackedInt32Array:
	if code.is_empty():
		code = CodeScanner.code_lines(lines)
	var declared: RegEx = RegEx.create_from_string("(^|;|:)\\s*(var|const|for)\\s+%s\\b" % word)
	var token: RegEx = RegEx.create_from_string("\\w+|\\S")
	for symbol: Dictionary in symbols:
		if symbol[&"kind"] != SymbolParser.KIND_FUNC or line < symbol[&"line"] or line > symbol[&"end_line"]:
			continue
		# The signature runs to the first ":" outside the brackets.
		var depth: int = 0
		var opened: bool = false
		var in_signature: bool = true
		# True where a parameter name comes next: after "(" or "," of the outer brackets.
		var naming: bool = false
		for i: int in range(symbol[&"line"], symbol[&"end_line"] + 1):
			var body: String = code[i]
			if in_signature:
				body = ""
				for found: RegExMatch in token.search_all(code[i]):
					var text: String = found.get_string()
					if naming and text == word:
						return PackedInt32Array([symbol[&"line"], symbol[&"end_line"]])
					naming = false
					if text == "(" or text == "[" or text == "{":
						depth += 1
						opened = true
						naming = depth == 1 and text == "("
					elif text == ")" or text == "]" or text == "}":
						depth -= 1
					elif text == ",":
						naming = depth == 1
					elif text == ":" and depth == 0 and opened:
						in_signature = false
						body = code[i].substr(found.get_end())
						break
			if declared.search(body):
				return PackedInt32Array([symbol[&"line"], symbol[&"end_line"]])
	return PackedInt32Array()

## The script a "Name." prefix refers to: a class_name or an autoload.
static func script_for_qualifier(qualifier: String) -> String:
	if qualifier.is_empty():
		return ""
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry["class"] == qualifier:
			return entry["path"]
	var autoload: String = str(ProjectSettings.get_setting("autoload/" + qualifier, "")).trim_prefix("*")
	if autoload.begins_with("uid://"):
		autoload = ResourceUID.get_id_path(ResourceUID.text_to_id(autoload))
	return autoload if autoload.ends_with(".gd") else ""

## Declarations of word that are members (not locals), [{ path, line, end_line, kind }].
## The preferred script comes first.
static func find_members(word: String, preferred: String, include_addons: bool) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var paths: Array = Array(ProjectFiles.find_files(["gd"], include_addons))
	if paths.has(preferred):
		paths.erase(preferred)
		paths.push_front(preferred)
	for path: String in paths:
		var symbols: Array[Dictionary] = SymbolParser.parse(CodeScanner.current_lines(path))
		for symbol: Dictionary in symbols:
			if symbol[&"name"] != word:
				continue
			var parent: int = symbol[&"parent"]
			if parent != -1 and symbols[parent][&"kind"] == SymbolParser.KIND_FUNC:
				continue
			found.append({ &"path": path, &"line": symbol[&"line"], &"end_line": symbol[&"end_line"], &"kind": symbol[&"kind"] })
	return found
