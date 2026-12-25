extends RefCounted
## Flip Side's rules on two 64-bit boards. A square is y * 8 + x; the small
## board sits in the middle of the big one.
## Position: [side 0, side 1, turn or 2 when over, discs, moves of the turn]

const LEVELS := [
	{"depth": 1, "nodes": 500, "slip": 0.9, "spread": 20},
	{"depth": 2, "nodes": 3000, "slip": 0.35, "spread": 25},
	{"depth": 12, "nodes": 14000, "slip": 0.0, "spread": 2},
]
const SIZES := [6, 8, 8, 8]
const INSIDE := 0x7E7E7E7E7E7E7E7E
## What a shift to the right by 1, 7, 8 and 9 may leave: >> copies the top bit.
const STEPS := [1, 7, 8, 9]
const KEEP := [0x7FFFFFFFFFFFFFFF, 0x01FFFFFFFFFFFFFF, 0x00FFFFFFFFFFFFFF, 0x007FFFFFFFFFFFFF]

var size := 8
var room := -1
var order := PackedInt32Array()  # squares, good ones first
var corners := PackedInt64Array()
var beside := PackedInt64Array()  # squares that touch each corner on an edge
var inner := PackedInt64Array()  # and the one diagonal to it
var edges := 0


func start(kind: int, starter: int) -> PackedInt64Array:
	_shape(SIZES[kind])
	var a := (1 << 28) | (1 << 35)
	var b := (1 << 27) | (1 << 36)
	return PackedInt64Array([a, b, starter, 4, reach(a, b) if starter == 0 else reach(b, a)])


func _shape(side: int) -> void:
	if side == size and not order.is_empty():
		return
	size = side
	var off := (8 - size) / 2
	var far := 7 - off
	room = 0
	edges = 0
	corners.clear()
	beside.clear()
	inner.clear()
	for y in [off, far]:
		for x in [off, far]:
			var dx := 1 if x == off else -1
			var dy := 1 if y == off else -1
			corners.append(1 << (y * 8 + x))
			beside.append((1 << (y * 8 + x + dx)) | (1 << ((y + dy) * 8 + x)))
			inner.append(1 << ((y + dy) * 8 + x + dx))
	var ranked := []
	for y in range(off, far + 1):
		for x in range(off, far + 1):
			var bit := 1 << (y * 8 + x)
			room |= bit
			var rank := 2
			if y in [off, far] or x in [off, far]:
				rank = 1
				edges |= bit
			for i in 4:
				if bit == corners[i]:
					rank = 0
				elif bit & beside[i]:
					rank = 3
				elif bit == inner[i]:
					rank = 4
			ranked.append([rank, y * 8 + x])
	ranked.sort()
	order.clear()
	for pair in ranked:
		order.append(pair[1])


static func count(bits: int) -> int:
	bits = bits - ((bits >> 1) & 0x5555555555555555)
	bits = (bits & 0x3333333333333333) + ((bits >> 2) & 0x3333333333333333)
	bits = (bits + (bits >> 4)) & 0x0F0F0F0F0F0F0F0F
	bits += bits >> 8
	bits += bits >> 16
	return (bits + (bits >> 32)) & 127


## Every square where `own` can go, as bits.
func reach(own: int, other: int) -> int:
	var free := room & ~(own | other)
	var found := 0
	for i in 4:
		var by: int = STEPS[i]
		var keep: int = KEEP[i]
		var through := other if by == 8 else other & INSIDE
		var run := through & (own << by)
		while run != 0:
			run <<= by
			found |= run & free
			run &= through
		run = through & (own >> by) & keep
		while run != 0:
			run = (run >> by) & keep
			found |= run & free
			run &= through
	return found


## The discs that turn when `own` goes on a square, as bits.
func flips(own: int, other: int, square: int) -> int:
	var bit := 1 << square
	var all := 0
	for i in 4:
		var by: int = STEPS[i]
		var keep: int = KEEP[i]
		var through := other if by == 8 else other & INSIDE
		var line := 0
		var run := through & (bit << by)
		while run != 0:
			line |= run
			run <<= by
			if run & own:
				all |= line
				break
			run &= through
		line = 0
		run = through & (bit >> by) & keep
		while run != 0:
			line |= run
			run = (run >> by) & keep
			if run & own:
				all |= line
				break
			run &= through
	return all


func turn(pos: PackedInt64Array) -> int:
	var side := pos[2]
	return side if side < 2 else -1


func moves(pos: PackedInt64Array) -> PackedInt32Array:
	return ideas(pos)


func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	var can := pos[4]
	for square in order:
		if (can >> square) & 1:
			found.append(square)
	return found


## Someone who cannot move is passed over; when neither can, it is over.
func play(pos: PackedInt64Array, square: int) -> PackedInt64Array:
	var side := pos[2]
	var own := pos[side]
	var other := pos[1 - side]
	var turned := flips(own, other, square)
	own |= turned | (1 << square)
	other &= ~turned
	var next := pos.duplicate()
	next[side] = own
	next[1 - side] = other
	next[3] += 1
	next[2] = 1 - side
	next[4] = reach(other, own)
	if next[4] == 0:
		next[4] = reach(own, other)
		next[2] = side if next[4] != 0 else 2
	return next


func loud(_pos: PackedInt64Array) -> bool:
	return false


func value(pos: PackedInt64Array) -> int:
	var a := pos[0]
	var b := pos[1]
	if pos[2] == 2:
		var lead := count(a) - count(b)
		return signi(lead) * 600000 + lead * 100
	var total := 0
	for i in 4:
		if a & corners[i]:
			total += 90
			total += 18 * count(a & beside[i])
		elif b & corners[i]:
			total -= 90
			total -= 18 * count(b & beside[i])
		else:
			total -= 14 * (count(a & beside[i]) - count(b & beside[i]))
			if a & inner[i]:
				total -= 42
			elif b & inner[i]:
				total += 42
	var side := pos[2]
	var can := count(pos[4])
	var rival := count(reach(b, a) if side == 0 else reach(a, b))
	total += (can - rival) * (7 if side == 0 else -7)
	total += 4 * (count(a & edges) - count(b & edges))
	return total


func result(pos: PackedInt64Array) -> int:
	var lead := count(pos[0]) - count(pos[1])
	return 0 if lead > 0 else 1 if lead < 0 else 2
