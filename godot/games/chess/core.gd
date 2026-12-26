extends RefCounted
## A chess board that makes and takes back moves quickly. rules.gd uses it for
## what is legal and mind.gd for thinking ahead.
##
## Squares are y * 8 + x from the top left. Pieces are 1 to 6 for side 0, which
## moves up, and -1 to -6 for side 1. A move is from + to * 64 + promotion *
## 4096. The king may start on column 3 or 4, so either side can be the one that
## begins, which in chess decides where the king stands.

const PAWN := 1
const KNIGHT := 2
const BISHOP := 3
const ROOK := 4
const QUEEN := 5
const KING := 6
const VALUE := [0, 100, 320, 330, 500, 900, 0]
const STEPS := [-8, 1, 8, -1, -7, 9, 7, -9]  # straight, then diagonal

# How good a square is, seen from side 0, in hundredths of a pawn.
const PLACES := [
	[],
	[0, 0, 0, 0, 0, 0, 0, 0, 60, 60, 60, 60, 60, 60, 60, 60, 20, 22, 26, 34, 34, 26, 22, 20, 8, 8, 14, 28, 28, 14, 8, 8,
	2, 2, 6, 24, 24, 6, 2, 2, 4, -2, 0, 4, 4, 0, -2, 4, 4, 8, 8, -20, -20, 8, 8, 4, 0, 0, 0, 0, 0, 0, 0, 0],
	[-50, -40, -30, -30, -30, -30, -40, -50, -40, -20, 0, 0, 0, 0, -20, -40, -30, 0, 10, 15, 15, 10, 0, -30, -30, 5, 15, 20, 20, 15, 5, -30,
	-30, 5, 15, 20, 20, 15, 5, -30, -30, 5, 12, 14, 14, 12, 5, -30, -40, -20, 0, 5, 5, 0, -20, -40, -50, -36, -30, -30, -30, -30, -36, -50],
	[-20, -10, -10, -10, -10, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 10, 10, 5, 0, -10, -10, 5, 6, 10, 10, 6, 5, -10,
	-10, 0, 12, 10, 10, 12, 0, -10, -10, 8, 8, 8, 8, 8, 8, -10, -10, 8, 0, 4, 4, 0, 8, -10, -20, -10, -14, -10, -10, -14, -10, -20],
	[0, 0, 0, 0, 0, 0, 0, 0, 8, 12, 12, 12, 12, 12, 12, 8, -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5, 0, 0, 2, 8, 8, 2, 0, 0],
	[-20, -10, -10, -5, -5, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 5, 5, 5, 0, -10, -5, 0, 5, 5, 5, 5, 0, -5,
	-5, 0, 5, 5, 5, 5, 0, -5, -10, 3, 4, 4, 4, 4, 3, -10, -10, 0, 2, 2, 2, 2, 0, -10, -20, -10, -8, -4, -4, -8, -10, -20],
	[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
]
const KING_EARLY := [-60, -60, -60, -60, -60, -60, -60, -60, -50, -50, -50, -50, -50, -50, -50, -50, -40, -50, -50, -60, -60, -50, -50, -40, -30, -40, -40, -50, -50, -40, -40, -30,
	-20, -30, -30, -40, -40, -30, -30, -20, -10, -20, -20, -25, -25, -20, -20, -10, 14, 10, -8, -14, -14, -8, 10, 14, 18, 32, 14, -6, -6, 14, 32, 18]
const KING_LATE := [-50, -35, -25, -20, -20, -25, -35, -50, -30, -10, 0, 5, 5, 0, -10, -30, -25, 0, 20, 28, 28, 20, 0, -25, -20, 5, 28, 38, 38, 28, 5, -20,
	-20, 5, 28, 38, 38, 28, 5, -20, -25, 0, 20, 28, 28, 20, 0, -25, -30, -15, 0, 5, 5, 0, -15, -30, -50, -35, -25, -20, -20, -25, -35, -50]

static var _hops: Array[PackedInt32Array] = []  # knight moves from each square
static var _near: Array[PackedInt32Array] = []  # king moves
static var _rays: Array[PackedInt32Array] = []  # square * 8 + direction
static var _worth := PackedInt32Array()  # (piece + 6) * 64 + square
static var _keys := PackedInt64Array()  # the same, then rights, open squares and turn

var b := PackedInt32Array()
var side := 1  # 1 for side 0, -1 for side 1
var rights := 0  # 1 and 2: side 0 may castle towards column 7 and 0; 4 and 8: side 1
var open := -1  # the square a pawn just jumped over
var quiet := 0  # half moves since a capture or a pawn move
var kings := PackedInt32Array([0, 0])
var score := 0  # material and places, good for side 0 when positive
var force := 0  # material of both without pawns and kings
var key := 0

var _old: Array[PackedInt64Array] = []  # to take moves back
var _depth := 0


func _init() -> void:
	b.resize(64)
	for i in 80:
		_old.append(PackedInt64Array([0, 0, 0, 0, 0, 0, 0]))
	if _hops.is_empty():
		_prepare()


static func _prepare() -> void:
	for square in 64:
		var x := square % 8
		var y := square / 8
		var hops := PackedInt32Array()
		var near := PackedInt32Array()
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var there := Rect2i(0, 0, 8, 8).has_point(Vector2i(x + dx, y + dy))
				if there and absi(dx * dy) == 2:
					hops.append(square + dy * 8 + dx)
				if there and maxi(absi(dx), absi(dy)) == 1:
					near.append(square + dy * 8 + dx)
		_hops.append(hops)
		_near.append(near)
		for way in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var ray := PackedInt32Array()
			var at: Vector2i = Vector2i(x, y) + way
			while Rect2i(0, 0, 8, 8).has_point(at):
				ray.append(at.y * 8 + at.x)
				at += way
			_rays.append(ray)
	var random := RandomNumberGenerator.new()
	random.seed = 20261226
	_worth.resize(13 * 64)
	for i in 13 * 64 + 16 + 65 + 1:
		_keys.append((random.randi() << 32) ^ random.randi())
	for piece in range(1, 7):
		for square in 64:
			_worth[(piece + 6) * 64 + square] = VALUE[piece] + PLACES[piece][square]
			_worth[(6 - piece) * 64 + square] = -VALUE[piece] - PLACES[piece][square ^ 56]


## Works out what is kept along with the board after it was set by hand.
func settle() -> void:
	score = 0
	force = 0
	key = 0
	_depth = 0
	for square in 64:
		var piece := b[square]
		if piece == 0:
			continue
		score += _worth[(piece + 6) * 64 + square]
		key ^= _keys[(piece + 6) * 64 + square]
		if absi(piece) == KING:
			kings[0 if piece > 0 else 1] = square
		elif absi(piece) != PAWN:
			force += VALUE[absi(piece)]
	key ^= _keys[832 + rights] ^ _keys[848 + open + 1]
	if side < 0:
		key ^= _keys[913]


## Is this square under attack by the side `by` (1 or -1)?
func attacked(square: int, by: int) -> bool:
	for at in _hops[square]:
		if b[at] == KNIGHT * by:
			return true
	# A pawn of side 0 attacks upwards, so it stands below.
	var x := square & 7
	var row := square + 8 * by
	if row >= 0 and row < 64:
		if x > 0 and b[row - 1] == by or x < 7 and b[row + 1] == by:
			return true
	var queen := QUEEN * by
	var base := square * 8
	for way in 8:
		var slider := (ROOK if way < 4 else BISHOP) * by
		for at in _rays[base + way]:
			var piece := b[at]
			if piece != 0:
				if piece == slider or piece == queen:
					return true
				break
	return maxi(absi(x - (kings[0 if by > 0 else 1] & 7)), absi((square >> 3) - (kings[0 if by > 0 else 1] >> 3))) == 1


func in_check() -> bool:
	return attacked(kings[0 if side > 0 else 1], -side)


## Every move that may still leave the own king in check. Bits above 16 tell
## which to try first, so after sort() the best guess is last.
func moves(only_captures := false) -> PackedInt32Array:
	var found := PackedInt32Array()
	for square in 64:
		var piece := b[square] * side
		if piece <= 0:
			continue
		match piece:
			PAWN:
				_pawn(found, square, only_captures)
			KNIGHT:
				for to in _hops[square]:
					var hit := b[to] * side
					if hit < 0:
						found.append(square | to << 6 | (1000 - hit * 16 - 2) << 16)
					elif hit == 0 and not only_captures:
						found.append(square | to << 6 | (300 + PLACES[2][to] - PLACES[2][square]) << 16)
			KING:
				for to in _near[square]:
					var hit := b[to] * side
					if hit < 0:
						found.append(square | to << 6 | (1000 - hit * 16 - 6) << 16)
					elif hit == 0 and not only_captures:
						found.append(square | to << 6 | 280 << 16)
				if not only_captures:
					_castle(found, square)
			_:
				var first := 4 if piece == BISHOP else 0
				var stop := 4 if piece == ROOK else 8
				var places: Array = PLACES[piece]
				for way in range(first, stop):
					for to in _rays[square * 8 + way]:
						var hit := b[to] * side
						if hit > 0:
							break
						if hit < 0:
							found.append(square | to << 6 | (1000 - hit * 16 - piece) << 16)
							break
						if not only_captures:
							found.append(square | to << 6 | (300 + places[to] - places[square]) << 16)
	return found


func _pawn(found: PackedInt32Array, square: int, only_captures: bool) -> void:
	var ahead := square - 8 * side
	var x := square & 7
	var last := ahead < 8 or ahead >= 56
	for to in [ahead - 1 if x > 0 else -1, ahead + 1 if x < 7 else -1]:
		if to >= 0 and (b[to] * side < 0 or to == open):
			_step(found, square, to, last, 1000 - b[to] * side * 16 - 1)
	if b[ahead] != 0:
		return
	if last:
		_step(found, square, ahead, true, 900)
	elif not only_captures:
		_step(found, square, ahead, false, 306)
		var start := 6 if side > 0 else 1
		if square >> 3 == start and b[ahead - 8 * side] == 0:
			found.append(square | (ahead - 8 * side) << 6 | 312 << 16)


func _step(found: PackedInt32Array, from: int, to: int, last: bool, order: int) -> void:
	if not last:
		found.append(from | to << 6 | order << 16)
		return
	for piece in [KNIGHT, BISHOP, ROOK, QUEEN]:
		found.append(from | to << 6 | piece << 12 | (order + (90 if piece == QUEEN else -700)) << 16)


func _castle(found: PackedInt32Array, king: int) -> void:
	var own := rights if side > 0 else rights >> 2
	if own & 3 == 0 or attacked(king, -side):
		return
	var row := king & 56
	for i in 2:
		if not own & (1 << i):
			continue
		var rook := row + (7 if i == 0 else 0)
		var way := 1 if i == 0 else -1
		var clear := true
		var at := king + way
		while at != rook:
			clear = clear and b[at] == 0
			at += way
		if clear and not attacked(king + way, -side):
			found.append(king | (king + way * 2) << 6 | 380 << 16)


func make(move: int) -> void:
	var from := move & 63
	var to := move >> 6 & 63
	var promoted := move >> 12 & 7
	var piece := b[from]
	var taken := b[to]
	var old := _old[_depth]
	_depth += 1
	old[0] = taken
	old[1] = rights
	old[2] = open
	old[3] = quiet
	old[4] = score
	old[5] = force
	old[6] = key
	quiet += 1
	var hash := key ^ _keys[832 + rights] ^ _keys[848 + open + 1] ^ _keys[(piece + 6) * 64 + from]
	score -= _worth[(piece + 6) * 64 + from]
	b[from] = 0
	if taken != 0:
		quiet = 0
		score -= _worth[(taken + 6) * 64 + to]
		hash ^= _keys[(taken + 6) * 64 + to]
		var kind := absi(taken)
		if kind != PAWN:
			force -= VALUE[kind]
	var next := -1
	if piece == side:
		quiet = 0
		if to == open:
			# The pawn taken in passing stands behind the square.
			var passed := to + 8 * side
			b[passed] = 0
			score -= _worth[(6 - side) * 64 + passed]
			hash ^= _keys[(6 - side) * 64 + passed]
		elif absi(to - from) == 16:
			next = (from + to) >> 1
		if promoted > 0:
			piece = promoted * side
			force += VALUE[promoted]
	elif piece == KING * side:
		kings[0 if side > 0 else 1] = to
		if absi(to - from) == 2:
			_move_rook((from & 56) + (7 if to > from else 0), (from + to) >> 1)
			hash ^= _keys[(ROOK * side + 6) * 64 + (from & 56) + (7 if to > from else 0)] ^ _keys[(ROOK * side + 6) * 64 + ((from + to) >> 1)]
	b[to] = piece
	score += _worth[(piece + 6) * 64 + to]
	hash ^= _keys[(piece + 6) * 64 + to]
	if rights != 0:
		for square in [from, to]:
			match square:
				63:
					rights &= ~1
				56:
					rights &= ~2
				7:
					rights &= ~4
				0:
					rights &= ~8
		if piece == KING * side:
			rights &= ~3 if side > 0 else ~12
	open = next
	side = -side
	key = hash ^ _keys[832 + rights] ^ _keys[848 + open + 1] ^ _keys[913]


func _move_rook(from: int, to: int) -> void:
	var rook := b[from]
	b[from] = 0
	b[to] = rook
	score += _worth[(rook + 6) * 64 + to] - _worth[(rook + 6) * 64 + from]


func take_back(move: int) -> void:
	_depth -= 1
	var old := _old[_depth]
	side = -side
	var from := move & 63
	var to := move >> 6 & 63
	var piece := b[to] if move >> 12 & 7 == 0 else side
	b[from] = piece
	b[to] = old[0]
	if piece == side and to == old[2] and (from ^ to) & 7 != 0:
		b[to + 8 * side] = -side
	elif piece == KING * side:
		kings[0 if side > 0 else 1] = from
		if absi(to - from) == 2:
			var corner := (from & 56) + (7 if to > from else 0)
			b[corner] = b[(from + to) >> 1]
			b[(from + to) >> 1] = 0
	rights = old[1]
	open = old[2]
	quiet = old[3]
	score = old[4]
	force = old[5]
	key = old[6]


## Did the last move leave the mover's own king in check?
func unlawful() -> bool:
	return attacked(kings[0 if side < 0 else 1], side)


## How good the position is for the side to move.
func value() -> int:
	var late := clampi(12 - force / 220, 0, 12)  # 0 with all pieces, 12 with few
	var a := kings[0]
	var c := kings[1] ^ 56
	var total := score
	total += (KING_EARLY[a] * (12 - late) + KING_LATE[a] * late) / 12
	total -= (KING_EARLY[c] * (12 - late) + KING_LATE[c] * late) / 12
	if late >= 9 and absi(score) > 350:
		# Winning: drive the other king to the edge and come closer.
		var weak := kings[1] if score > 0 else kings[0]
		var edge := maxi(absi((weak & 7) * 2 - 7), absi((weak >> 3) * 2 - 7))
		var apart := absi((kings[0] & 7) - (kings[1] & 7)) + absi((kings[0] >> 3) - (kings[1] >> 3))
		total += (edge * 9 - apart * 6) * (1 if score > 0 else -1)
	return total * side + 8
