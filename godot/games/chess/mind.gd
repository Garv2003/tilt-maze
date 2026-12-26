extends "res://shared/mind.gd"
## Thinks about chess a slice at a time. The shared one copies a position for
## every move, which is too slow here; this one makes and takes back moves on
## one board, remembers positions it has seen, and follows captures to the end.

const Core := preload("res://games/chess/core.gd")
const Rules := preload("res://games/chess/rules.gd")
const MATE := 100000
const DEEP := 60
## A frame has 16 ms and nothing else happens while the computer thinks.
const SLICE := 11000

var best_value := 0

var _core := Core.new()
var _seen := {}  # position -> [move, depth, value, kind], packed in one number
var _past := {}  # positions of the match so far
var _extra := {}  # root move -> a small random bonus, for variety
var _calm := true

# One entry per half move ahead.
var _list: Array[PackedInt32Array] = []
var _next := PackedInt32Array()
var _alpha := PackedInt64Array()
var _beta := PackedInt64Array()
var _most := PackedInt64Array()
var _pick_at := PackedInt32Array()
var _left := PackedInt32Array()  # depth left; 0 or less follows only captures
var _legal := PackedInt32Array()
var _short := PackedByteArray()  # this move is looked at less deeply first
var _floor := PackedInt64Array()  # alpha as it was on entering
var _path := PackedInt64Array()
var _killer := PackedInt32Array()
var _ply := 0
var _root := PackedInt32Array()


func _init() -> void:
	_list.resize(DEEP + 2)
	for list in [_next, _alpha, _beta, _most, _pick_at, _left, _legal, _short, _floor, _path, _killer]:
		list.resize(DEEP + 2)


func begin(rules: RefCounted, pos: PackedInt64Array, level: Dictionary, rng: RandomNumberGenerator) -> void:
	_level = level
	_rng = rng
	nodes = 0
	depth = 1
	_calm = level.calm
	_seen.clear()
	_past.clear()
	_extra.clear()
	_killer.fill(0)
	for key in pos.slice(Rules.PAST):
		_past[key] = true
	_root = rules.moves(pos)
	Rules.load_into(_core, pos)
	_pick = _root[rng.randi_range(0, _root.size() - 1)]
	done = _root.size() == 1 or rng.randf() < level.slip
	# The first moves vary more, so no two matches are the same.
	var spread: int = maxi(level.spread, 24 if _core.force > 5900 and _core.quiet + pos.size() < 77 else 0)
	for move in _root:
		_extra[move] = rng.randi_range(-spread, spread)
	if not done:
		_start_depth()


func run(usec: int) -> bool:
	var until := Time.get_ticks_usec() + maxi(usec, SLICE)
	while not done:
		_think()
		if Time.get_ticks_usec() >= until:
			break
	return done


func choice() -> int:
	if not done:
		_stop()
	return _pick


func _start_depth() -> void:
	_ply = 0
	_list[0] = _root.duplicate()
	_next[0] = _root.size()
	_alpha[0] = -FAR
	_beta[0] = FAR
	_most[0] = -FAR
	_pick_at[0] = _pick
	_left[0] = depth
	_legal[0] = 0
	_path[0] = _core.key


## One move further.
func _think() -> void:
	var ply := _ply
	var at := _next[ply] - 1
	if at < 0 or _alpha[ply] >= _beta[ply]:
		_close()
		return
	_next[ply] = at
	var move := _list[ply][at] & 0xFFFF
	var left := _left[ply]
	# A capture that cannot make up what is missing is not worth following.
	if left <= 0 and _most[ply] + Core.VALUE[absi(_core.b[move >> 6 & 63])] + 200 < _alpha[ply] and move >> 12 == 0:
		return
	_core.make(move)
	if _core.unlawful():
		_core.take_back(move)
		return
	_legal[ply] += 1
	var low := _alpha[ply]
	var high := _beta[ply]
	if ply == 0:
		low -= _extra[move]
	# Late, quiet moves are rarely best: a shorter look first.
	var short := left >= 3 and _legal[ply] > 4 and _core.quiet > 0
	_short[ply] = int(short)
	_visit(left - (2 if short else 1), -high, -low)


