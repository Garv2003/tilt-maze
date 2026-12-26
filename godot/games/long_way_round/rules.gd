extends RefCounted
## The Long Way Round: reach the far row first. Each turn take one step, or put
## up a fence two squares long. A fence may never close the last way of anybody.
## Squares are y * 8 + x on a 7 by 7 board, so column 7 does not exist.
## Moves: a square to step to, FENCE + crossing * 2 (lying) or + 1 (standing),
## where a crossing is y * 8 + x of the square up and left of it, or STAY when
## there is nothing else.
## Position: [squares with a fence on their right, squares with one below,
## crossings with a lying fence, with a standing one, square of side 0, of
## side 1, fences left 0, fences left 1, turn, winner: -1 none, 0, 1, 2 draw,
## moves made]

const LEVELS := [
	{"depth": 1, "nodes": 300, "slip": 0.3, "spread": 12},
	{"depth": 3, "nodes": 900, "slip": 0.21, "spread": 6},
	{"depth": 8, "nodes": 3500, "slip": 0.0, "spread": 1},
]
const SIZE := 7
const FENCES := 8
const FENCE := 64
const STAY := 255
const LONGEST := 160
const ROW := 0x7F
const ALL := ROW | ROW << 8 | ROW << 16 | ROW << 24 | ROW << 32 | ROW << 40 | ROW << 48
const FAR := [ROW, ROW << 48]  # the rows side 0 and side 1 want to reach


func start(_kind: int, starter: int) -> PackedInt64Array:
	return PackedInt64Array([0, 0, 0, 0, 6 * 8 + 3, 3, FENCES, FENCES, starter, -1, 0])


func turn(pos: PackedInt64Array) -> int:
	return pos[8] if pos[9] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[9]


## Squares one step from any of these. The other player is not in the way here.
static func _spread(bits: int, right: int, below: int) -> int:
	return ((bits & ~right) << 1 | bits >> 1 & ~right | (bits & ~below) << 8 | bits >> 8 & ~below) & ALL


## Steps to the far row, or 99 when there is no way.
static func distance(right: int, below: int, from: int, side: int) -> int:
	var seen := 1 << from
	var goal: int = FAR[side]
	var steps := 0
	while seen & goal == 0:
		var next := seen | _spread(seen, right, below)
		if next == seen:
			return 99
		seen = next
		steps += 1
	return steps


static func way(pos: PackedInt64Array, side: int) -> int:
	return distance(pos[0], pos[1], pos[4 + side], side)


## Is the step from a square to the one beside it free of fences?
static func can_pass(pos: PackedInt64Array, from: int, by: int) -> bool:
	return from + by >= 0 and _spread(1 << from, pos[0], pos[1]) >> (from + by) & 1 == 1


## Steps, and hops over the other player: straight on, or to a side of them if
## something is behind.
func steps(pos: PackedInt64Array) -> PackedInt32Array:
	var side := pos[8]
	var from := pos[4 + side]
	var other := pos[5 - side]
	var found := PackedInt32Array()
	for by in [-8, 8, -1, 1] if side == 0 else [8, -8, -1, 1]:
		if not can_pass(pos, from, by):
			continue
		if from + by != other:
			found.append(from + by)
		elif can_pass(pos, other, by):
			found.append(other + by)
		else:
			for turned in [-1, 1] if absi(by) == 8 else [-8, 8]:
				if can_pass(pos, other, turned):
					found.append(other + turned)
	return found


## The fence masks with one fence more.
static func _with(pos: PackedInt64Array, crossing: int, standing: bool) -> Array[int]:
	if standing:
		return [pos[0] | 1 << crossing | 1 << (crossing + 8), pos[1]]
	return [pos[0], pos[1] | 1 << crossing | 1 << (crossing + 1)]


## Does this place have room, whatever it closes?
static func fits(pos: PackedInt64Array, crossing: int, standing: bool) -> bool:
	if crossing < 0 or crossing % 8 > SIZE - 2 or crossing / 8 > SIZE - 2:
		return false
	if (pos[2] | pos[3]) >> crossing & 1:
		return false
	var taken := pos[0] if standing else pos[1]
	return (taken >> crossing | taken >> (crossing + (8 if standing else 1))) & 1 == 0


static func closes(pos: PackedInt64Array, crossing: int, standing: bool) -> bool:
	# Less than two ends or middles touching something cannot shut anything in.
	if _touching(pos, crossing, standing) < 2:
		return false
	var walls := _with(pos, crossing, standing)
	return distance(walls[0], walls[1], pos[4], 0) == 99 or distance(walls[0], walls[1], pos[5], 1) == 99


