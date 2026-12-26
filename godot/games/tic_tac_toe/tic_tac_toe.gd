extends "res://shared/board_duel.gd"
## Tic Tac Toe: three in a row. In "Last three" only each side's last three
## marks stay, so a match cannot end by filling the board.

const Rules := preload("res://games/tic_tac_toe/rules.gd")
const DROP := 0.16

var _mode: Button
var _age := -1.0
var _gone := -1  # the mark that just left
var _side := 0


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	_mode = _make_button("", func() -> void: set_moving(not rules.moving))
	set_moving(false, true)
	open_duel("tic_tac_toe", "Tic Tac Toe", "Three in a row wins")
	set_moving(false)


func set_moving(on: bool, quiet := false) -> void:
	rules.moving = on
	_mode.text = "Rule: last three stay" if on else "Rule: all marks stay"
	_hint = "Only your last three marks stay" if on else "Three in a row wins"
	if not quiet:
		wins = [0, 0]
		deal()


## Room for the switch between the board and the buttons.
func proportions() -> Vector2:
	return Vector2(1.0, 1.18)


func refresh() -> void:
	super()
	_mode.visible = not begun
	_mode.size = Vector2(480.0, BAR)
	_mode.position = Vector2(board.get_center().x - 240.0, board.end.y - BAR)


func _grid() -> Rect2:
	return Rect2(board.position, Vector2(board.size.x, board.size.x))


func _square(square: int) -> Rect2:
	var cell := _grid().size.x / 3.0
	return Rect2(_grid().position + Vector2(square % 3, square / 3) * cell, Vector2(cell, cell))


func spot_at(at: Vector2) -> int:
	if not _grid().has_point(at):
		return -1
	var cell := Vector2i((at - _grid().position) / _grid().size * 3.0).clampi(0, 2)
	return cell.y * 3 + cell.x


func first_spot() -> int:
	return 4


func arrow(from: int, way: Vector2i) -> int:
	var to := (Vector2i(from % 3, from / 3) + way).clampi(0, 2)
	return to.y * 3 + to.x


func pressed(_at: int) -> void:
	pass


func choose(at: int) -> void:
	if rules.moves(pos).has(at):
		commit(at)
	else:
		hud.play("tick", 0.6)


func played(before: PackedInt64Array, _move: int, side: int) -> void:
	_age = 0.0
	_side = side
	_gone = rules.leaving(before, side)
	hud.play("tap", 1.0 if side == 0 else 0.8)
	if over:
		hud.show_hint("", 0.1)
		if rules.result(pos) < 2:
			for square in rules.line_of(pos, side):
				hud.burst(_square(square).get_center(), Ui.ACCENT if side == 0 else Color.WHITE, 12)
			hud.play("great" if side == 0 or duo else "hit")
	elif rules.moving and past.size() == 6:
		hud.show_hint("The faint mark goes next", 9999.0)


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= DROP:
		settle()


func settle() -> void:
	_age = -1.0
	_gone = -1
	dirty = true


func plate_score(side: int) -> int:
	return wins[side]


func plate_unit() -> String:
	return "matches won"


func score_line() -> String:
	if rules.result(pos) == 2:
		return "Nobody got three in a row"
	return "Three in a row"


func draw_board() -> void:
	var grid := _grid()
	var cell := grid.size.x / 3.0
	for i in range(1, 3):
		draw_line(grid.position + Vector2(i * cell, 14), grid.position + Vector2(i * cell, grid.size.y - 14), Ui.DIM, 8.0)
		draw_line(grid.position + Vector2(14, i * cell), grid.position + Vector2(grid.size.x - 14, i * cell), Ui.DIM, 8.0)
	var part := clampf(_age / DROP, 0.0, 1.0) if _age >= 0.0 else 1.0
	if _gone >= 0:
		_mark(_side, _square(_gone).get_center(), cell * 0.32 * (1.0 - part), 0.45)
	var line: Array = rules.line_of(pos, rules.result(pos)) if rules.result(pos) in [0, 1] else []
	for side in 2:
		var faint: int = rules.leaving(pos, side) if not over else -1
		for square in rules.marks(pos, side):
			var size := cell * 0.32
			if square == last and part < 1.0:
				size *= 0.5 + 0.5 * part
			elif square in line:
				size *= 1.18
			_mark(side, _square(square).get_center(), size, 0.45 if square == faint else 1.0 if line.is_empty() or square in line else 0.36)
	if spot >= 0 and can_act() and rules.moves(pos).has(spot):
		_mark(turn(), _square(spot).get_center(), cell * 0.32, 0.3)
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-10.0))


## Side 0 crosses, side 1 rings.
func _mark(side: int, at: Vector2, size: float, light: float) -> void:
	var ink := (Ui.ACCENT if side == 0 else Color.WHITE) * light
	ink.a = 1.0
	if side == 1:
		Shapes.ring(self, at, size * 1.08, 0.3, ink)
		return
	for way in [Vector2(1, 1), Vector2(1, -1)]:
		draw_line(at - way * size * 0.8, at + way * size * 0.8, ink, size * 0.32)
		for end in [-1.0, 1.0]:
			Shapes.disc(self, at + way * size * 0.8 * end, size * 0.16, ink)


func draw_piece(side: int, at: Vector2, radius: float) -> void:
	_mark(side, at, radius * 0.95, 1.0)
