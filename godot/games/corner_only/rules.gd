extends RefCounted
## Corners Only: lay your ten pieces on a shared 10 by 10 board. Every piece must
## touch one of your own at a corner and never along a side; the rival's may be
## touched anywhere. The first piece covers your start square. Who cannot lay
## sits out, and when nobody can, the fewest squares left over wins.
## A move is the number of a place: piece, way it is turned and square.
## The board is two halves of fifty squares, low and high.
## Position: [taken low, high, beside side 0 low, high, beside side 1 low, high,
## corners of side 0 low, high, corners of side 1 low, high, pieces used 0, 1,
## squares left 0, 1, turn, winner: -1 none, 0, 1, 2 draw, pieces laid,
## then every place taken, + SECOND if side 1 took it]

const LEVELS := [
	{"depth": 1, "nodes": 300, "slip": 0.45, "spread": 30},
	{"depth": 1, "nodes": 300, "slip": 0.2, "spread": 10},
	{"depth": 4, "nodes": 900, "slip": 0.0, "spread": 1},
]
const SIZE := 10
const HALF := (1 << 50) - 1
const STARTS := [72, 27]
const SECOND := 1 << 16
const WIDTH := 14  # places looked at in each position
## Our set of ten, one to five squares each.
const PIECES := [
	["#"],
	["##"],
	["##", "#."],
	["##.", ".##"],
	["###", ".#."],
	["###", "#.."],
	["#..", "##.", ".##"],
	["#.#", "###"],
	[".#.", "###", ".#."],
	[".##", "##.", ".#."],
]
const SQUARES := 38  # in one whole set

static var piece := PackedInt32Array()
static var turned := PackedInt32Array()  # which way round the piece lies
static var corner := PackedInt32Array()  # its top left square
static var shapes := []  # piece -> ways -> squares as Vector2i
static var number := {}  # piece * 10000 + way * 1000 + square -> place
static var _low := PackedInt64Array()
static var _high := PackedInt64Array()
static var _side_low := PackedInt64Array()
static var _side_high := PackedInt64Array()
static var _tip_low := PackedInt64Array()
static var _tip_high := PackedInt64Array()
static var _over: Array[PackedInt32Array] = []  # square -> places that cover it
static var _bit := {}

var _seen := PackedInt32Array()
var _stamp := 0


func _init() -> void:
	if piece.is_empty():
		_build()
	_seen.resize(piece.size())


static func _build() -> void:
	for i in 50:
		_bit[1 << i] = i
	for i in 100:
		_over.append(PackedInt32Array())
	for which in PIECES.size():
		var ways := []
		var cells: Array[Vector2i] = []
		for y in PIECES[which].size():
			for x in PIECES[which][y].length():
				if PIECES[which][y][x] == "#":
					cells.append(Vector2i(x, y))
		for i in 8:
			var next: Array[Vector2i] = []
			var least := Vector2i(9, 9)
			for cell in cells:
				var to := Vector2i(-cell.y, cell.x) if i != 4 else Vector2i(-cell.x, cell.y)
				next.append(to)
				least = least.min(to)
			for j in next.size():
				next[j] -= least
			next.sort()
			cells = next
			if not ways.has(cells):
				ways.append(cells)
		shapes.append(ways)
		for way in ways.size():
			for square in 100:
				_add(which, way, square, ways[way])


static func _add(which: int, way: int, square: int, cells: Array) -> void:
	var on := {}
	for cell in cells:
		var at: Vector2i = cell + Vector2i(square % 10, square / 10)
		if at.x > 9 or at.y > 9:
			return
		on[at.y * 10 + at.x] = true
	var beside := {}
	var tips := {}
	for i in on:
		for y in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				var at := Vector2i(i % 10 + x, i / 10 + y)
				if Rect2i(0, 0, 10, 10).has_point(at) and not on.has(at.y * 10 + at.x):
					(tips if x != 0 and y != 0 else beside)[at.y * 10 + at.x] = true
	for i in beside:
		tips.erase(i)
	var place := piece.size()
	number[which * 10000 + way * 1000 + square] = place
	piece.append(which)
	turned.append(way)
	corner.append(square)
	for pair in [[on, _low, _high], [beside, _side_low, _side_high], [tips, _tip_low, _tip_high]]:
		var low := 0
		var high := 0
		for i in pair[0]:
			if i < 50:
				low |= 1 << i
			else:
				high |= 1 << (i - 50)
		pair[1].append(low)
		pair[2].append(high)
	for i in on:
		_over[i].append(place)


