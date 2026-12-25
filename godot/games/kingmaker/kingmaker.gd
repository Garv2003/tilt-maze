extends "res://shared/board_duel.gd"
## Kingmaker: draughts on a quick board. Pieces step diagonally forward, jumps
## must be taken, and a piece that crosses the board is crowned.

const Rules := preload("res://games/kingmaker/rules.gd")
const SLIDE := 0.17

var _legal := {}  # piece: the squares it can go to
var _held := -1
var _age := -1.0
var _hit := -1  # the piece just jumped over
var _hit_side := 0
var _hit_king := false
var _flash := 0.0


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("kingmaker", "Kingmaker", "Tap a piece, then a square")


func turned() -> void:
	_legal.clear()
	_held = -1
	var side := turn()
	if not is_human(side):
		return
	for move in rules.moves(pos):
		if not _legal.has(move / 64):
			_legal[move / 64] = []
		_legal[move / 64].append(move % 64)
	if _legal.size() == 1:
		_held = _legal.keys()[0]


func _must_jump() -> bool:
	for from in _legal:
		return Rules.is_jump(from * 64 + _legal[from][0])
	return false


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_age = 0.0
	_hit = -1
	var crowned: bool = Rules.count(pos[2] & pos[side]) > Rules.count(before[2] & before[side])
	if Rules.is_jump(move):
		_hit = (move / 64 + move % 64) / 2
		_hit_side = 1 - side
		_hit_king = (before[2] >> _hit) & 1 == 1
		hud.play("hit", 1.0 if side == 0 else 0.8)
		hud.burst(_square(_hit).get_center(), Ui.ACCENT if side == 1 else Color.WHITE, 10)
	else:
		hud.play("tap", 1.0 if side == 0 else 0.8)
	var left := Rules.QUIET - pos[5]
	if over:
		hud.show_hint("", 0.1)
	elif left <= 10:
		hud.show_hint("Draw in %d moves unless someone jumps" % left, 9999.0)
	elif crowned:
		hud.show_hint("Kings step and jump both ways", 9.0)
	elif is_human(turn()) and _must_jump():
		hud.show_hint("Jump! You have to when you can", 9999.0)
	else:
		hud.show_hint("Cross the board to get a king" if past.size() < 8 else "", 9999.0)
	if over:
		return
	if crowned:
		say("A king!")
		hud.play("great")
		hud.burst(_square(move % 64).get_center(), Ui.ACCENT if side == 0 else Color.WHITE, 18)
	elif pos[4] >= 0 and is_human(side):
		say("Jump again!")


func busy() -> bool:
	return _age >= 0.0 or _flash > 0.0


func animate(delta: float) -> void:
	_flash -= delta
	if _age >= 0.0:
		_age += delta
		if _age >= SLIDE:
			_age = -1.0
			_hit = -1


func settle() -> void:
	_age = -1.0
	_hit = -1
	_flash = 0.0
	dirty = true


func _off() -> int:
	return (8 - rules.size) / 2


func _square(square: int) -> Rect2:
	var cell: float = board.size.x / rules.size
	return Rect2(board.position + Vector2(square % 8 - _off(), square / 8 - _off()) * cell, Vector2(cell, cell))


func spot_at(at: Vector2) -> int:
	if not board.has_point(at):
		return -1
	var side: int = rules.size
	var cell := Vector2i((at - board.position) / board.size * side).clampi(0, side - 1)
	return (cell.y + _off()) * 8 + cell.x + _off()


func first_spot() -> int:
	return _legal.keys()[0] if not _legal.is_empty() else 34


func arrow(from: int, way: Vector2i) -> int:
	var to := (Vector2i(from % 8, from / 8) + way).clampi(_off(), 7 - _off())
	return to.y * 8 + to.x


## Also the start of a drag: letting go on a target makes the move.
func pressed(at: int) -> void:
	if _legal.has(at) and at != _held:
		_held = at
		dirty = true
		hud.play("tick")


func choose(at: int) -> void:
	if _held >= 0 and at in _legal[_held]:
		commit(_held * 64 + at)
	elif not _legal.has(at):
		hud.play("tick", 0.6)
		if (pos[turn()] >> at) & 1:
			_flash = 0.5
			if _must_jump():
				say("You must jump")


func plate_score(side: int) -> int:
	return Rules.count(pos[side])


func plate_unit() -> String:
	return "pieces"


func score_line() -> String:
	var winner: int = rules.result(pos)
	if winner == 2:
		return "Nobody jumped for %d moves" % Rules.QUIET
	if pos[1 - winner] == 0:
		return "Every piece taken"
	return "%s had no move left" % side_name(1 - winner)


func _draw_man(side: int, king: bool, at: Vector2, radius: float) -> void:
	draw_piece(side, at, radius)
	if not king:
		return
	var ink := Color.BLACK if side == 0 else Color.WHITE
	var r := radius * (0.62 if side == 0 else 0.42)
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(-r, r * 0.6), at + Vector2(-r, -r * 0.6), at + Vector2(-r * 0.45, 0), at + Vector2(0, -r * 0.85),
		at + Vector2(r * 0.45, 0), at + Vector2(r, -r * 0.6), at + Vector2(r, r * 0.6),
	]), ink)


func draw_board() -> void:
	var cell: float = board.size.x / rules.size
	var radius := cell * 0.36
	var side := turn()
	var ink := Ui.ACCENT if side == 0 else Color.WHITE
	for square in 63:
		if (rules.room >> square) & 1:
			draw_rect(_square(square).grow(-1.5), Color(0.15, 0.15, 0.15))
	draw_rect(board, Ui.DIM, false, 4.0)
	if last >= 0:
		# Where the last piece came from and went.
		for square in [last / 64, last % 64]:
			draw_rect(_square(square).grow(-4.0), Color(0.42, 0.42, 0.42), false, 5.0)
	if _hit >= 0:
		_draw_man(_hit_side, _hit_king, _square(_hit).get_center(), radius * maxf(0.05, 1.0 - _age / SLIDE))
	var targets: Array = _legal.get(_held, [])
	for square in 63:
		var owner := 0 if (pos[0] >> square) & 1 else 1 if (pos[1] >> square) & 1 else -1
		if owner < 0:
			continue
		var at := _square(square).get_center()
		var grow := 1.0
		if _age >= 0.0 and square == last % 64:
			var part := clampf(_age / SLIDE, 0.0, 1.0)
			at = _square(last / 64).get_center().lerp(at, part)
			grow = 1.0 + sin(part * PI) * (0.25 if Rules.is_jump(last) else 0.06)
		elif square == _held:
			grow = 1.12
		_draw_man(owner, (pos[2] >> square) & 1 == 1, at, radius * grow)
		if _legal.has(square) and _age < 0.0:
			var wide := 9.0 if square == _held or _flash > 0.0 else 4.0
			draw_circle(at, radius * grow + 9.0, ink, false, wide, true)
	for to in targets:
		var at := _square(to).get_center()
		if to == spot:
			draw_circle(at, radius, ink, false, 5.0, true)
			draw_piece(side, at, radius * 0.72)
		else:
			draw_circle(at, radius * 0.7, ink, false, 5.0, true)
			draw_circle(at, radius * 0.22, ink, true, -1.0, true)
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-4.0))
