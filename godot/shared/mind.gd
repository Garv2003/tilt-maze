extends RefCounted
## Looks ahead for the computer, a slice at a time so no frame is held up.
## The board games in the Versus tray all use it.
##
## `rules` needs:
##   turn(pos)        0 or 1, or -1 when the match is over
##   moves(pos)       every legal move
##   ideas(pos)       the moves worth looking at, best guesses first
##   play(pos, move)  the position after a move; `pos` is left alone
##   value(pos)       how good it is for side 0, over WON or under -WON if decided
##   loud(pos)        true while a capture is pending, so do not judge it yet
##   quick(pos, level, rng)  only for levels with a "style": a move by rule of thumb

const WON := 500000
const FAR := 9000000
const EXTRA := 8  # how much further a run of captures is followed

var done := true
var nodes := 0
var depth := 0

var _rules: RefCounted
var _start: PackedInt64Array
var _level := {}
var _rng: RandomNumberGenerator
var _side := 0
var _pick := -1

# The moves at hand, and what the current and the last full look found.
var _roots := PackedInt32Array()
var _found := PackedInt64Array()
var _best_root := 0
var _whole := PackedInt64Array()

# One entry per move of the line being looked at.
var _top := -1
var _line: Array[PackedInt64Array] = []
var _tries: Array[PackedInt32Array] = []
var _at := PackedInt32Array()
var _low := PackedInt64Array()
var _high := PackedInt64Array()
var _best := PackedInt64Array()
var _up := PackedByteArray()


func _init() -> void:
	var most := 40
	_line.resize(most)
	_tries.resize(most)
	_at.resize(most)
	_low.resize(most)
	_high.resize(most)
	_best.resize(most)
	_up.resize(most)


## `level` has depth (moves ahead), nodes (positions at most), slip (chance of a
## careless move) and spread (moves this close to the best count as equal).
func begin(rules: RefCounted, pos: PackedInt64Array, level: Dictionary, rng: RandomNumberGenerator) -> void:
	_rules = rules
	_start = pos
	_level = level
	_rng = rng
	_side = rules.turn(pos)
	_top = -1
	nodes = 0
	depth = 1
	_found.clear()
	_whole.clear()
	_roots = rules.ideas(pos)
	_pick = _roots[0]
	done = _roots.size() == 1
	if level.has("style"):
		_pick = rules.quick(pos, level, rng)
		done = true
		return
	if not done and rng.randf() < level.slip:
		var any: PackedInt32Array = rules.moves(pos)
		_pick = any[rng.randi_range(0, any.size() - 1)]
		done = true


## Thinks for about this many microseconds. True when the choice is made.
func run(usec: int) -> bool:
	var until := Time.get_ticks_usec() + usec
	while not done:
		if _top < 0:
			_next_root()
		else:
			_step()
		if Time.get_ticks_usec() >= until:
			break
	return done


## The move to make, also when time ran out before run() was done.
func choice() -> int:
	if not done:
		_settle()
	return _pick


func _next_root() -> void:
	if _found.size() == _roots.size():
		_sort_roots()
		_found.clear()
		if depth >= _level.depth or absi(_whole[0]) > WON:
			_settle()
			return
		depth += 1
	_enter(_rules.play(_start, _roots[_found.size()]))


func _step() -> void:
	var top := _top
	var next := _at[top]
	if next >= _tries[top].size() or _low[top] >= _high[top]:
		_top = top - 1
		_give(_best[top])
		return
	if nodes >= _level.nodes:
		_settle()
		return
	_at[top] = next + 1
	_enter(_rules.play(_line[top], _tries[top][next]))


func _enter(pos: PackedInt64Array) -> void:
	nodes += 1
	var ahead := _top + 2
	var side: int = _rules.turn(pos)
	if side < 0 or (ahead >= depth and (ahead >= depth + EXTRA or not _rules.loud(pos))):
		_give(_rules.value(pos))
		return
	var low := -FAR
	var high := FAR
	if _top >= 0:
		low = _low[_top]
		high = _high[_top]
	elif not _found.is_empty():
		# Only moves close to the best one need an exact value.
		if _side == 0:
			low = _found[_best_root] - _level.spread - 1
		else:
			high = _found[_best_root] + _level.spread + 1
	_top += 1
	_line[_top] = pos
	_tries[_top] = _rules.ideas(pos)
	_at[_top] = 0
	_low[_top] = low
	_high[_top] = high
	_up[_top] = 1 if side == 0 else 0
	_best[_top] = -FAR if side == 0 else FAR


func _give(value: int) -> void:
	var top := _top
	if top < 0:
		_found.append(value)
		if _found.size() == 1 or _better(value, _found[_best_root]):
			_best_root = _found.size() - 1
	elif _up[top] == 1:
		if value > _best[top]:
			_best[top] = value
			_low[top] = maxi(_low[top], value)
	elif value < _best[top]:
		_best[top] = value
		_high[top] = mini(_high[top], value)


func _better(a: int, b: int) -> bool:
	return a > b if _side == 0 else a < b


## Puts the best moves first, so the next, deeper look can skip more.
func _sort_roots() -> void:
	var pairs := []
	for i in _roots.size():
		pairs.append([-_found[i] if _side == 0 else _found[i], i])
	pairs.sort()
	var roots := PackedInt32Array()
	_whole.clear()
	for pair in pairs:
		roots.append(_roots[pair[1]])
		_whole.append(_found[pair[1]])
	_roots = roots


func _settle() -> void:
	done = true
	# A deeper look that was cut short counts if it got past the first move.
	var values := _found if _found.size() > 1 or _whole.is_empty() else _whole
	if values.is_empty():
		return
	var best := values[0]
	for value in values:
		if _better(value, best):
			best = value
	var good := PackedInt32Array()
	for i in values.size():
		# Never swap a sure win for a move that is only close to it.
		if absi(values[i] - best) <= (_level.spread if absi(best) < WON else 0):
			good.append(_roots[i])
	_pick = good[_rng.randi_range(0, good.size() - 1)]
