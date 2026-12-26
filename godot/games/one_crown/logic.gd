extends RefCounted
## The rules of One Crown Each, a solver that reasons like a person and says
## why, and the maker of boards. A board is one area number per square, row by
## row. Every row, column and area holds one crown and no two crowns touch.

enum { SEE, SINGLE, POINT, KILL, PAIR, TRIO }
## How much each kind of thought counts when boards are put in order.
const WEIGHT := [0, 1, 2, 4, 7, 12]


## Squares of every row, every column and every area, in this order.
static func units(areas: PackedInt32Array, wide: int) -> Array:
	var found := []
	for i in wide * 3:
		found.append(PackedInt32Array())
	for cell in areas.size():
		found[cell / wide].append(cell)
		found[wide + cell % wide].append(cell)
		found[wide * 2 + areas[cell]].append(cell)
	return found


## What a crown on this square rules out: {square: true}, not itself.
static func seen_from(cell: int, areas: PackedInt32Array, wide: int) -> Dictionary:
	var seen := {}
	for other in areas.size():
		if other == cell:
			continue
		var off := Vector2i(other % wide - cell % wide, other / wide - cell / wide).abs()
		if off.x == 0 or off.y == 0 or areas[other] == areas[cell] or maxi(off.x, off.y) == 1:
			seen[other] = true
	return seen


## Up to `most` answers, each the column of the crown in every row.
static func answers(areas: PackedInt32Array, wide: int, most := 2) -> Array:
	var found := []
	_place(areas, wide, 0, 0, 0, PackedInt32Array(), found, most)
	return found


static func _place(areas: PackedInt32Array, wide: int, row: int, columns: int, taken: int, line: PackedInt32Array, found: Array, most: int) -> void:
	if row == wide:
		found.append(line)
		return
	for x in wide:
		var area := 1 << areas[row * wide + x]
		if columns >> x & 1 or taken & area or (row > 0 and absi(line[row - 1] - x) < 2):
			continue
		var next := line.duplicate()
		next.append(x)
		_place(areas, wide, row + 1, columns | 1 << x, taken | area, next, found, most)
		if found.size() >= most:
			return


## The next certain step when these squares are still open. Gives {kind, crown,
## out, why, text}: a square for a crown or squares to cross out, and the ones
## that prove it. Empty when nothing is certain.
static func next_step(areas: PackedInt32Array, wide: int, open: PackedByteArray, crowns: Array) -> Dictionary:
	var all := units(areas, wide)
	var left: Array = []  # open squares of units without a crown
	for i in all.size():
		var cells: Array[int] = []
		var done := false
		for cell in all[i]:
			done = done or cell in crowns
			if open[cell]:
				cells.append(cell)
		left.append([] if done else cells)
	for i in range(all.size() - 1, -1, -1):
		if left[i].size() == 1:
			return {"kind": SINGLE, "crown": left[i][0], "out": [], "why": all[i], "text": "Only one square is left in this %s" % _name(i, wide)}
	# All of an area in one line, or all of a line in one area.
	for i in all.size():
		if left[i].size() < 2:
			continue
		for j in all.size():
			if (i < wide * 2) == (j < wide * 2) or left[j].is_empty():
				continue
			if left[i].all(func(cell: int) -> bool: return cell in all[j]):
				var out: Array = left[j].filter(func(cell: int) -> bool: return not cell in left[i])
				if not out.is_empty():
					return {"kind": POINT, "crown": -1, "out": out, "why": left[i], "text": "The crown of this %s is in this %s" % [_name(i, wide), _name(j, wide)]}
	# A crown here would leave another unit without a square.
	for cell in open.size():
		if not open[cell]:
			continue
		var seen := seen_from(cell, areas, wide)
		for i in range(all.size() - 1, -1, -1):
			if left[i].is_empty() or cell in left[i]:
				continue
			if left[i].all(func(other: int) -> bool: return seen.has(other)):
				return {"kind": KILL, "crown": -1, "out": [cell], "why": left[i], "text": "A crown here leaves this %s none" % _name(i, wide)}
	# Two or three areas that share as many lines use them up.
	for many in [2, 3]:
		for start in [0, wide]:
			var spans := []  # [area, lines as bits]
			for area in wide:
				var bits := 0
				for cell: int in left[wide * 2 + area]:
					bits |= 1 << (cell / wide if start == 0 else cell % wide)
				if bits and _count(bits) <= many:
					spans.append([area, bits])
			for group in _groups(spans.size(), many):
				var bits := 0
				var chosen := []
				for g: int in group:
					bits |= spans[g][1]
					chosen.append(spans[g][0])
				if _count(bits) != many:
					continue
				var out := []
				var why := []
				for cell in open.size():
					if open[cell] and bits >> (cell / wide if start == 0 else cell % wide) & 1:
						if areas[cell] in chosen:
							why.append(cell)
						else:
							out.append(cell)
				if not out.is_empty():
					var word: String = "rows" if start == 0 else "columns"
					return {"kind": PAIR if many == 2 else TRIO, "crown": -1, "out": out, "why": why, "text": "%s areas need these %d %s" % ["Two" if many == 2 else "Three", many, word]}
	return {}