## How many of the three points of a fence meet the edge or another fence.
static func _touching(pos: PackedInt64Array, crossing: int, standing: bool) -> int:
	var x := crossing % 8
	var y := crossing / 8
	var touched := 0
	for i in [-1, 0, 1]:
		var px: int = x if standing else x + i
		var py: int = y + i if standing else y
		if px < 0 or py < 0 or px > SIZE - 2 or py > SIZE - 2:
			touched += 1
			continue
		var at: int = py * 8 + px
		# The four half fences that meet in this point.
		if (pos[0] >> at | pos[0] >> (at + 8) | pos[1] >> at | pos[1] >> (at + 1)) & 1:
			touched += 1
	return touched


static func can_fence(pos: PackedInt64Array, crossing: int, standing: bool) -> bool:
	return pos[6 + pos[8]] > 0 and fits(pos, crossing, standing) and not closes(pos, crossing, standing)


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	var found := steps(pos)
	for y in SIZE - 1:
		for x in SIZE - 1:
			for standing in 2:
				if can_fence(pos, y * 8 + x, standing == 1):
					found.append(FENCE + (y * 8 + x) * 2 + standing)
	if found.is_empty():
		found.append(STAY)
	return found


## Steps that do not lead away, and fences across the rival's shortest way.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var side := pos[8]
	var now := way(pos, side)
	var found := PackedInt32Array()
	var back := PackedInt32Array()
	for to in steps(pos):
		if distance(pos[0], pos[1], to, side) < now:
			found.append(to)
		else:
			back.append(to)
	if pos[6 + side] > 0:
		for move in _across(pos, 1 - side):
			var crossing := (move - FENCE) >> 1
			if not closes(pos, crossing, move & 1 == 1):
				found.append(move)
	found.append_array(back)
	if found.is_empty():
		return moves(pos)
	return found


## One shortest way: a bit for every square from the player to the far row.
static func _trail(pos: PackedInt64Array, side: int) -> PackedInt64Array:
	var layers := PackedInt64Array([1 << pos[4 + side]])
	var seen := layers[0]
	var goal: int = FAR[side]
	while layers[-1] & goal == 0:
		var next := _spread(layers[-1], pos[0], pos[1]) & ~seen
		if next == 0:
			return PackedInt64Array()
		seen |= next
		layers.append(next)
	var at := layers[-1] & goal
	at &= -at
	layers[-1] = at
	for i in range(layers.size() - 2, -1, -1):
		at = _spread(at, pos[0], pos[1]) & layers[i]
		at &= -at
		layers[i] = at
	return layers


## The squares of that way, without the one the player stands on.
static func route(pos: PackedInt64Array, side: int) -> Array:
	var found := []
	var trail := _trail(pos, side)
	for i in range(1, trail.size()):
		var square := 0
		while trail[i] >> square != 1:
			square += 1
		found.append(square)
	return found


## Fences that cut one of the shortest ways of a side.
func _across(pos: PackedInt64Array, side: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	var known := {}
	var trail := _trail(pos, side)
	for i in trail.size() - 1:
		_cut(pos, trail[i], trail[i + 1], found, known)
	return found


func _cut(pos: PackedInt64Array, a: int, b: int, found: PackedInt32Array, known: Dictionary) -> void:
	var low := mini(a, b)
	var square := 0
	while low >> square != 1:
		square += 1
	var standing := maxi(a, b) == low << 1
	for crossing in [square, square - (8 if standing else 1)]:
		if crossing < 0 or not standing and square % 8 == 0 and crossing != square:
			continue
		var move: int = FENCE + crossing * 2 + int(standing)
		if not known.has(move) and fits(pos, crossing, standing):
			known[move] = true
			found.append(move)


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := pos[8]
	next[8] = 1 - side
	next[10] += 1
	if move < FENCE:
		next[4 + side] = move
		if FAR[side] >> move & 1:
			next[9] = side
	elif move != STAY:
		var crossing := (move - FENCE) >> 1
		var standing := move & 1 == 1
		var walls := _with(pos, crossing, standing)
		next[0] = walls[0]
		next[1] = walls[1]
		next[2 + int(standing)] |= 1 << crossing
		next[6 + side] -= 1
	if next[9] < 0 and next[10] >= LONGEST:
		next[9] = 2
	return next


func value(pos: PackedInt64Array) -> int:
	if pos[9] == 2:
		return 0
	if pos[9] >= 0:
		return (600000 - pos[10]) * (1 if pos[9] == 0 else -1)
	var a := way(pos, 0)
	var b := way(pos, 1)
	# Nobody can stop a runner once the other has no fence left.
	if pos[7] == 0 and pos[6] == 0 and pos[4] != pos[5]:
		return (b * 2 - a * 2 + (1 if pos[8] == 0 else -1)) * 30
	return (b - a) * 10 + (pos[6] - pos[7]) * 6 + (5 if pos[8] == 0 else -5)


func loud(_pos: PackedInt64Array) -> bool:
	return false
