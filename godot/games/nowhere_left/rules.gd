extends RefCounted
## Nowhere Left: step to a tile beside you, then knock out any empty tile. Who
## cannot step has lost. A square is y * 8 + x on a 6 by 6 board, so sideways
## steps off one edge land on columns that do not exist.
## Moves: a square to step to, or KNOCK + a square to knock out.
## Position: [tiles still there, square of side 0, of side 1, turn,
## 1 when a tile is to be knocked out, winner or -1, moves made]

const LEVELS := [
	{"depth": 1, "nodes": 500, "slip": 0.3, "spread": 14},
	{"depth": 2, "nodes": 2500, "slip": 0.08, "spread": 5},
	{"depth": 12, "nodes": 9000, "slip": 0.0, "spread": 0},
]
const SIZE := 6
const KNOCK := 64
const ALL := 0x3F | 0x3F << 8 | 0x3F << 16 | 0x3F << 24 | 0x3F << 32 | 0x3F << 40

static var _index := {}


func _init() -> void:
	if _index.is_empty():
		for square in 48:
			_index[1 << square] = square


func start(_kind: int, starter: int) -> PackedInt64Array:
	return PackedInt64Array([ALL, 5 * 8 + 2, 3, starter, 0, -1, 0])


func turn(pos: PackedInt64Array) -> int:
	return pos[3] if pos[5] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[5]


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


static func around(bits: int) -> int:
	var row := bits | bits << 1 | bits >> 1
	return (row | row << 8 | row >> 8) & ALL


## Empty tiles that can be stepped on or knocked out.
static func open_tiles(pos: PackedInt64Array) -> int:
	return pos[0] & ~(1 << pos[1] | 1 << pos[2])


static func steps(pos: PackedInt64Array, side: int) -> int:
	return around(1 << pos[1 + side]) & open_tiles(pos)


func _list(bits: int, more: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	while bits != 0:
		var low := bits & -bits
		found.append(_index[low] + more)
		bits ^= low
	return found


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	return _list(open_tiles(pos), KNOCK) if pos[4] == 1 else _list(steps(pos, pos[3]), 0)


## Only tiles close to the rival are worth knocking out.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	if pos[4] == 0:
		return moves(pos)
	var near := steps(pos, 1 - pos[3])
	if near == 0:
		return moves(pos).slice(0, 1)
	var found := _list(near, KNOCK)
	var wider := around(near) & open_tiles(pos) & ~near & ~around(1 << pos[1 + pos[3]])
	if count(near) < 4:
		found.append_array(_list(wider, KNOCK))
	return found


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	next[6] += 1
	if move < KNOCK:
		next[1 + pos[3]] = move
		next[4] = 1
		return next
	next[0] &= ~(1 << (move - KNOCK))
	next[3] = 1 - pos[3]
	next[4] = 0
	if steps(next, next[3]) == 0:
		next[5] = pos[3]
	return next


## Room to step now, and tiles each side would reach first.
func value(pos: PackedInt64Array) -> int:
	if pos[5] >= 0:
		return (600000 - pos[6]) * (1 if pos[5] == 0 else -1)
	var open := open_tiles(pos)
	var first := pos[3] if pos[4] == 0 else 1 - pos[3]
	var a := 1 << pos[1 + first]
	var b := 1 << pos[2 - first]
	var mine := 0
	var theirs := 0
	for i in 5:
		a = around(a) & open & ~theirs
		mine |= a
		b = around(b) & open & ~mine
		theirs |= b
		a = mine
		b = theirs
		if a == 0 and b == 0:
			break
	var total := (count(mine) - count(theirs)) * 5 * (1 if first == 0 else -1)
	return total + (count(steps(pos, 0)) - count(steps(pos, 1))) * 7


func loud(_pos: PackedInt64Array) -> bool:
	return false
