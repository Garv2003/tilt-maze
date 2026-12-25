extends RefCounted
## Four Fall's rules on 64-bit boards: square = column * 7 + height, with one
## empty row on top so lines cannot wrap.
## Moves: 0 to 6 drops into a column, 7 to 13 pushes your own disc out below it.
## Position: [side 0, side 1, turn, moves made, winner: -1 none, 0, 1, 2 draw]

const LEVELS := [
	{"depth": 1, "nodes": 500, "slip": 0.3, "spread": 6},
	{"depth": 3, "nodes": 4000, "slip": 0.18, "spread": 4},
	{"depth": 12, "nodes": 22000, "slip": 0.0, "spread": 0},
]
const BEGINNER := {"depth": 1, "nodes": 500, "slip": 0.0, "spread": 0}
const WIDE := 7
const HIGH := 6
const ALL := 279258638311359  # six squares in each of seven columns
const MIDDLE := 63 << 21
const BESIDE := (63 << 14) | (63 << 28)
## Pushing discs out could go on for ever.
const LIMIT := 84
const ORDER := [3, 2, 4, 1, 5, 0, 6]


func start(_kind: int, starter: int) -> PackedInt64Array:
	return PackedInt64Array([0, 0, starter, 0, -1])


func turn(pos: PackedInt64Array) -> int:
	return pos[2] if pos[4] < 0 else -1


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	var full := pos[0] | pos[1]
	for column in ORDER:
		if not (full >> (column * 7 + 5)) & 1:
			found.append(column)
	return _with_pushes(found, pos[pos[2]])


func _with_pushes(found: PackedInt32Array, own: int) -> PackedInt32Array:
	for column in ORDER:
		if (own >> (column * 7)) & 1:
			found.append(column + 7)
	return found


## Only the winning drop if there is one, and only answers to a threat.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var own := pos[pos[2]]
	var full := pos[0] | pos[1]
	var landing := (full + BOTTOM) & ALL
	var found := PackedInt32Array()
	var must := wanted(own, full) & landing
	if must == 0:
		must = wanted(full ^ own, full) & landing
		if must == 0:
			return moves(pos)
		for column in ORDER:
			if (must >> (column * 7)) & 63:
				found.append(column)
		return _with_pushes(found, own)
	for column in ORDER:
		if (must >> (column * 7)) & 63:
			found.append(column)
			break
	return found


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := pos[2]
	next[2] = 1 - side
	next[3] += 1
	if move < 7:
		var full := pos[0] | pos[1]
		# Adding one at the bottom of a column carries up to its first gap.
		var bit := (full + (1 << (move * 7))) & ~full & (63 << (move * 7))
		next[side] |= bit
		if four(next[side]):
			next[4] = side
	else:
		var column := 63 << ((move - 7) * 7)
		for who in 2:
			var bits := pos[who]
			next[who] = (bits & ~column) | (((bits & column) >> 1) & column)
		# If both get a line at once, it goes to the one who pushed.
		if four(next[side]):
			next[4] = side
		elif four(next[1 - side]):
			next[4] = 1 - side
	if next[4] < 0:
		if next[3] >= LIMIT:
			next[4] = 2
		elif next[0] | next[1] == ALL and next[1 - side] & BOTTOM == 0:
			next[4] = 2
	return next


const BOTTOM := 1 | 1 << 7 | 1 << 14 | 1 << 21 | 1 << 28 | 1 << 35 | 1 << 42


static func four(bits: int) -> bool:
	var pair := bits & (bits >> 1)
	if pair & (pair >> 2):
		return true
	pair = bits & (bits >> 7)
	if pair & (pair >> 14):
		return true
	pair = bits & (bits >> 6)
	if pair & (pair >> 12):
		return true
	pair = bits & (bits >> 8)
	return pair & (pair >> 16) != 0


## The squares of every line of four, as bits.
static func line(bits: int) -> int:
	var all := 0
	for by in [1, 6, 7, 8]:
		var pair: int = bits & (bits >> by)
		var from: int = pair & (pair >> (by * 2))
		all |= from | (from << by) | (from << (by * 2)) | (from << (by * 3))
	return all


## Empty squares that would complete a line.
static func wanted(own: int, full: int) -> int:
	var found := (own << 1) & (own << 2) & (own << 3)
	for by in [6, 7, 8]:
		var pair: int = (own << by) & (own << (by * 2))
		found |= pair & ((own << (by * 3)) | (own >> by))
		pair = (own >> by) & (own >> (by * 2))
		found |= pair & ((own >> (by * 3)) | (own << by))
	return found & ALL & ~full


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


func loud(_pos: PackedInt64Array) -> bool:
	return false


func value(pos: PackedInt64Array) -> int:
	match pos[4]:
		0:
			return 600000 - pos[3] * 100
		1:
			return -600000 + pos[3] * 100
		2:
			return 0
	var a := pos[0]
	var b := pos[1]
	var full := a | b
	var want_a := wanted(a, full)
	var want_b := wanted(b, full)
	# The side to move can win at once.
	if (want_a if pos[2] == 0 else want_b) & (full + BOTTOM):
		return 599000 - pos[3] * 100 if pos[2] == 0 else -599000 + pos[3] * 100
	var total := 16 * (count(want_a) - count(want_b))
	total += 5 * (count(a & MIDDLE) - count(b & MIDDLE))
	total += 2 * (count(a & BESIDE) - count(b & BESIDE))
	total += 3 * (count(a & BOTTOM) - count(b & BOTTOM))
	return total


func result(pos: PackedInt64Array) -> int:
	return pos[4]
