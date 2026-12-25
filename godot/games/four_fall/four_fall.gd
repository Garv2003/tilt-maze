extends "res://shared/board_duel.gd"
## Four Fall: drop discs to line up four. Instead of dropping you may push one
## of your own discs out of the bottom row, and everything above it falls.

const Rules := preload("res://games/four_fall/rules.gd")
const FOOT := 1.05  # height of the row of arrows, in squares
const PULL := 42.0  # squares per second, per second

var _legal := PackedInt32Array()
var _lift := {}  # square: how far above its place it still is
var _speed := {}
var _out := -1.0  # how far the pushed disc has left the board
var _out_at := Vector2i.ZERO  # its column and side
var _line := 0
var _told := false


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("four_fall", "Four Fall", "Line up four discs. Tap a column")


func proportions() -> Vector2:
	return Vector2(7, 6 + FOOT)


func dealt() -> void:
	_told = false


func turned() -> void:
	_legal = rules.moves(pos) if is_human(turn()) else PackedInt32Array()
	_line = Rules.line(pos[pos[4]]) if pos[4] in [0, 1] else 0


func played(_before: PackedInt64Array, move: int, side: int) -> void:
	_lift.clear()
	_speed.clear()
	var column := move % 7
	var top := _height(column)
	if move < 7:
		_lift[column * 7 + top - 1] = 6.4 - top
		_speed[column * 7 + top - 1] = 0.0
		hud.play("whoosh", 1.3 if side == 0 else 1.1)
	else:
		for high in top:
			_lift[column * 7 + high] = 1.0
			_speed[column * 7 + high] = 0.0
		_out = 0.0
		_out_at = Vector2i(column, side)
		hud.play("good", 0.8)
	if over:
		return
	_advise(side)


## One short tip at a time, when it matters.
func _advise(side: int) -> void:
	var full := pos[0] | pos[1]
	var landing := (full + Rules.BOTTOM) & Rules.ALL
	var left := Rules.LIMIT - pos[3]
	if left <= 10:
		hud.show_hint("Draw in %d more moves" % left, 9999.0)
	elif not duo and side == 1 and strength == 0 and Rules.wanted(pos[1], full) & landing:
		hud.show_hint("Careful! They need just one more", 9999.0)
	elif not _told and pos[3] >= 6 and pos[turn()] & Rules.BOTTOM:
		_told = true
		hud.show_hint("Arrows push your own disc out", 12.0)
	elif pos[3] == 3 or (strength == 0 and not duo and hud.hint.text.begins_with("Careful")):
		hud.show_hint("", 0.1)


func busy() -> bool:
	return not _lift.is_empty() or _out >= 0.0


func animate(delta: float) -> void:
	if _out >= 0.0:
		_out += delta * 4.0
		if _out >= 1.0:
			_out = -1.0
	for square in _lift.keys():
		_speed[square] += PULL * delta
		_lift[square] -= _speed[square] * delta
		if _lift[square] <= 0.0:
			if _speed[square] > 6.0:
				_lift[square] = 0.0
				_speed[square] *= -0.22
				hud.play("tap", 0.8 + 0.07 * (square % 7))
			else:
				_lift.erase(square)
	if over and not busy() and _line != 0:
		for square in 49:
			if (_line >> square) & 1:
				hud.burst(_middle(square), Ui.ACCENT if pos[4] == 0 else Color.WHITE, 6)
		hud.play("great")


func settle() -> void:
	_lift.clear()
	_out = -1.0
	dirty = true


func _height(column: int) -> int:
	return Rules.count(((pos[0] | pos[1]) >> (column * 7)) & 63)


func spot_at(at: Vector2) -> int:
	# Taps above the board count for the column too.
	if not board.grow_individual(0, 60, 0, 30).has_point(at):
		return -1
	var cell := board.size.x / 7.0
	var column := clampi(int((at.x - board.position.x) / cell), 0, 6)
	return column + (7 if at.y > board.end.y - FOOT * cell else 0)


func first_spot() -> int:
	return 3


func arrow(from: int, way: Vector2i) -> int:
	if way.y != 0:
		var to := from + way.y * 7
		return to if to >= 0 and to < 14 else from
	return clampi(from % 7 + way.x, 0, 6) + from / 7 * 7


