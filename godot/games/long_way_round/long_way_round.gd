extends "res://shared/board_duel.gd"
## The Long Way Round: be first at the far side. Each turn is one step or one
## fence, and a fence may bend the way but never close it. The plates count how
## many steps each side still has to go.

const Rules := preload("res://games/long_way_round/rules.gd")
const SLIDE := 0.18
const RIM := 0.075  # the strip of spare fences above and below, as a share of the width
const GRAY := Color(0.17, 0.17, 0.17)

var _legal := PackedInt32Array()  # steps
var _away := [0, 0]  # steps to go
var _then := [0, 0]  # the same once the fence shown is up
var _judged := -2  # the spot _then and _shut were worked out for
var _shut := false
var _routes := [[], []]  # squares on the way of each side
var _age := -1.0
var _from := -1
var _side := 0


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("long_way_round", "The Long Way Round", "Reach the far side. Step or build")


func proportions() -> Vector2:
	return Vector2(1.0, 1.0 + RIM * 2.0)


func turned() -> void:
	_judged = -2
	_away = [Rules.way(pos, 0), Rules.way(pos, 1)]
	_then = _away
	_routes = [Rules.route(pos, 0), Rules.route(pos, 1)]
	_legal.clear()
	if turn() >= 0:
		_legal = rules.steps(pos)


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_age = 0.0
	_side = side
	_from = -1
	if move < Rules.FENCE:
		_from = before[4 + side]
		hud.play("tick", 1.1 if side == 0 else 0.85)
	elif move != Rules.STAY:
		hud.play("tap", 0.8)
		var longer: int = Rules.way(pos, 1 - side) - Rules.way(before, 1 - side)
		if longer >= 2:
			say("%d steps longer!" % longer)
			hud.play("good" if side == 0 or duo else "hit")
	if past.size() == 2:
		hud.show_hint("Tap a gap to build a fence", 9999.0)
	elif past.size() == 8:
		hud.show_hint("", 0.1)
	if over:
		hud.show_hint("", 0.1)
		if rules.result(pos) < 2:
			hud.burst(_square(pos[4 + side]).get_center(), Ui.ACCENT if side == 0 else Color.WHITE, 24)
			hud.play("great" if side == 0 or duo else "bad")


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= SLIDE:
		settle()


func settle() -> void:
	_age = -1.0
	_from = -1
	dirty = true


func _field() -> Rect2:
	return Rect2(board.position + Vector2(0, board.size.x * RIM), Vector2(board.size.x, board.size.x))


func _cell() -> float:
	return board.size.x / Rules.SIZE


func _square(square: int) -> Rect2:
	var cell := _cell()
	return Rect2(_field().position + Vector2(square % 8, square / 8) * cell, Vector2(cell, cell))


func _fence(move: int) -> Rect2:
	var crossing := (move - Rules.FENCE) >> 1
	var cell := _cell()
	var middle := _square(crossing).end
	var half := Vector2(cell * 0.94, cell * 0.075)
	if move & 1:
		half = Vector2(half.y, half.x)
	return Rect2(middle - half, half * 2.0)


## A step when the finger is well inside a square that can be reached, else the
## nearest place for a fence.
func spot_at(at: Vector2) -> int:
	var field := _field()
	if not field.has_point(at):
		return -1
	var cell := _cell()
	for square in _legal:
		if _square(square).grow(-cell * 0.14).has_point(at):
			return square
	var here := (at - field.position) / cell
	var best := -1
	var near := 0.62
	for y in Rules.SIZE - 1:
		for x in Rules.SIZE - 1:
			var by := here - Vector2(x + 1, y + 1)
			if absf(by.x) > 1.2 or absf(by.y) > 1.2:
				continue
			for standing in 2:
				if not Rules.fits(pos, y * 8 + x, standing == 1):
					continue
				var along := by.y if standing == 1 else by.x
				var aside := by.x if standing == 1 else by.y
				var gap := absf(aside) + absf(along) * 0.35
				if gap < near:
					near = gap
					best = Rules.FENCE + (y * 8 + x) * 2 + standing
	return best


func first_spot() -> int:
	return _legal[0] if not _legal.is_empty() else 27


## The keys go square, gap, square: from a step to the fences beside it.
func arrow(from: int, way: Vector2i) -> int:
	var here := _middle(from)
	var best := from
	var near := 1000.0
	var all: Array = Array(_legal)
	for y in Rules.SIZE - 1:
		for x in Rules.SIZE - 1:
			for standing in 2:
				if Rules.fits(pos, y * 8 + x, standing == 1):
					all.append(Rules.FENCE + (y * 8 + x) * 2 + standing)
	for to: int in all:
		var by := _middle(to) - here
		var ahead := by.dot(way)
		var aside := absf(by.dot(Vector2(way.y, way.x)))
		if ahead > 0.02 and ahead + aside * 2.5 < near:
			near = ahead + aside * 2.5
			best = to
	return best


