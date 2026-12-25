extends RefCounted
## Fenced In's rules. Every line is one bit: first the rows of lying lines from
## the top, then the rows of standing ones.
## Position: [lines drawn, boxes of side 0, boxes of side 1, turn, boxes left]

const LEVELS := [
	{"style": 0, "eye": 0.7, "care": 0.4},
	{"style": 1, "eye": 0.93, "care": 0.85},
	{"depth": 40, "nodes": 7000, "slip": 0.0, "spread": 0},
]
const BEGINNER := {"style": 0, "eye": 0.8, "care": 0.7}
const SIZES := [3, 4, 5, 5]

var size := 3
var lines := 0  # how many there are
var all := 0
## Per box: its four lines as bits, and as a list: top, bottom, left, right.
var box_bits := PackedInt64Array()
var box_lines: Array[PackedInt32Array] = []
## Per line: the one or two boxes it touches (-1 for none), and those boxes' bits.
var side_a := PackedInt32Array()
var side_b := PackedInt32Array()


func start(kind: int, starter: int) -> PackedInt64Array:
	_shape(SIZES[kind])
	return PackedInt64Array([0, 0, 0, starter, size * size])


func _shape(side: int) -> void:
	if side == size and lines > 0:
		return
	size = side
	lines = 2 * size * (size + 1)
	all = (1 << lines) - 1
	box_bits.clear()
	box_lines.clear()
	side_a.resize(lines)
	side_b.resize(lines)
	side_a.fill(-1)
	side_b.fill(-1)
	var standing := size * (size + 1)
	for y in size:
		for x in size:
			var box := y * size + x
			var four := PackedInt32Array([
				y * size + x, (y + 1) * size + x,
				standing + y * (size + 1) + x, standing + y * (size + 1) + x + 1,
			])
			var bits := 0
			for line in four:
				bits |= 1 << line
				if side_a[line] < 0:
					side_a[line] = box
				else:
					side_b[line] = box
			box_lines.append(four)
			box_bits.append(bits)


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


func turn(pos: PackedInt64Array) -> int:
	return pos[3] if pos[4] > 0 else -1


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	for line in lines:
		if not (pos[0] >> line) & 1:
			found.append(line)
	return found


## The boxes this line would close, as bits.
func closes(drawn: int, line: int) -> int:
	drawn |= 1 << line
	var got := 0
	var box := side_a[line]
	if drawn & box_bits[box] == box_bits[box]:
		got = 1 << box
	box = side_b[line]
	if box >= 0 and drawn & box_bits[box] == box_bits[box]:
		got |= 1 << box
	return got


