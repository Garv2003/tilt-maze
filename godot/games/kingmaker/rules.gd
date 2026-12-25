extends RefCounted
## Kingmaker's rules: English draughts on 6x6 or 8x8, on 64-bit boards.
## A square is y * 8 + x and only those with x + y odd are used, so a step off
## one side lands on an unused square and needs no other check.
## A move is from * 64 + to. Each hop of a longer jump is a move of its own.
## Position: [pieces of side 0, of side 1, kings of both, turn, square that must
## jump on or -1, quiet moves, winner: -1 none, 0, 1, 2 draw, moves made]

const LEVELS := [
	{"depth": 1, "nodes": 500, "slip": 0.55, "spread": 12},
	{"depth": 3, "nodes": 3000, "slip": 0.15, "spread": 8},
	{"depth": 16, "nodes": 14000, "slip": 0.0, "spread": 2},
]
const BEGINNER := {"depth": 1, "nodes": 500, "slip": 0.0, "spread": 5}
const SIZES := [6, 6, 8, 8]
const QUIET := 30  # moves without a capture or a step by a man, then a draw
const MIDDLE := (0x3C << 16) | (0x3C << 24) | (0x3C << 32) | (0x3C << 40)

var size := 8
var room := 0
var ends := PackedInt64Array([0, 0])  # the row where each side is crowned
var near := PackedInt64Array([0, 0])  # the half each side wants to reach
var _index := {}  # bit: square


func _init() -> void:
	for square in 63:
		_index[1 << square] = square


func start(kind: int, starter: int) -> PackedInt64Array:
	size = SIZES[kind]
	var off := (8 - size) / 2
	var rows := size / 2 - 1
	room = 0
	ends = PackedInt64Array([0, 0])
	near = PackedInt64Array([0, 0])
	var sides := [0, 0]
	for y in size:
		for x in size:
			if (x + y) % 2 == 0:
				continue
			var bit := 1 << ((y + off) * 8 + x + off)
			room |= bit
			if y == 0:
				ends[0] |= bit
			if y == size - 1:
				ends[1] |= bit
			near[0 if y < size / 2 else 1] |= bit
			if y < rows:
				sides[1] |= bit
			elif y >= size - rows:
				sides[0] |= bit
	return PackedInt64Array([sides[0], sides[1], 0, starter, -1, 0, -1, 0])


static func count(bits: int) -> int:
	var total := 0
	while bits != 0:
		bits &= bits - 1
		total += 1
	return total


func turn(pos: PackedInt64Array) -> int:
	return pos[3] if pos[6] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[6]


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	return ideas(pos)


## Which pieces may go up the board and which down it.
func _climbers(own: int, kings: int, side: int) -> int:
	return own if side == 0 else own & kings


func _sinkers(own: int, kings: int, side: int) -> int:
	return own if side == 1 else own & kings


func can_jump(own: int, other: int, kings: int, side: int) -> bool:
	var free := room & ~(own | other)
	var up := _climbers(own, kings, side)
	var down := _sinkers(own, kings, side)
	return (
		(((((up >> 7) & other) >> 7) | (((up >> 9) & other) >> 9)) & free) != 0
		or (((((down << 7) & other) << 7) | (((down << 9) & other) << 9)) & free) != 0
	)


func can_move(own: int, other: int, kings: int, side: int) -> bool:
	var free := room & ~(own | other)
	var up := _climbers(own, kings, side)
	var down := _sinkers(own, kings, side)
	return (((up >> 7) | (up >> 9) | (down << 7) | (down << 9)) & free) != 0 or can_jump(own, other, kings, side)


