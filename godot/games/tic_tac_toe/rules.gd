extends RefCounted
## Tic tac toe, plain or with only the last three marks of each side staying.
## A move is a square from 0 to 8.
## Position: [turn, winner: -1 none, 0, 1, 2 draw, moves made, then the squares
## of side 0 from old to new (-1 when there are fewer), then those of side 1]

const LINES := [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]
const ORDER := [4, 0, 2, 6, 8, 1, 3, 5, 7]
const KEPT := 3
const OWN := 3  # where the squares of side 0 begin
const ROOM := 5  # squares remembered for each side
const LONGEST := 60  # moves, then a draw

## Plain tic tac toe between two that make no mistake is always a draw, so even
## the best one errs now and then there.
const PLAIN := [
	{"depth": 1, "nodes": 100, "slip": 0.45, "spread": 3},
	{"depth": 3, "nodes": 3000, "slip": 0.2, "spread": 2},
	{"depth": 9, "nodes": 6000, "slip": 0.07, "spread": 0},
]
const MOVING := [
	{"depth": 1, "nodes": 100, "slip": 0.35, "spread": 3},
	{"depth": 3, "nodes": 3000, "slip": 0.14, "spread": 2},
	{"depth": 6, "nodes": 5000, "slip": 0.04, "spread": 0},
]

var moving := false
var LEVELS: Array:
	get:
		return MOVING if moving else PLAIN


func start(_kind: int, starter: int) -> PackedInt64Array:
	var pos := PackedInt64Array([starter, -1, 0])
	pos.resize(OWN + ROOM * 2)
	for i in range(OWN, pos.size()):
		pos[i] = -1
	return pos


func turn(pos: PackedInt64Array) -> int:
	return pos[0] if pos[1] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[1]


static func marks(pos: PackedInt64Array, side: int) -> PackedInt64Array:
	var all := pos.slice(OWN + side * ROOM, OWN + (side + 1) * ROOM)
	var none := all.find(-1)
	return all if none < 0 else all.slice(0, none)


## The mark that goes when this side moves next, or -1.
func leaving(pos: PackedInt64Array, side: int) -> int:
	return pos[OWN + side * ROOM] if moving and pos[OWN + side * ROOM + KEPT - 1] >= 0 else -1


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	var full := pos.slice(OWN)
	for square in ORDER:
		if not full.has(square):
			found.append(square)
	return found


func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	return moves(pos)


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := pos[0]
	var from := OWN + side * ROOM
	if leaving(pos, side) >= 0:
		for i in KEPT - 1:
			next[from + i] = next[from + i + 1]
		next[from + KEPT - 1] = move
	else:
		next[next.find(-1, from)] = move
	next[2] += 1
	next[0] = 1 - side
	if not line_of(next, side).is_empty():
		next[1] = side
	elif not moving and next[2] == 9 or next[2] >= LONGEST:
		next[1] = 2
	return next


## The three in a row of this side, or nothing.
func line_of(pos: PackedInt64Array, side: int) -> Array:
	var own := marks(pos, side)
	for line in LINES:
		if own.has(line[0]) and own.has(line[1]) and own.has(line[2]):
			return line
	return []


func value(pos: PackedInt64Array) -> int:
	if pos[1] == 2:
		return 0
	if pos[1] >= 0:
		# Sooner is better.
		return (600000 - pos[2]) * (1 if pos[1] == 0 else -1)
	var held := [0, 0, 0, 0, 0, 0, 0, 0, 0]
	for i in range(OWN, pos.size()):
		if pos[i] >= 0:
			held[pos[i]] = 1 if i < OWN + ROOM else 4
	var total := 0
	for line in LINES:
		match held[line[0]] + held[line[1]] + held[line[2]]:
			1:
				total += 1
			2:
				total += 4
			4:
				total -= 1
			8:
				total -= 4
	return total


func loud(_pos: PackedInt64Array) -> bool:
	return false