## A little apart for the two fences of one crossing, so the keys can tell them.
func _middle(at: int) -> Vector2:
	if at < Rules.FENCE:
		return Vector2(at % 8 + 0.5, at / 8 + 0.5)
	var crossing := (at - Rules.FENCE) >> 1
	return Vector2(crossing % 8 + 1, crossing / 8 + 1) + (Vector2(0.0, 0.2) if at & 1 else Vector2(0.2, 0.0))


## Works out what the fence under the finger would do.
func _judge() -> void:
	if _judged == spot:
		return
	_judged = spot
	_then = _away
	_shut = false
	if spot < Rules.FENCE or not can_act() or pos[6 + turn()] == 0:
		return
	var crossing := (spot - Rules.FENCE) >> 1
	if not Rules.fits(pos, crossing, spot & 1 == 1):
		return
	_shut = Rules.closes(pos, crossing, spot & 1 == 1)
	if not _shut:
		var after: PackedInt64Array = rules.play(pos, spot)
		_then = [Rules.way(after, 0), Rules.way(after, 1)]


func choose(at: int) -> void:
	if _legal.has(at):
		commit(at)
		return
	if at >= Rules.FENCE:
		var crossing := (at - Rules.FENCE) >> 1
		if pos[6 + turn()] == 0:
			say("No fences left")
		elif Rules.can_fence(pos, crossing, at & 1 == 1):
			commit(at)
			return
		elif Rules.fits(pos, crossing, at & 1 == 1):
			say("Leave one way open")
	hud.play("tick", 0.6)


func plate_score(side: int) -> int:
	_judge()
	return _then[side]


func plate_unit() -> String:
	return "steps to go"


func score_line() -> String:
	if rules.result(pos) == 2:
		return "Nobody got across"
	return "%d steps ahead" % _away[1 - rules.result(pos)]


func draw_board() -> void:
	_judge()
	var field := _field()
	var cell := _cell()
	var mine := can_act()
	# The two far sides, each in the colour of who wants to get there.
	var rim := board.size.x * RIM
	for side in 2:
		var ink := (Ui.ACCENT if side == 0 else Color.WHITE)
		var y := field.position.y - 5.0 if side == 0 else field.end.y - 1.0
		draw_rect(Rect2(field.position.x + 4.0, y, field.size.x - 8.0, 6.0), ink)
		# Spare fences lie on the side of their owner.
		var row := field.end.y + rim * 0.62 if side == 0 else field.position.y - rim * 0.62
		for i in pos[6 + side]:
			var bar := Rect2(field.position.x + 6.0 + i * cell * 0.62, row - 6.0, cell * 0.5, 12.0)
			Shapes.bar(self, bar, 6.0, ink)
			if side == 1:
				Shapes.bar(self, bar.grow(-3.5), 3.0, Color.BLACK)
	for square in 56:
		if square % 8 < Rules.SIZE and square / 8 < Rules.SIZE:
			Shapes.tile(self, _square(square).get_center(), cell * 0.84, 0.14, GRAY)
	for side in 2:
		for square: int in _routes[side]:
			var at := _square(square).get_center() + Vector2(-cell * 0.2 if side == 0 else cell * 0.2, 0)
			if side == 0:
				Shapes.disc(self, at, cell * 0.045, Ui.ACCENT)
			else:
				Shapes.ring(self, at, cell * 0.055, 0.45, Color.WHITE)
	if mine:
		for square in _legal:
			var here := square == spot
			if turn() == 0:
				Shapes.disc(self, _square(square).get_center(), cell * (0.24 if here else 0.13), Ui.ACCENT)
			else:
				Shapes.ring(self, _square(square).get_center(), cell * (0.24 if here else 0.15), 0.35, Color.WHITE)
	for standing in 2:
		for crossing in 56:
			if pos[2 + standing] >> crossing & 1:
				var move := Rules.FENCE + crossing * 2 + standing
				Shapes.bar(self, _fence(move), 7.0, Color.WHITE)
				if move == last:
					var core := _fence(move)
					Shapes.bar(self, core.grow(-core.size[core.size.min_axis_index()] * 0.32), 3.0, Color.BLACK)
	if mine and spot >= Rules.FENCE and pos[6 + turn()] > 0 and Rules.fits(pos, (spot - Rules.FENCE) >> 1, spot & 1 == 1):
		var rect := _fence(spot)
		if _shut:
			rounded(rect, Color.BLACK, 7.0, Ui.DIM, 4)
			var middle := rect.get_center()
			for way in [Vector2(1, 1), Vector2(1, -1)]:
				draw_line(middle - way * cell * 0.17, middle + way * cell * 0.17, Color.WHITE, 8.0)
		elif turn() == 0:
			Shapes.bar(self, rect, 7.0, Ui.ACCENT)
		else:
			rounded(rect, Color.BLACK, 7.0, Color.WHITE, 4)
	var part := clampf(_age / SLIDE, 0.0, 1.0) if _age >= 0.0 else 1.0
	for side in 2:
		var at := _square(pos[4 + side]).get_center()
		if _from >= 0 and side == _side:
			at = _square(_from).get_center().lerp(at, smoothstep(0.0, 1.0, part))
		draw_piece(side, at, cell * 0.31)
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-cell * 0.06) if spot < Rules.FENCE else _fence(spot).grow(cell * 0.06))