## Jumps if there are any, since they must be taken; plain steps otherwise.
func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var side := pos[3]
	var own := pos[side]
	var other := pos[1 - side]
	var free := room & ~(own | other)
	var movers := own if pos[4] < 0 else 1 << pos[4]
	var up := _climbers(movers, pos[2], side)
	var down := _sinkers(movers, pos[2], side)
	var found := PackedInt32Array()
	_collect(found, ((up >> 7) & other) >> 7 & free, 14)
	_collect(found, ((up >> 9) & other) >> 9 & free, 18)
	_collect(found, ((down << 7) & other) << 7 & free, -14)
	_collect(found, ((down << 9) & other) << 9 & free, -18)
	if not found.is_empty():
		return found
	_collect(found, (up >> 7) & free, 7)
	_collect(found, (up >> 9) & free, 9)
	_collect(found, (down << 7) & free, -7)
	_collect(found, (down << 9) & free, -9)
	return found


func _collect(found: PackedInt32Array, landings: int, back: int) -> void:
	while landings != 0:
		var bit := landings & -landings
		landings ^= bit
		var to: int = _index[bit]
		found.append((to + back) * 64 + to)


static func is_jump(move: int) -> bool:
	return absi(move / 64 - move % 64) > 9


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	var next := pos.duplicate()
	var from := move / 64
	var to := move % 64
	var side := pos[3]
	var from_bit := 1 << from
	var to_bit := 1 << to
	var own := (pos[side] ^ from_bit) | to_bit
	var other := pos[1 - side]
	var kings := pos[2]
	var king := kings & from_bit != 0
	if king:
		kings = (kings ^ from_bit) | to_bit
	var jumped := absi(from - to) > 9
	if jumped:
		var hit := 1 << ((from + to) / 2)
		other &= ~hit
		kings &= ~hit
	var crowned := not king and to_bit & ends[side] != 0
	if crowned:
		kings |= to_bit
	next[side] = own
	next[1 - side] = other
	next[2] = kings
	next[5] = pos[5] + 1 if king and not jumped else 0
	next[7] += 1
	# A new king stops; anyone else jumps on while they can.
	if jumped and not crowned:
		var free := room & ~(own | other)
		var up := _climbers(to_bit, kings, side)
		var down := _sinkers(to_bit, kings, side)
		if ((((up >> 7) & other) >> 7) | (((up >> 9) & other) >> 9) | (((down << 7) & other) << 7) | (((down << 9) & other) << 9)) & free:
			next[4] = to
			return next
	next[4] = -1
	next[3] = 1 - side
	if not can_move(other, own, kings, 1 - side):
		next[6] = side
	elif next[5] >= QUIET:
		next[6] = 2
	return next


## Judge only when no capture is waiting.
func loud(pos: PackedInt64Array) -> bool:
	return pos[4] >= 0 or can_jump(pos[pos[3]], pos[1 - pos[3]], pos[2], pos[3])


func value(pos: PackedInt64Array) -> int:
	match pos[6]:
		0:
			return 600000 - pos[7] * 100
		1:
			return -600000 + pos[7] * 100
		2:
			return 0
	var a := pos[0]
	var b := pos[1]
	var kings := pos[2]
	var many_a := count(a)
	var many_b := count(b)
	var lead := 100 * (many_a - many_b) + 60 * (count(a & kings) - count(b & kings))
	var total := lead
	total += 5 * (count(a & near[0] & ~kings) - count(b & near[1] & ~kings))
	total += 3 * (count(a & MIDDLE) - count(b & MIDDLE))
	total += 9 * (count(a & ends[1] & ~kings) - count(b & ends[0] & ~kings))
	# Whoever is ahead should trade, and then close in.
	total += lead * (24 - many_a - many_b) / 60
	if many_a + many_b <= 8 and absi(lead) >= 60:
		total += -_apart(a & kings, b) if lead > 0 else _apart(b & kings, a)
	return total


## How far these kings are from the nearest rival piece, added up.
func _apart(kings: int, rivals: int) -> int:
	var total := 0
	while kings != 0:
		var bit := kings & -kings
		kings ^= bit
		var here: int = _index[bit]
		var least := 9
		var left := rivals
		while left != 0:
			var other := left & -left
			left ^= other
			var there: int = _index[other]
			least = mini(least, maxi(absi(here % 8 - there % 8), absi(here / 8 - there / 8)))
		total += least * 4
	return total