func choose(at: int) -> void:
	if at in _legal:
		commit(at)
		return
	hud.play("tick", 0.6)
	if at >= 7:
		hud.show_hint("You can only push out your own disc", 4.0)
	else:
		hud.show_hint("That column is full", 4.0)


func _middle(square: int) -> Vector2:
	var cell := board.size.x / 7.0
	return board.position + Vector2(square / 7 + 0.5, 5.5 - square % 7) * cell


func draw_board() -> void:
	var cell := board.size.x / 7.0
	var radius := cell * 0.41
	var frame := Rect2(board.position, Vector2(board.size.x, cell * 6.0))
	var side := turn()
	if spot >= 0 and spot < 7 and spot in _legal:
		draw_rect(Rect2(frame.position + Vector2(spot * cell, 0), Vector2(cell, frame.size.y)), Color(0.17, 0.17, 0.17))
	rounded(frame.grow(4.0), Color.TRANSPARENT, 20.0, Ui.DIM, 5)
	for column in 7:
		for high in 6:
			var square := column * 7 + high
			var at := _middle(square)
			var owner := 0 if (pos[0] >> square) & 1 else 1 if (pos[1] >> square) & 1 else -1
			if owner < 0 or _lift.has(square):
				draw_circle(at, radius * 0.9, Ui.DIM, false, 3.0, true)
			if owner < 0:
				continue
			at.y -= maxf(0.0, _lift.get(square, 0.0)) * cell
			if _line != 0 and not busy() and not (_line >> square) & 1:
				_faint(owner, at, radius)
				continue
			draw_piece(owner, at, radius)
			if last == column and high == _height(column) - 1 and not _lift.has(square):
				draw_circle(at, radius * 0.24, Color.BLACK if owner == 0 else Color.WHITE, true, -1.0, true)
	if _out >= 0.0:
		draw_piece(_out_at.y, Vector2(_middle(_out_at.x * 7).x, frame.end.y + (_out - 0.2) * cell), radius * (1.0 - _out * 0.7))
	for move in _legal:
		if move >= 7:
			_draw_push(move - 7, side, cell, spot == move)
	if spot >= 0 and spot in _legal and not busy():
		if spot < 7:
			var at := _middle(spot * 7 + _height(spot))
			draw_circle(at, radius, Ui.ACCENT if side == 0 else Color.WHITE, false, 5.0, true)
		else:
			# The disc that would go.
			var at := _middle((spot - 7) * 7)
			draw_line(at - Vector2(radius, radius) * 0.5, at + Vector2(radius, radius) * 0.5, Color.BLACK, 12.0)
			draw_line(at - Vector2(radius, -radius) * 0.5, at + Vector2(radius, -radius) * 0.5, Color.BLACK, 12.0)
	if keys and spot >= 0:
		var rect := Rect2(frame.position + Vector2(spot % 7 * cell, 0), Vector2(cell, frame.size.y))
		draw_cursor((rect if spot < 7 else _push_rect(spot - 7)).grow(-4.0))


func _faint(side: int, at: Vector2, radius: float) -> void:
	if side == 0:
		draw_circle(at, radius, Ui.ACCENT.darkened(0.6), true, -1.0, true)
	else:
		draw_circle(at, radius * 0.8, Ui.DIM, false, radius * 0.36, true)


func _push_rect(column: int) -> Rect2:
	var cell := board.size.x / 7.0
	return Rect2(board.position + Vector2(column * cell, cell * 6.0 + 10.0), Vector2(cell, cell * FOOT - 10.0))


func _draw_push(column: int, side: int, _cell: float, lit: bool) -> void:
	var rect := _push_rect(column).grow(-7.0)
	var ink := Ui.ACCENT if side == 0 else Color.WHITE
	rounded(rect, ink if lit else Color.BLACK, 18.0, ink, 4)
	var at := rect.get_center()
	var arm := rect.size.x * 0.2
	draw_polyline(PackedVector2Array([at + Vector2(-arm, -arm * 0.5), at + Vector2(0, arm * 0.6), at + Vector2(arm, -arm * 0.5)]),
		Color.BLACK if lit else ink, 7.0, true)