static func _name(unit: int, wide: int) -> String:
	return ["row", "column", "area"][unit / wide]


static func _count(bits: int) -> int:
	var found := 0
	while bits:
		found += bits & 1
		bits >>= 1
	return found


static func _groups(size: int, many: int) -> Array:
	var found := []
	for a in size:
		for b in range(a + 1, size):
			if many == 2:
				found.append([a, b])
			else:
				for c in range(b + 1, size):
					found.append([a, b, c])
	return found


## Solves by reasoning only. Gives how often each kind was used, or nothing if
## it would take a guess.
static func rate(areas: PackedInt32Array, wide: int) -> Array:
	var open := PackedByteArray()
	open.resize(areas.size())
	open.fill(1)
	var crowns := []
	var uses := [0, 0, 0, 0, 0, 0]
	while crowns.size() < wide:
		var step := next_step(areas, wide, open, crowns)
		if step.is_empty():
			return []
		uses[step.kind] += 1
		if step.crown >= 0:
			crowns.append(step.crown)
			open[step.crown] = 0
			for cell: int in seen_from(step.crown, areas, wide):
				open[cell] = 0
		for cell: int in step.out:
			open[cell] = 0
	return uses


static func score(uses: Array) -> int:
	var sum := 0
	for i in uses.size():
		sum += uses[i] * WEIGHT[i]
	return sum


## A board with one answer, or nothing when this try fails. Areas grow round
## the crowns of an answer; then, as long as another answer exists, a square
## it needs is given to a neighbour.
static func make(wide: int, rng: RandomNumberGenerator) -> PackedInt32Array:
	var crowns: Array[int] = []
	while crowns.size() < wide:
		crowns.assign(range(wide))
		for i in range(wide - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var kept := crowns[i]
			crowns[i] = crowns[j]
			crowns[j] = kept
		for i in wide - 1:
			if absi(crowns[i] - crowns[i + 1]) < 2:
				crowns.clear()
				break
	var areas := PackedInt32Array()
	areas.resize(wide * wide)
	areas.fill(-1)
	var pull: Array[float] = []
	for i in wide:
		areas[i * wide + crowns[i]] = i
		pull.append(rng.randf_range(0.1, 1.0))
	while areas.has(-1):
		var cell := rng.randi_range(0, areas.size() - 1)
		if areas[cell] >= 0:
			continue
		var near := _beside(cell, wide).filter(func(other: int) -> bool: return areas[other] >= 0)
		if not near.is_empty():
			var area: int = areas[near[rng.randi_range(0, near.size() - 1)]]
			if rng.randf() < pull[area]:
				areas[cell] = area
	for attempt in 120:
		var found := answers(areas, wide, 2)
		var other := PackedInt32Array()
		for answer: PackedInt32Array in found:
			if Array(answer) != Array(crowns):
				other = answer
		if other.is_empty():
			return areas
		var changed := false
		var from := rng.randi_range(0, wide - 1)
		for i in wide:
			var row := (from + i) % wide
			if other[row] == crowns[row]:
				continue
			var cell := row * wide + other[row]
			var near := _beside(cell, wide).filter(func(next: int) -> bool: return areas[next] != areas[cell])
			if near.is_empty() or not _whole_without(cell, areas, wide):
				continue
			areas[cell] = areas[near[rng.randi_range(0, near.size() - 1)]]
			changed = true
			break
		if not changed:
			return PackedInt32Array()
	return PackedInt32Array()


static func _beside(cell: int, wide: int) -> Array[int]:
	var found: Array[int] = []
	if cell % wide > 0:
		found.append(cell - 1)
	if cell % wide < wide - 1:
		found.append(cell + 1)
	if cell >= wide:
		found.append(cell - wide)
	if cell < wide * (wide - 1):
		found.append(cell + wide)
	return found


## Whether an area stays in one piece without this square.
static func _whole_without(cell: int, areas: PackedInt32Array, wide: int) -> bool:
	var area := areas[cell]
	var rest := areas.count(area) - 1
	var line: Array[int] = []
	for other in _beside(cell, wide):
		if areas[other] == area:
			line.append(other)
			break
	var i := 0
	while i < line.size():
		for other in _beside(line[i], wide):
			if areas[other] == area and other != cell and not other in line:
				line.append(other)
		i += 1
	return line.size() == rest and rest > 0
