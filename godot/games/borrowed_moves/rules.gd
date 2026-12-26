extends RefCounted
## Borrowed Moves: five cards lie open, two for each side and one waiting. A
## card used goes to the waiting place and its user takes the one that lay there.
## Win by taking the rival's leader, or by walking your own to the far gate.
## Squares are y * 5 + x. A move is card * 1024 + from * 32 + to, with card 0 or
## 1 of the mover. When no card fits, one is handed over: from and to are both 31.
## Position: [men of side 0, of side 1, leader 0, leader 1, cards of side 0
## twice, of side 1 twice, the waiting card, turn, winner: -1 none, 0, 1, 2 draw,
## moves since a man was taken, moves made]

const LEVELS := [
	{"depth": 2, "nodes": 900, "slip": 0.35, "spread": 45},
	{"depth": 2, "nodes": 2500, "slip": 0.1, "spread": 8},
	{"depth": 10, "nodes": 9000, "slip": 0.0, "spread": 1},
]
const SIZE := 5
const GATES := [2, 22]  # where the leader of side 0 and of side 1 wants to go
const HAND := 31
const QUIET := 40  # moves without a man taken, then a draw

## Name and steps as [sideways, forwards], our own patterns.
const CARDS := [
	["Fork", [[-1, 1], [1, 1], [0, -2]]],
	["Gate", [[-2, 1], [2, 1], [0, -1]]],
	["Left hook", [[0, 1], [-1, 1], [1, -1]]],
	["Right hook", [[0, 1], [1, 1], [-1, -1]]],
	["Slide", [[-2, 0], [2, 0], [0, 1], [0, -1]]],
	["Hop", [[0, 2], [-1, 0], [1, 0]]],
	["Left leap", [[-2, 1], [1, 0], [0, -1]]],
	["Right leap", [[2, 1], [-1, 0], [0, -1]]],
	["Kite", [[0, 1], [-1, 0], [1, 0], [0, -2]]],
	["Arrow", [[0, 1], [-2, -1], [2, -1]]],
	["Wings", [[-2, 0], [2, 0], [-1, 1], [1, 1]]],
	["Anchor", [[0, 2], [-1, -1], [1, -1]]],
]

var rng := RandomNumberGenerator.new()
var fixed: Array = []  # cards for a test, instead of a shuffled five

static var _to: Array[PackedInt32Array] = []  # side, card, square -> squares
static var _mask := PackedInt32Array()  # the same as bits


func _init() -> void:
	if not _to.is_empty():
		return
	for side in 2:
		for card in CARDS.size():
			for square in 25:
				var found := PackedInt32Array()
				var bits := 0
				for step in CARDS[card][1]:
					var way := Vector2i(step[0], -step[1]) * (1 if side == 0 else -1)
					var at := Vector2i(square % 5, square / 5) + way
					if Rect2i(0, 0, 5, 5).has_point(at):
						found.append(at.y * 5 + at.x)
						bits |= 1 << (at.y * 5 + at.x)
				_to.append(found)
				_mask.append(bits)


static func targets(side: int, card: int, square: int) -> PackedInt32Array:
	return _to[(side * CARDS.size() + card) * 25 + square]


func start(_kind: int, starter: int) -> PackedInt64Array:
	var cards: Array = fixed
	if cards.is_empty():
		cards = range(CARDS.size())
		for i in range(cards.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var kept: int = cards[i]
			cards[i] = cards[j]
			cards[j] = kept
	return PackedInt64Array([31 << 20, 31, 22, 2, cards[0], cards[1], cards[2], cards[3], cards[4], starter, -1, 0, 0])


func turn(pos: PackedInt64Array) -> int:
	return pos[9] if pos[10] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[10]


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	return ideas(pos)


## Winning moves first, then those that take a man, then the rest.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var side := pos[9]
	var own := pos[side]
	var other := pos[1 - side]
	var prize := pos[3 - side]
	var first := PackedInt32Array()
	var second := PackedInt32Array()
	var rest := PackedInt32Array()
	for slot in 2:
		var base := (side * CARDS.size() + pos[4 + side * 2 + slot]) * 25
		for square in 25:
			if not own >> square & 1:
				continue
			for to in _to[base + square]:
				if own >> to & 1:
					continue
				var move := slot << 10 | square << 5 | to
				if to == prize or square == pos[2 + side] and to == GATES[side]:
					first.append(move)
				elif other >> to & 1:
					second.append(move)
				else:
					rest.append(move)
	first.append_array(second)
	first.append_array(rest)
	if first.is_empty():
		first.append(HAND << 5 | HAND)
		first.append(1 << 10 | HAND << 5 | HAND)
	return first


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var side := pos[9]
	var slot := 4 + side * 2 + (move >> 10)
	next[slot] = pos[8]
	next[8] = pos[slot]
	next[9] = 1 - side
	next[11] += 1
	next[12] += 1
	var from := move >> 5 & 31
	var to := move & 31
	if from != HAND:
		next[side] = pos[side] & ~(1 << from) | 1 << to
		if pos[1 - side] >> to & 1:
			next[1 - side] = pos[1 - side] & ~(1 << to)
			next[11] = 0
		if from == pos[2 + side]:
			next[2 + side] = to
			if to == GATES[side]:
				next[10] = side
		if to == pos[3 - side]:
			next[10] = side
	if next[10] < 0 and next[11] >= QUIET:
		next[10] = 2
	return next


## Every square a side can step to or strike.
static func reach(pos: PackedInt64Array, side: int) -> int:
	var bits := 0
	var one := (side * CARDS.size() + pos[4 + side * 2]) * 25
	var two := (side * CARDS.size() + pos[5 + side * 2]) * 25
	var own := pos[side]
	for square in 25:
		if own >> square & 1:
			bits |= _mask[one + square] | _mask[two + square]
	return bits


## Could this side win with its next move?
static func can_win(pos: PackedInt64Array, side: int) -> bool:
	if reach(pos, side) >> pos[3 - side] & 1:
		return true
	return _leader_reach(pos, side) >> GATES[side] & 1 == 1 and not pos[side] >> GATES[side] & 1


static func _leader_reach(pos: PackedInt64Array, side: int) -> int:
	var base := side * CARDS.size()
	return _mask[(base + pos[4 + side * 2]) * 25 + pos[2 + side]] | _mask[(base + pos[5 + side * 2]) * 25 + pos[2 + side]]


func value(pos: PackedInt64Array) -> int:
	if pos[10] == 2:
		return 0
	if pos[10] >= 0:
		return (600000 - pos[12]) * (1 if pos[10] == 0 else -1)
	var side := pos[9]
	var sign := 1 if side == 0 else -1
	if can_win(pos, side):
		return (600000 - pos[12] - 1) * sign
	var mine := reach(pos, side)
	var theirs := reach(pos, 1 - side)
	var total := (count(pos[side]) - count(pos[1 - side])) * 100
	if mine & pos[1 - side]:
		total += 45
	total += (count(mine) - count(theirs)) * 3
	if theirs >> pos[2 + side] & 1:
		total -= 20
	for who in 2:
		var gate: int = GATES[who]
		var gap: int = maxi(absi(gate % 5 - pos[2 + who] % 5), absi(gate / 5 - pos[2 + who] / 5))
		total += (4 - gap) * 5 * (1 if who == side else -1)
	return total * sign


func loud(_pos: PackedInt64Array) -> bool:
	return false
