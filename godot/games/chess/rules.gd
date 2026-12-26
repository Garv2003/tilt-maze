extends RefCounted
## All the rules of chess, on core.gd. Position: 64 squares, then what is named
## below, then the keys of every position since the last capture or pawn move.

const Core := preload("res://games/chess/core.gd")

const TURN := 64
const RIGHTS := 65
const OPEN := 66
const QUIET := 67
const WINNER := 68  # -1 none, 0, 1, 2 draw
const REASON := 69
const PAST := 70

enum Reason { NONE, MATE, STALEMATE, THREE_TIMES, FIFTY, TOO_LITTLE }

const LEVELS := [
	{"depth": 1, "nodes": 300, "slip": 0.42, "spread": 90, "calm": false},
	{"depth": 1, "nodes": 6000, "slip": 0.16, "spread": 60, "calm": true},
	{"depth": 20, "nodes": 60000, "slip": 0.0, "spread": 6, "calm": true},
]
const BACK := [Core.ROOK, Core.KNIGHT, Core.BISHOP, Core.QUEEN, Core.KING, Core.BISHOP, Core.KNIGHT, Core.ROOK]

var _core := Core.new()


## The side that begins has its king right of its queen, as white does.
func start(_kind: int, starter: int) -> PackedInt64Array:
	var pos := PackedInt64Array()
	pos.resize(PAST)
	for x in 8:
		var piece: int = BACK[x if starter == 0 else 7 - x]
		pos[x] = -piece
		pos[8 + x] = -Core.PAWN
		pos[48 + x] = Core.PAWN
		pos[56 + x] = piece
	pos[TURN] = starter
	pos[RIGHTS] = 15
	pos[OPEN] = -1
	pos[WINNER] = -1
	return _with_key(pos)


## From the usual way of writing positions, for tests.
func read(text: String) -> PackedInt64Array:
	var parts := text.split(" ")
	var pos := PackedInt64Array()
	pos.resize(PAST)
	var at := 0
	for letter in parts[0]:
		if letter == "/":
			continue
		if letter.is_valid_int():
			at += int(letter)
			continue
		var piece := " pnbrqk".find(letter.to_lower())
		pos[at] = -piece if letter == letter.to_lower() else piece
		at += 1
	pos[TURN] = 0 if parts[1] == "w" else 1
	for i in 4:
		if "KQkq"[i] in parts[2]:
			pos[RIGHTS] |= 1 << i
	pos[OPEN] = -1 if parts[3] == "-" else (8 - int(parts[3][1])) * 8 + "abcdefgh".find(parts[3][0])
	pos[QUIET] = int(parts[4]) if parts.size() > 4 else 0
	pos[WINNER] = -1
	return _with_key(pos)


func _with_key(pos: PackedInt64Array) -> PackedInt64Array:
	load_into(_core, pos)
	pos.append(_core.key)
	return pos


static func load_into(core: Core, pos: PackedInt64Array) -> void:
	for square in 64:
		core.b[square] = pos[square]
	core.side = 1 if pos[TURN] == 0 else -1
	core.rights = pos[RIGHTS]
	core.open = pos[OPEN]
	core.quiet = pos[QUIET]
	core.settle()


func turn(pos: PackedInt64Array) -> int:
	return pos[TURN] if pos[WINNER] < 0 else -1


func result(pos: PackedInt64Array) -> int:
	return pos[WINNER]


## Every legal move.
func moves(pos: PackedInt64Array) -> PackedInt32Array:
	if pos[WINNER] >= 0:
		return PackedInt32Array()
	load_into(_core, pos)
	return legal(_core)


static func legal(core: Core) -> PackedInt32Array:
	var found := PackedInt32Array()
	for one in core.moves():
		var move := one & 0xFFFF
		core.make(move)
		if not core.unlawful():
			found.append(move)
		core.take_back(move)
	return found


func ideas(pos: PackedInt64Array) -> PackedInt32Array:
	return moves(pos)


func play(pos: PackedInt64Array, move: int) -> PackedInt64Array:
	load_into(_core, pos)
	_core.make(move)
	var next := pos.duplicate()
	for square in 64:
		next[square] = _core.b[square]
	next[TURN] = 1 - pos[TURN]
	next[RIGHTS] = _core.rights
	next[OPEN] = _core.open
	next[QUIET] = _core.quiet
	if _core.quiet == 0:
		next.resize(PAST)
	next.append(_open_matters(_core))
	_judge(next)
	return next


## The key of a position. A jumped square only counts while a pawn can take
## there, or two equal positions would look different.
static func _open_matters(core: Core) -> int:
	if core.open < 0:
		return core.key
	for move in legal(core):
		if move >> 6 & 63 == core.open and absi(core.b[move & 63]) == Core.PAWN:
			return core.key
	var kept := core.open
	core.open = -1
	core.settle()
	var key := core.key
	core.open = kept
	core.settle()
	return key


func _judge(pos: PackedInt64Array) -> void:
	var stuck := legal(_core).is_empty()
	if stuck and _core.in_check():
		pos[WINNER] = 1 - pos[TURN]
		pos[REASON] = Reason.MATE
		return
	var why := Reason.NONE
	if stuck:
		why = Reason.STALEMATE
	elif too_little(pos):
		why = Reason.TOO_LITTLE
	elif pos.slice(PAST).count(pos[-1]) >= 3:
		why = Reason.THREE_TIMES
	elif pos[QUIET] >= 100:
		why = Reason.FIFTY
	if why != Reason.NONE:
		pos[WINNER] = 2
		pos[REASON] = why


## Nobody can ever give mate: bare kings, one light piece, or only bishops that
## all walk on squares of one shade.
static func too_little(pos: PackedInt64Array) -> bool:
	var light := 0
	var bishops := [0, 0]
	for square in 64:
		match absi(pos[square]):
			Core.PAWN, Core.ROOK, Core.QUEEN:
				return false
			Core.KNIGHT:
				light += 1
			Core.BISHOP:
				light += 1
				bishops[(square / 8 + square) % 2] += 1
	return light <= 1 or light == bishops[0] or light == bishops[1]


func check(pos: PackedInt64Array) -> bool:
	load_into(_core, pos)
	return _core.in_check()


static func material(pos: PackedInt64Array, side: int) -> int:
	var total := 0
	for square in 64:
		var piece := pos[square] * (1 if side == 0 else -1)
		if piece > 0:
			total += [0, 1, 3, 3, 5, 9, 0][piece]
	return total
