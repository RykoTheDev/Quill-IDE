@tool
extends RefCounted

## Line by line diff (Myers), for the change markers.

# Past this many differences the whole middle counts as one changed block.
const MAX_EDITS: int = 1500

## [{ start, count, base_start, base_count }]: lines [start, start + count) of current stand where
## [base_start, base_start + base_count) of base were.
static func hunks(base: PackedStringArray, current: PackedStringArray) -> Array[Dictionary]:
	var head: int = 0
	while head < base.size() and head < current.size() and base[head] == current[head]:
		head += 1
	var tail: int = 0
	while tail < base.size() - head and tail < current.size() - head and base[base.size() - 1 - tail] == current[current.size() - 1 - tail]:
		tail += 1
	var n: int = base.size() - head - tail
	var m: int = current.size() - head - tail
	var result: Array[Dictionary] = []
	if n == 0 and m == 0:
		return result
	var whole: Dictionary = { &"start": head, &"count": m, &"base_start": head, &"base_count": n }
	if n == 0 or m == 0:
		result.append(whole)
		return result

	var limit: int = mini(n + m, MAX_EDITS)
	var v: PackedInt32Array = []
	v.resize(limit * 2 + 3)
	var origin: int = limit + 1
	# The reachable x per diagonal after each step, to walk back through.
	var trace: Array[PackedInt32Array] = []
	var found: int = -1
	for d: int in limit + 1:
		for k: int in range(-d, d + 1, 2):
			var x: int = v[origin + k + 1] if k == -d or (k != d and v[origin + k - 1] < v[origin + k + 1]) else v[origin + k - 1] + 1
			var y: int = x - k
			while x < n and y < m and base[head + x] == current[head + y]:
				x += 1
				y += 1
			v[origin + k] = x
			if x >= n and y >= m:
				found = d
				break
		trace.append(v.slice(origin - d, origin + d + 1))
		if found != -1:
			break
	if found == -1:
		result.append(whole)
		return result

	# Walk back, collecting single edits as [x, y, is_insert].
	var edits: Array[Array] = []
	var x: int = n
	var y: int = m
	for d: int in range(found, 0, -1):
		var previous: PackedInt32Array = trace[d - 1]
		var k: int = x - y
		var insert: bool = k == -d or (k != d and previous[k - 1 + d - 1] < previous[k + 1 + d - 1])
		var previous_k: int = k + 1 if insert else k - 1
		x = previous[previous_k + d - 1]
		y = x - previous_k
		edits.append([x, y, insert])
	edits.reverse()

	for edit: Array in edits:
		var at_base: int = head + edit[0]
		var at_current: int = head + edit[1]
		var last: Dictionary = result.back() if not result.is_empty() else {}
		if last.is_empty() or last[&"base_start"] + last[&"base_count"] != at_base or last[&"start"] + last[&"count"] != at_current:
			last = { &"start": at_current, &"count": 0, &"base_start": at_base, &"base_count": 0 }
			result.append(last)
		last[&"count" if edit[2] else &"base_count"] += 1
	return result