func _visit(left: int, low: int, high: int) -> void:
	nodes += 1
	if nodes >= _level.nodes:
		_stop()
		return
	var ply := _ply + 1
	var key := _core.key
	if _core.quiet >= 100 or _core.quiet >= 3 and (_past.has(key) or _repeats(ply, key)):
		_return(0)
		return
	if left <= 0 and _calm and ply < DEEP - 20 and left > -2 and _core.in_check():
		left = 1
	if ply >= DEEP or left <= 0 and not _calm:
		_return(_core.value())
		return
	var guess := 0
	if left > 0:
		var known: int = _seen.get(key, 0)
		if known != 0:
			guess = known & 0xFFFF
			var value := (known >> 24) - 2000000
			if (known >> 16 & 63) >= left and absi(value) < MATE - 1000:
				var kind := known >> 22 & 3
				if kind == 0 or kind == 1 and value >= high or kind == 2 and value <= low:
					_return(value)
					return
	_most[ply] = -FAR
	_floor[ply] = low
	var list: PackedInt32Array
	if left <= 0:
		var now := _core.value()
		if now >= high:
			_return(now)
			return
		_most[ply] = now
		low = maxi(low, now)
		list = _core.moves(true)
	else:
		list = _core.moves()
		if guess != 0 or _killer[ply] != 0:
			for i in list.size():
				var move := list[i] & 0xFFFF
				if move == guess:
					list[i] = move | 3000 << 16
				elif move == _killer[ply]:
					list[i] = maxi(list[i], move | 990 << 16)
	list.sort()
	_ply = ply
	_list[ply] = list
	_next[ply] = list.size()
	_alpha[ply] = low
	_beta[ply] = high
	_pick_at[ply] = 0
	_left[ply] = left
	_legal[ply] = 0
	_path[ply] = key


func _repeats(ply: int, key: int) -> bool:
	for i in range(ply - 2, -1, -2):
		if _path[i] == key:
			return true
	return false


## All moves here were tried, or enough of them.
func _close() -> void:
	var ply := _ply
	if ply == 0:
		_end_depth()
		return
	var value := _most[ply]
	var left := _left[ply]
	if left > 0:
		if _legal[ply] == 0:
			value = ply - MATE if _core.in_check() else 0
		else:
			var kind := 0 if value > _floor[ply] and value < _beta[ply] else 1 if value >= _beta[ply] else 2
			_seen[_path[ply]] = _pick_at[ply] | mini(left, 63) << 16 | kind << 22 | (value + 2000000) << 24
	_ply = ply - 1
	_return(value)


## The position after the last move at this level is worth this to the other side.
func _return(value: int) -> void:
	var ply := _ply
	var move := _list[ply][_next[ply]] & 0xFFFF
	value = -value
	if ply == 0:
		value += _extra[move]
	if _short[ply] == 1 and value > _alpha[ply]:
		_short[ply] = 0
		var low := _alpha[ply]
		if ply == 0:
			low -= _extra[move]
		_visit(_left[ply] - 1, -_beta[ply], -low)
		return
	_core.take_back(move)
	if value > _most[ply]:
		_most[ply] = value
		_pick_at[ply] = move
	if value > _alpha[ply]:
		_alpha[ply] = value
		if value >= _beta[ply] and _core.b[move >> 6 & 63] == 0:
			_killer[ply] = move


func _end_depth() -> void:
	_pick = _pick_at[0]
	best_value = _most[0]
	if depth >= _level.depth or absi(best_value) > MATE - 1000:
		done = true
		return
	depth += 1
	# The best move of this look comes first in the next.
	_root.remove_at(_root.find(_pick))
	_root.append(_pick)
	_start_depth()


## Out of positions: a better move already found at this depth still counts.
func _stop() -> void:
	if _pick_at[0] != 0 and _legal[0] > 1:
		_pick = _pick_at[0]
	done = true