## Closing a box means another turn.
func play(pos: PackedInt64Array, line: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var got := closes(pos[0], line)
	next[0] |= 1 << line
	if got == 0:
		next[3] = 1 - pos[3]
	else:
		next[1 + pos[3]] |= got
		next[4] -= count(got)
	return next


func result(pos: PackedInt64Array) -> int:
	var lead := count(pos[1]) - count(pos[2])
	return 0 if lead > 0 else 1 if lead < 0 else 2


# How many lines each box still needs.
func _needs(drawn: int) -> PackedInt32Array:
	var needs := PackedInt32Array()
	needs.resize(box_bits.size())
	for box in needs.size():
		needs[box] = 4 - count(drawn & box_bits[box])
	return needs


## Lines that close nothing and give nothing away.
func _safe(drawn: int, needs: PackedInt32Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	for line in lines:
		if not (drawn >> line) & 1 and needs[side_a[line]] > 2 and (side_b[line] < 0 or needs[side_b[line]] > 2):
			found.append(line)
	return found


## From a box, the next one along an undrawn line other than `line`:
## [line, box or -1], or an empty list when there is no such line.
func _along(drawn: int, box: int, line: int) -> PackedInt32Array:
	for other in box_lines[box]:
		if other != line and not (drawn >> other) & 1:
			return PackedInt32Array([other, side_b[other] if side_a[other] == box else side_a[other]])
	return PackedInt32Array()


## Every run of boxes that need two lines, joined through those lines:
## [length, is a loop, a line to open it with].
func chains(drawn: int, needs: PackedInt32Array) -> Array:
	var seen := 0
	var found := []
	for first in needs.size():
		if needs[first] != 2 or (seen >> first) & 1:
			continue
		seen |= 1 << first
		var length := 1
		var looped := false
		var opener := -1
		var both := 0
		for line in box_lines[first]:
			if (drawn >> line) & 1 or looped:
				continue
			var box := side_b[line] if side_a[line] == first else side_a[line]
			var by := line
			var arm := 0
			while box >= 0 and needs[box] == 2:
				if box == first:
					looped = true
					break
				seen |= 1 << box
				length += 1
				arm += 1
				var step := _along(drawn, box, by)
				by = step[0]
				box = step[1]
			if opener < 0:
				opener = line
			# For a chain of two, the line between them leaves nothing to hold back.
			if arm == 1:
				both = line
		found.append([length, looped, both if length == 2 else opener])
	return found


## What the side NOT on move wins, net, when only chains are left.
func _worth(runs: Array) -> int:
	runs.sort()
	var net := 0
	# From the last opened to the first: take all, or leave two (four in a loop)
	# so the other side must open the next one as well.
	for i in range(runs.size() - 1, -1, -1):
		var length: int = runs[i][0]
		var keep := 4 if runs[i][1] else 2
		var greedy := length - net
		var held := length - 2 * keep + net if length > keep and i < runs.size() - 1 else greedy
		net = maxi(greedy, held)
	return net


func loud(_pos: PackedInt64Array) -> bool:
	return false


func value(pos: PackedInt64Array) -> int:
	var lead := (count(pos[1]) - count(pos[2])) * 10
	if pos[4] == 0:
		return lead * 10 + signi(lead) * 600000
	var needs := _needs(pos[0])
	var gift := 0
	for need in needs:
		gift += int(need == 1)
	var mine := 1 if pos[3] == 0 else -1
	if gift > 0:
		return lead + mine * gift * 10
	var free := _safe(pos[0], needs).size()
	var worth := _worth(chains(pos[0], needs)) * 10
	if free == 0:
		return lead - mine * worth
	# An even number of quiet lines leaves the side on move to open a chain.
	worth = worth * 6 / (8 + free)
	return lead + (-mine if free % 2 == 0 else mine) * worth


## Few enough moves to look far: a box that can be closed is closed, unless
## the last two of a chain are better left; quiet lines; one line per chain.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var drawn := pos[0]
	var needs := _needs(drawn)
	var found := PackedInt32Array()
	var last := PackedInt32Array()
	for box in needs.size():
		if needs[box] != 1:
			continue
		var step := _along(drawn, box, -1)
		var close := step[0]
		# Follow the chain that opens up behind this box.
		var length := 1
		var path := PackedInt32Array([close])
		var at := step[1]
		var by := close
		while at >= 0 and needs[at] == 2 and length < 5:
			step = _along(drawn, at, by)
			by = step[0]
			path.append(by)
			at = step[1]
			length += 1
		var shut := at >= 0 and needs[at] == 1
		if shut:
			length += 1
		if shut and length == 4:
			last = PackedInt32Array([close, path[1]])
		elif not shut and length == 2:
			last = PackedInt32Array([close, path[1]])
		else:
			return PackedInt32Array([close])
	if not last.is_empty():
		# With two such ends open, take one of them first.
		return last
	found = _safe(drawn, needs)
	var runs := chains(drawn, needs)
	runs.sort()
	var sizes := {}
	for run in runs:
		var kind := "%d%s" % [run[0], run[1]]
		if not sizes.has(kind):
			sizes[kind] = true
			found.append(run[2])
	if found.is_empty():
		return moves(pos)
	return found


## Playing by rule of thumb. `eye` is the chance to notice a box to close and
## `care` the chance to avoid giving one away. Style 1 gives away the shortest
## chain when it must, style 0 any line at all.
func quick(pos: PackedInt64Array, level: Dictionary, rng: RandomNumberGenerator) -> int:
	var needs := _needs(pos[0])
	var free := moves(pos)
	if rng.randf() < level.eye:
		for box in needs.size():
			if needs[box] == 1:
				return _along(pos[0], box, -1)[0]
	if rng.randf() < level.care:
		var safe := _safe(pos[0], needs)
		if not safe.is_empty():
			return safe[rng.randi_range(0, safe.size() - 1)]
	var runs := chains(pos[0], needs)
	if level.style == 1 and not runs.is_empty():
		runs.sort()
		return runs[0][2]
	return free[rng.randi_range(0, free.size() - 1)]
