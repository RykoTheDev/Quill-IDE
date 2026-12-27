@tool
extends RefCounted

## Every whole-word mention of a name in a script, and whether it's code, inside a string, or
## inside a comment. Shared by Find Usages, Rename and Peek.

const ProjectFiles = preload("res://addons/quill-ide/plugs/project_files.gd")
const UiUtils = preload("res://addons/quill-ide/plugs/ui_utils.gd")

enum Kind { CODE, STRING, COMMENT }

## [{ line, column, kind }] in order.
static func find(lines: PackedStringArray, word: String) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var regex: RegEx = RegEx.create_from_string("\\b" + word + "\\b")
	# The quote a string is still open with, carried over lines for triple-quoted ones.
	var quote: String = ""
	for i: int in lines.size():
		var line: String = lines[i]
		var spans: Array = _spans(line, quote)
		quote = spans[1]
		for found: RegExMatch in regex.search_all(line):
			var kind: Kind = Kind.CODE
			for span: Array in spans[0]:
				if found.get_start() >= span[0] and found.get_start() < span[1]:
					kind = span[2]
			hits.append({ &"line": i, &"column": found.get_start(), &"kind": kind })
	return hits

# [[start, end, kind] for each string or comment on the line, quote still open at the end].
static func _spans(line: String, open_quote: String) -> Array:
	var spans: Array = []
	var quote: String = open_quote
	var start: int = 0
	var i: int = 0
	while i < line.length():
		if not quote.is_empty():
			if line[i] == "\\":
				i += 2
				continue
			if line.substr(i, quote.length()) == quote:
				i += quote.length()
				spans.append([start, i, Kind.STRING])
				quote = ""
				continue
			i += 1
			continue
		var c: String = line[i]
		if c == "#":
			spans.append([i, line.length(), Kind.COMMENT])
			break
		if c == "\"" or c == "'":
			var triple: String = c + c + c
			quote = triple if line.substr(i, 3) == triple else c
			start = i
			i += quote.length()
			continue
		i += 1
	if not quote.is_empty():
		spans.append([start, line.length(), Kind.STRING])
		# A plain quote can't run on to the next line.
		if quote.length() == 1:
			quote = ""
	return [spans, quote]

## The script's text as it is now: the editor's if it's open in a tab, else the file's.
static func current_lines(path: String) -> PackedStringArray:
	var code_edit: CodeEdit = UiUtils.code_edit_for(path)
	return code_edit.text.split("\n") if code_edit else ProjectFiles.read_lines(path)

## The lines with strings and comments blanked out, columns unchanged.
static func code_lines(lines: PackedStringArray) -> PackedStringArray:
	var result: PackedStringArray = []
	var quote: String = ""
	for line: String in lines:
		var spans: Array = _spans(line, quote)
		quote = spans[1]
		for span: Array in spans[0]:
			var length: int = mini(span[1], line.length()) - span[0]
			line = line.substr(0, span[0]) + " ".repeat(length) + line.substr(span[0] + length)
		result.append(line)
	return result
