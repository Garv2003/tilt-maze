extends "res://shared/board_duel.gd"
## Nowhere Left: step to a tile beside you, then knock out any empty tile. Who
## cannot step any more has lost.

const Rules := preload("res://games/nowhere_left/rules.gd")
const SLIDE := 0.16
const FALL := 0.32

var _legal := PackedInt32Array()
var _age := -1.0
var _length := SLIDE
var _from := -1  # where the sliding piece came from
var _side := 0
var _fallen := -1


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("nowhere_left", "Nowhere Left", "Step, then knock out a tile")


func turned() -> void:
	_legal.clear()
	if turn() < 0:
		return
	_legal = rules.moves(pos)
	if is_human(turn()):
		var what := "Step" if pos[4] == 0 else "Knock out a tile"
		hud.message.text = "Player %d: %s" % [turn() + 1, what.to_lower()] if duo else what


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_age = 0.0
	_side = side
	if move < Rules.KNOCK:
		_from = before[1 + side]
		_length = SLIDE
		hud.play("tick", 1.0 if side == 0 else 0.8)
		return
	_fallen = move - Rules.KNOCK
	_length = FALL
	hud.play("hit", 1.3 if side == 0 else 1.1)
	if past.size() == 8:
		hud.show_hint("", 0.1)
	if over:
		var loser := 1 - side
		hud.burst(_tile(pos[1 + loser]).get_center(), Color.WHITE if loser == 1 else Ui.ACCENT, 24)
		hud.shake(8.0)
		hud.play("great" if side == 0 or duo else "bad")
	elif is_human(1 - side) and Rules.count(Rules.steps(pos, 1 - side)) == 1:
		say("Only one way out!")


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= _length:
		settle()


func settle() -> void:
	_age = -1.0
	_from = -1
	_fallen = -1
	dirty = true


func _tile(square: int) -> Rect2:
	var cell := board.size.x / Rules.SIZE
	return Rect2(board.position + Vector2(square % 8, square / 8) * cell, Vector2(cell, cell))


func spot_at(at: Vector2) -> int:
	if not board.has_point(at):
		return -1
	var cell := Vector2i((at - board.position) / board.size * Rules.SIZE).clampi(0, Rules.SIZE - 1)
	return cell.y * 8 + cell.x


func first_spot() -> int:
	return pos[1 + maxi(turn(), 0)]


func arrow(from: int, way: Vector2i) -> int:
	var to := (Vector2i(from % 8, from / 8) + way).clampi(0, Rules.SIZE - 1)
	return to.y * 8 + to.x


func choose(at: int) -> void:
	var move := at + (Rules.KNOCK if pos[4] == 1 else 0)
	if _legal.has(move):
		commit(move)
		return
	hud.play("tick", 0.6)
	if pos[4] == 0 and at != pos[1 + turn()]:
		say("One step only" if Rules.open_tiles(pos) >> at & 1 else "Not there")


func score_line() -> String:
	return "%d tiles were left" % Rules.count(pos[0])


func draw_board() -> void:
	var cell := board.size.x / Rules.SIZE
	var part := clampf(_age / _length, 0.0, 1.0) if _age >= 0.0 else 1.0
	var mine := can_act()
	var stepping := mine and pos[4] == 0
	for square in 48:
		if square % 8 >= Rules.SIZE:
			continue
		var middle := _tile(square).get_center()
		if pos[0] >> square & 1:
			var lit := stepping and _legal.has(square)
			Shapes.tile(self, middle, cell * 0.9, 0.16, Color(0.46, 0.46, 0.46) if lit else Color(0.24, 0.24, 0.24))
			if lit:
				Shapes.tile(self, middle, cell * 0.8, 0.14, Color(0.24, 0.24, 0.24))
		elif square == _fallen:
			var light := 0.6 * (1.0 - part)
			Shapes.tile(self, middle, cell * 0.9 * (1.0 - part * 0.7), 0.16, Color(light, light, light))
		elif last == square + Rules.KNOCK and not over:
			Shapes.disc(self, middle, cell * 0.06, Color(0.4, 0.4, 0.4))
	if stepping:
		for square in _legal:
			var here := square == spot
			if turn() == 0:
				Shapes.disc(self, _tile(square).get_center(), cell * (0.2 if here else 0.1), Ui.ACCENT)
			else:
				Shapes.ring(self, _tile(square).get_center(), cell * (0.2 if here else 0.12), 0.4, Color.WHITE)
	elif mine and spot >= 0 and _legal.has(spot + Rules.KNOCK):
		var middle := _tile(spot).get_center()
		for way in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(middle - way * cell * 0.2, middle + way * cell * 0.2, Color.WHITE, cell * 0.09)
	for side in 2:
		var at := _tile(pos[1 + side]).get_center()
		if _from >= 0 and side == _side:
			at = _tile(_from).get_center().lerp(at, smoothstep(0.0, 1.0, part))
		var size := cell * 0.33
		if over and rules.result(pos) != side:
			size *= 0.75
		if mine and side == turn():
			Shapes.ring(self, at, size + cell * 0.08, 0.1, Ui.ACCENT if side == 0 else Color.WHITE)
		draw_piece(side, at, size)
	if keys and spot >= 0:
		draw_cursor(_tile(spot).grow(-cell * 0.04))
