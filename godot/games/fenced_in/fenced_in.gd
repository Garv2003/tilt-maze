extends "res://shared/board_duel.gd"
## Fenced In: draw one line a turn. Whoever draws the fourth side of a box owns
## it and goes again, so one careless line can hand over a whole row.

const Rules := preload("res://games/fenced_in/rules.gd")
const POP := 0.3

var _fresh := {}  # box: time since it was closed
var _streak := 0
var _streak_side := -1
var _gave := false


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("fenced_in", "Fenced In", "Draw a line. Close boxes to go again")


func dealt() -> void:
	_streak = 0
	_streak_side = -1
	_gave = false


func played(before: PackedInt64Array, move: int, side: int) -> void:
	var got: int = pos[1 + side] & ~before[1 + side]
	if side != _streak_side:
		_streak = 0
		_streak_side = side
	hud.play("tap", 0.9 + 0.1 * side)
	if got == 0:
		if not duo and side == 0 and _gives_away(before[0], move):
			_gave = true
		if past.size() == 6:
			hud.show_hint("", 0.1)
		return
	for box in rules.size * rules.size:
		if (got >> box) & 1:
			_streak += 1
			_fresh[box] = 0.0
			hud.burst(_box_rect(box).get_center(), Ui.ACCENT if side == 0 else Color.WHITE, 8)
	hud.play("good", pow(1.12, minf(_streak - 1, 12)))
	if side == 1 and _gave and not duo:
		# Said once a match, right when it hurts.
		hud.show_hint("Careful! A third side gives the box away", 9.0)
	_gave = false
	if over:
		return
	if _streak >= 3:
		say("%d in a row!" % _streak)
		if _streak == 5:
			hud.play("great")
			hud.shake(6.0)
	elif is_human(side):
		say("Go again!")


func _gives_away(drawn: int, line: int) -> bool:
	for box in [rules.side_a[line], rules.side_b[line]]:
		if box >= 0 and Rules.count((drawn | 1 << line) & rules.box_bits[box]) == 3:
			return true
	return false


func busy() -> bool:
	return not _fresh.is_empty()


func animate(delta: float) -> void:
	for box in _fresh.keys():
		_fresh[box] += delta
		if _fresh[box] >= POP:
			_fresh.erase(box)


func settle() -> void:
	_fresh.clear()
	dirty = true


# Dots stand this far in from the edge of the board.
func _inset() -> float:
	return board.size.x / rules.size * 0.13


func _step() -> float:
	return (board.size.x - _inset() * 2.0) / rules.size


func _dot(x: int, y: int) -> Vector2:
	return board.position + Vector2(_inset(), _inset()) + Vector2(x, y) * _step()


func _box_rect(box: int) -> Rect2:
	return Rect2(_dot(box % rules.size, box / rules.size), Vector2(_step(), _step()))


## Both ends of a line, as dots.
func _ends(line: int) -> Array[Vector2i]:
	var side: int = rules.size
	var standing := side * (side + 1)
	if line < standing:
		return [Vector2i(line % side, line / side), Vector2i(line % side + 1, line / side)]
	line -= standing
	return [Vector2i(line % (side + 1), line / (side + 1)), Vector2i(line % (side + 1), line / (side + 1) + 1)]


## The nearest line that is still free, so a tap a little off still counts.
func spot_at(at: Vector2) -> int:
	if not board.grow(24.0).has_point(at):
		return -1
	var best := -1
	var near := _step() * 0.62
	for line in rules.lines:
		if (pos[0] >> line) & 1:
			continue
		var ends := _ends(line)
		var from := _dot(ends[0].x, ends[0].y)
		var to := _dot(ends[1].x, ends[1].y)
		var away := at.distance_to((from + to) / 2.0) * 0.5 + at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) * 0.5
		if away < near:
			near = away
			best = line
	return best


func first_spot() -> int:
	return rules.moves(pos)[0] if not over else 0


## The closest free line in that direction.
func arrow(from: int, way: Vector2i) -> int:
	var ends := _ends(from)
	var here := Vector2(ends[0] + ends[1]) / 2.0
	var best := from
	var near := 1000.0
	for line in rules.moves(pos):
		var other := _ends(line)
		var by := Vector2(other[0] + other[1]) / 2.0 - here
		var ahead := by.dot(way)
		var aside := absf(by.dot(Vector2(way.y, way.x)))
		if ahead > 0.1 and ahead + aside * 2.5 < near:
			near = ahead + aside * 2.5
			best = line
	return best


func choose(at: int) -> void:
	if not (pos[0] >> at) & 1:
		commit(at)
		if keys and not over and (pos[0] >> spot) & 1:
			spot = first_spot()


func plate_score(side: int) -> int:
	return Rules.count(pos[1 + side])


func plate_unit() -> String:
	return "boxes"


func score_line() -> String:
	var a := plate_score(0)
	var b := plate_score(1)
	return "%d boxes to %d" % [maxi(a, b), mini(a, b)]


## A solid square and an open one, like the boxes on the board.
func draw_piece(side: int, at: Vector2, radius: float) -> void:
	_draw_box(side, Rect2(at, Vector2.ZERO).grow(radius * 0.92))


func _draw_box(side: int, rect: Rect2) -> void:
	if side == 0:
		rounded(rect, Ui.ACCENT, rect.size.x * 0.14)
	else:
		rounded(rect, Color.BLACK, rect.size.x * 0.14, Color.WHITE, int(maxf(5.0, rect.size.x * 0.15)))


func draw_board() -> void:
	var side: int = rules.size
	var step := _step()
	for box in side * side:
		var owner := 0 if (pos[1] >> box) & 1 else 1 if (pos[2] >> box) & 1 else -1
		if owner >= 0:
			var part: float = minf(1.0, _fresh.get(box, POP) / POP)
			var rect := _box_rect(box)
			_draw_box(owner, Rect2(rect.get_center(), Vector2.ZERO).grow(step * 0.5 * (0.4 + 0.6 * part) - 17.0))
	for line in rules.lines:
		var ends := _ends(line)
		var from := _dot(ends[0].x, ends[0].y)
		var to := _dot(ends[1].x, ends[1].y)
		if (pos[0] >> line) & 1:
			draw_line(from, to, Color.WHITE, 18.0 if line == last else 12.0)
			if line == last:
				var way := (to - from).normalized() * 22.0
				draw_line(from + way, to - way, Color.BLACK, 7.0)
		elif line != spot:
			var way := (to - from).normalized() * 24.0
			draw_line(from + way, to - way, Ui.DIM, 6.0)
	if spot >= 0 and can_act() and not (pos[0] >> spot) & 1:
		var ends := _ends(spot)
		var from := _dot(ends[0].x, ends[0].y)
		var to := _dot(ends[1].x, ends[1].y)
		var way := (to - from).normalized() * 19.0  # clear of the white dots
		from += way
		to -= way
		draw_line(from, to, Ui.ACCENT if turn() == 0 else Color.WHITE, 16.0)
		if turn() == 1:
			draw_line(from, to, Color.BLACK, 6.0)
		var got: int = rules.closes(pos[0], spot)
		for box in side * side:
			if (got >> box) & 1:
				_draw_box(turn(), Rect2(_box_rect(box).get_center(), Vector2.ZERO).grow(step * 0.2))
	for y in side + 1:
		for x in side + 1:
			draw_circle(_dot(x, y), 13.0, Color.WHITE, true, -1.0, true)