## The squares a place covers.
static func squares(place: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for cell in shapes[piece[place]][turned[place]]:
		found.append(corner[place] + cell.y * 10 + cell.x)
	return found


func start(_kind: int, starter: int) -> PackedInt64Array:
	var pos := PackedInt64Array()
	pos.resize(17)
	for side in 2:
		var at: int = STARTS[side]
		pos[6 + side * 2 + int(at >= 50)] = 1 << at % 50
		pos[12 + side] = SQUARES
	pos[14] = starter
	pos[15] = -1
	return pos


func turn(pos: PackedInt64Array) -> int:
	return pos[14] if pos[15] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[15]


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


## Squares where the next piece of a side can be hooked on.
static func tips(pos: PackedInt64Array, side: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for half in 2:
		var bits := pos[6 + side * 2 + half] & ~pos[half] & ~pos[2 + side * 2 + half]
		while bits != 0:
			var one := bits & -bits
			found.append(_bit[one] + half * 50)
			bits ^= one
	return found


static func used(pos: PackedInt64Array, side: int, which: int) -> bool:
	return pos[10 + side] >> which & 1 == 1


## 0 fine, 1 on another piece, 2 along the side of an own piece, 3 no corner,
## 4 the first piece misses the start square.
static func trouble(pos: PackedInt64Array, side: int, place: int) -> int:
	var low := _low[place]
	var high := _high[place]
	if low & pos[0] | high & pos[1]:
		return 1
	if low & pos[2 + side * 2] | high & pos[3 + side * 2]:
		return 2
	if low & pos[6 + side * 2] | high & pos[7 + side * 2]:
		return 0
	return 4 if pos[10 + side] == 0 else 3


## Every place for a side; only the first when one is enough.
func places(pos: PackedInt64Array, side: int, one := false, only := -1) -> PackedInt32Array:
	var found := PackedInt32Array()
	var low := pos[0] | pos[2 + side * 2]
	var high := pos[1] | pos[3 + side * 2]
	var gone := pos[10 + side]
	_stamp += 1
	for tip in tips(pos, side):
		for place in _over[tip]:
			if _low[place] & low | _high[place] & high or gone >> piece[place] & 1 or _seen[place] == _stamp:
				continue
			if only >= 0 and piece[place] != only:
				continue
			_seen[place] = _stamp
			found.append(place)
			if one:
				return found
	return found


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	return places(pos, pos[14])


## Big pieces that open corners for this side and shut those of the rival.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var side := pos[14]
	var a := side * 2
	var b := 2 - a
	var low := ~(pos[0] | pos[2 + a])
	var high := ~(pos[1] | pos[3 + a])
	var rival_low := pos[6 + b] & ~pos[0] & ~pos[2 + b]
	var rival_high := pos[7 + b] & ~pos[1] & ~pos[3 + b]
	var keys := PackedInt64Array()
	for place in places(pos, side):
		var score := 0
		var bits := _low[place]
		while bits != 0:
			bits &= bits - 1
			score += 8
		bits = _high[place]
		while bits != 0:
			bits &= bits - 1
			score += 8
		bits = rival_low & _low[place]
		while bits != 0:
			bits &= bits - 1
			score += 6
		bits = rival_high & _high[place]
		while bits != 0:
			bits &= bits - 1
			score += 6
		bits = _tip_low[place] & low
		while bits != 0:
			bits &= bits - 1
			score += 3
		bits = _tip_high[place] & high
		while bits != 0:
			bits &= bits - 1
			score += 3
		keys.append((1000 - score) << 16 | place)
	keys.sort()
	var found := PackedInt32Array()
	for i in mini(WIDTH, keys.size()):
		found.append(keys[i] & 0xFFFF)
	return found


func play(pos: PackedInt64Array, place: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := pos[14]
	var a := side * 2
	next[0] |= _low[place]
	next[1] |= _high[place]
	next[2 + a] |= _side_low[place]
	next[3 + a] |= _side_high[place]
	if next[10 + side] == 0:
		next[6 + a] = 0
		next[7 + a] = 0
	next[6 + a] |= _tip_low[place]
	next[7 + a] |= _tip_high[place]
	next[10 + side] |= 1 << piece[place]
	next[12 + side] -= shapes[piece[place]][0].size()
	next[16] += 1
	next.append(place + SECOND * side)
	if not places(next, 1 - side, true).is_empty():
		next[14] = 1 - side
	elif places(next, side, true).is_empty():
		var ahead := next[13] - next[12]
		next[15] = 2 if ahead == 0 else 0 if ahead > 0 else 1
	return next


func value(pos: PackedInt64Array) -> int:
	if pos[15] == 2:
		return 0
	if pos[15] >= 0:
		return (600000 - pos[16]) * (1 if pos[15] == 0 else -1)
	var total := (pos[13] - pos[12]) * 10
	for side in 2:
		var a := side * 2
		var open_low := pos[6 + a] & ~pos[0] & ~pos[2 + a]
		var open_high := pos[7 + a] & ~pos[1] & ~pos[3 + a]
		var tips_open := mini(count(open_low) + count(open_high), 12)
		total += (tips_open * 5 if tips_open > 0 else -40) * (1 if side == 0 else -1)
	return total


func loud(_pos: PackedInt64Array) -> bool:
	return false
