extends "res://shared/board_duel.gd"
## Sent There: nine small boards of three in a row make a big one. The square
## you take sends the rival to the small board in the same place.

const Rules := preload("res://games/sent_there/rules.gd")
const DROP := 0.18

var _legal := PackedInt32Array()
var _age := -1.0
var _taken := -1  # the small board won with the last move


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("sent_there", "Sent There", "Your square picks the rival's next board")


func turned() -> void:
	_legal.clear()
	if turn() >= 0:
		_legal = rules.moves(pos)


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_age = 0.0
	_taken = -1
	hud.play("tap", 1.0 if side == 0 else 0.8)
	var ink := Ui.ACCENT if side == 0 else Color.WHITE
	if pos[Rules.WON_0 + side] != before[Rules.WON_0 + side]:
		_taken = move / 9
		hud.burst(_small(_taken).get_center(), ink, 18)
		hud.play("good" if side == 0 or duo else "hit")
	if over:
		hud.show_hint("", 0.1)
		if rules.result(pos) < 2:
			hud.play("great" if rules.result(pos) == 0 or duo else "bad")
			for board_won in 9:
				if pos[Rules.WON_0 + rules.result(pos)] >> board_won & 1:
					hud.burst(_small(board_won).get_center(), Ui.ACCENT if rules.result(pos) == 0 else Color.WHITE, 10)
	elif past.size() == 6:
		hud.show_hint("Win three small boards in a row", 9999.0)
	elif past.size() == 14:
		hud.show_hint("", 0.1)
	if not over and is_human(1 - side) and pos[Rules.GOAL] < 0:
		say("Play anywhere!")


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= DROP:
		settle()


func settle() -> void:
	_age = -1.0
	_taken = -1
	dirty = true


func _small(which: int) -> Rect2:
	var side := board.size.x / 3.0
	return Rect2(board.position + Vector2(which % 3, which / 3) * side, Vector2(side, side)).grow(-side * 0.025)


func _square(move: int) -> Rect2:
	var small := _small(move / 9).grow(-board.size.x * 0.008)
	var cell := small.size.x / 3.0
	var square := move % 9
	return Rect2(small.position + Vector2(square % 3, square / 3) * cell, Vector2(cell, cell))


func spot_at(at: Vector2) -> int:
	if not board.has_point(at):
		return -1
	var third := board.size.x / 3.0
	var big := Vector2i((at - board.position) / third).clampi(0, 2)
	var small := _small(big.y * 3 + big.x)
	var cell := Vector2i((at - small.position) / small.size * 3.0).clampi(0, 2)
	return (big.y * 3 + big.x) * 9 + cell.y * 3 + cell.x


func first_spot() -> int:
	return pos[Rules.GOAL] * 9 + 4 if pos[Rules.GOAL] >= 0 else 40


func arrow(from: int, way: Vector2i) -> int:
	var at := Vector2i(from / 9 % 3 * 3 + from % 3, from / 27 * 3 + from % 9 / 3)
	at = (at + way).clampi(0, 8)
	return (at.y / 3 * 3 + at.x / 3) * 9 + at.y % 3 * 3 + at.x % 3


func choose(at: int) -> void:
	if _legal.has(at):
		commit(at)
		return
	hud.play("tick", 0.6)
	if pos[Rules.GOAL] >= 0 and at / 9 != pos[Rules.GOAL]:
		say("Play in the bright board")
		hud.show_hint("Play in the bright board", 4.0)


func plate_score(side: int) -> int:
	return Rules.count(pos[Rules.WON_0 + side])


func plate_unit() -> String:
	return "boards won"


func score_line() -> String:
	var won := [plate_score(0), plate_score(1)]
	if rules.result(pos) < 2 and Rules.wins(pos[Rules.WON_0 + rules.result(pos)]):
		return "Three boards in a row"
	return "%d boards to %d" % [won.max(), won.min()]


func draw_piece(side: int, at: Vector2, radius: float) -> void:
	_mark(side, at, radius * 0.95, 1.0)


## Side 0 crosses, side 1 rings.
func _mark(side: int, at: Vector2, size: float, light: float) -> void:
	var ink := (Ui.ACCENT if side == 0 else Color.WHITE) * light
	ink.a = 1.0
	if side == 1:
		Shapes.ring(self, at, size, 0.3, ink)
		return
	for way in [Vector2(1, 1), Vector2(1, -1)]:
		draw_line(at - way * size * 0.8, at + way * size * 0.8, ink, size * 0.32)


## The boards of the winning row, once there is one.
func _row() -> int:
	if rules.result(pos) in [0, 1]:
		for line: int in Rules.LINES:
			if pos[Rules.WON_0 + rules.result(pos)] & line == line:
				return line
	return 0


func draw_board() -> void:
	var mine := can_act()
	var goal := pos[Rules.GOAL]
	var ahead := -1  # the board a touch would send the rival to
	if mine and spot >= 0 and _legal.has(spot):
		var then: PackedInt64Array = rules.play(pos, spot)
		ahead = then[Rules.GOAL] if rules.turn(then) >= 0 else -1
	var cell := _square(0).size.x
	# Plates first, then lines, then marks: things alike are drawn together.
	for which in 9:
		var small := _small(which)
		if over or pos[Rules.DONE] >> which & 1:
			rounded(small, Color(0.1, 0.1, 0.1), 16.0)
		elif goal < 0 or goal == which:
			rounded(small, Color(0.2, 0.2, 0.2), 16.0, Ui.ACCENT if turn() == 0 else Color.WHITE, 6)
		else:
			rounded(small, Color(0.1, 0.1, 0.1), 16.0)
		if which == ahead and which != goal:
			rounded(small, Color(0.1, 0.1, 0.1), 16.0, Color.WHITE if turn() == 0 else Ui.ACCENT, 4)
	for which in 9:
		if pos[Rules.DONE] >> which & 1:
			continue
		var open := not over and (goal < 0 or goal == which)
		var ink := Color(0.62, 0.62, 0.62) if open else Color(0.34, 0.34, 0.34)
		var inner := _small(which).grow(-board.size.x * 0.008)
		for i in [1, 2]:
			draw_rect(Rect2(inner.position + Vector2(i * cell - 1.5, 10), Vector2(3, inner.size.y - 20)), ink)
			draw_rect(Rect2(inner.position + Vector2(10, i * cell - 1.5), Vector2(inner.size.x - 20, 3)), ink)
	var part := clampf(_age / DROP, 0.0, 1.0) if _age >= 0.0 else 1.0
	for side in 2:
		for which in 9:
			var done := pos[Rules.DONE] >> which & 1 == 1
			for square in 9:
				if pos[which] >> (square + side * 9) & 1:
					var size := cell * 0.32
					if which * 9 + square == last:
						size *= 0.5 + 0.5 * part
					_mark(side, _square(which * 9 + square).get_center(), size, 0.3 if done else 1.0)
	if last >= 0 and pos[Rules.DONE] >> (last / 9) & 1 == 0:
		Shapes.disc(self, _square(last).get_center(), cell * 0.09, Color.WHITE)
	var row := _row()
	for which in 9:
		for side in 2:
			if pos[Rules.WON_0 + side] >> which & 1:
				var size := _small(which).size.x * 0.4
				if which == _taken:
					size *= 0.6 + 0.4 * part
				_mark(side, _small(which).get_center(), size, 1.0 if row == 0 or row >> which & 1 else 0.4)
	if mine and spot >= 0 and _legal.has(spot):
		_mark(turn(), _square(spot).get_center(), cell * 0.32, 0.6)
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-4.0))
