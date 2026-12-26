extends "res://shared/board_duel.gd"
## Chess with all its rules. Side 0 sits below and is solid; the match before
## decides who begins.

const Rules := preload("res://games/chess/rules.gd")
const Core := preload("res://games/chess/core.gd")
const Men := preload("res://games/chess/men.gd")
const Thinker := preload("res://games/chess/mind.gd")

const SLIDE := 0.2
const PROMOTE := [Core.QUEEN, Core.KNIGHT, Core.ROOK, Core.BISHOP]
const DARK := Color(0.13, 0.13, 0.13)
const PALE := Color(0.27, 0.27, 0.27)
const WHY := ["", "Checkmate", "No move left, but no check", "The same position three times", "Fifty moves without a capture", "Too few pieces left to win"]

var _legal := {}  # square: the moves of the piece on it
var _held := -1
var _asking := -1  # the square where a pawn is about to be promoted
var _age := -1.0
var _taken := 0  # piece just captured, shown until it is reached
var _taken_at := -1
var _checked := -1  # square of a king in check


func _init() -> void:
	rules = Rules.new()
	mind = Thinker.new()


func _ready() -> void:
	open_duel("chess", "Chess", "Tap a piece, then a square")


func turned() -> void:
	_legal.clear()
	_held = -1
	_asking = -1
	_checked = -1
	if rules.check(pos):
		_checked = pos.find(Core.KING if pos[Rules.TURN] == 0 else -Core.KING)
	if not is_human(turn()):
		return
	for move in rules.moves(pos):
		if not _legal.has(move & 63):
			_legal[move & 63] = []
		_legal[move & 63].append(move)


func played(before: PackedInt64Array, move: int, side: int) -> void:
	_age = 0.0
	var to := move >> 6 & 63
	_taken_at = to
	_taken = before[to]
	if absi(before[move & 63]) == Core.PAWN and to == before[Rules.OPEN]:
		_taken_at = to + (8 if side == 0 else -8)
		_taken = before[_taken_at]
	var tone := 1.0 if side == 0 else 0.8
	if _taken != 0:
		hud.play("hit", tone)
		hud.burst(_square(_taken_at).get_center(), Ui.ACCENT if side == 1 else Color.WHITE, 10)
	else:
		hud.play("tap", tone)
	if over:
		hud.show_hint("", 0.1)
		return
	var left := 100 - pos[Rules.QUIET]
	if _checked >= 0:
		say("Check!")
		hud.play("good", tone)
		hud.show_hint("Save your king" if is_human(turn()) else "", 9999.0)
	elif move >> 12 > 0:
		hud.play("great", tone)
	elif left <= 20:
		hud.show_hint("Draw in %d moves without a capture" % ceili(left / 2.0), 9999.0)
	else:
		hud.show_hint(_hint if past.size() < 6 else "", 9999.0)


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= SLIDE:
		settle()


func settle() -> void:
	_age = -1.0
	_taken = 0
	dirty = true


func _square(square: int) -> Rect2:
	var cell := board.size.x / 8.0
	return Rect2(board.position + Vector2(square % 8, square / 8) * cell, Vector2(cell, cell))


func spot_at(at: Vector2) -> int:
	if not board.has_point(at):
		return -1
	var cell := Vector2i((at - board.position) / board.size * 8.0).clampi(0, 7)
	return cell.y * 8 + cell.x


func first_spot() -> int:
	return _legal.keys()[-1] if not _legal.is_empty() else 52


func arrow(from: int, way: Vector2i) -> int:
	var to := (Vector2i(from % 8, from / 8) + way).clampi(0, 7)
	return to.y * 8 + to.x


## Also the start of a drag: letting go on a target makes the move.
func pressed(at: int) -> void:
	if _asking < 0 and _legal.has(at) and at != _held:
		_held = at
		dirty = true
		hud.play("tick")


## The squares that offer a queen, knight, rook and bishop to a new pawn.
func _offer(i: int) -> int:
	return _asking + i * (8 if _asking < 8 else -8)


func choose(at: int) -> void:
	dirty = true
	if _asking >= 0:
		for i in 4:
			if at == _offer(i):
				commit(_held | _asking << 6 | PROMOTE[i] << 12)
				return
		_asking = -1
		return
	if _held >= 0:
		for move in _legal[_held]:
			if move >> 6 & 63 != at:
				continue
			if move >> 12 > 0:
				_asking = at
				hud.play("open")
				hud.show_hint("Choose a new piece", 9999.0)
			else:
				commit(move)
			return
	if not _legal.has(at):
		hud.play("tick", 0.6)
		var own := pos[at] > 0 if turn() == 0 else pos[at] < 0
		if own:
			say("Save your king" if _checked >= 0 else "It cannot move")


func plate_score(side: int) -> int:
	return Rules.material(pos, side)


func plate_unit() -> String:
	return "strength"


func score_line() -> String:
	return WHY[pos[Rules.REASON]]


func draw_board() -> void:
	var cell := board.size.x / 8.0
	for square in 64:
		draw_rect(_square(square), PALE if (square / 8 + square) % 2 == 0 else DARK)
	if last >= 0:
		for square in [last & 63, last >> 6 & 63]:
			draw_rect(_square(square).grow(-4.0), Color(0.55, 0.55, 0.55), false, 5.0)
	if _checked >= 0:
		draw_rect(_square(_checked).grow(-5.0), Color.WHITE, false, 9.0)
	if _held >= 0:
		draw_rect(_square(_held).grow(-4.0), Ui.ACCENT, false, 8.0)
	var part := clampf(_age / SLIDE, 0.0, 1.0) if _age >= 0.0 else 1.0
	part = 1.0 - (1.0 - part) * (1.0 - part)
	if _taken != 0:
		_man(_taken, _square(_taken_at).get_center(), 1.0 - part * 0.6)
	var mover := last >> 6 & 63 if last >= 0 and _age >= 0.0 else -1
	for square in 64:
		if pos[square] != 0 and square != mover:
			_man(pos[square], _seen_at(square, part), 1.0)
	if mover >= 0:
		_man(pos[mover], _square(last & 63).get_center().lerp(_square(mover).get_center(), part), 1.0 + sin(part * PI) * 0.1)
	if _held >= 0 and _asking < 0:
		for move in _legal.get(_held, []):
			var at := _square(move >> 6 & 63).get_center()
			if pos[move >> 6 & 63] != 0:
				draw_circle(at, cell * 0.44, Ui.ACCENT, false, 6.0, true)
			else:
				Shapes.disc(self, at, cell * 0.17, Color.BLACK)
				Shapes.disc(self, at, cell * 0.13, Ui.ACCENT)
	if _asking >= 0:
		for i in 4:
			var box := _square(_offer(i))
			draw_rect(box, Color.BLACK)
			draw_rect(box.grow(-3.0), Ui.ACCENT, false, 6.0)
			_man(PROMOTE[i] * (1 if turn() == 0 else -1), box.get_center(), 0.9)
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-4.0))


## When a king castles, the rook slides too.
func _seen_at(square: int, part: float) -> Vector2:
	var at := _square(square).get_center()
	if _age < 0.0 or last < 0 or absi(pos[square]) != Core.ROOK:
		return at
	var from := last & 63
	var to := last >> 6 & 63
	if absi(pos[to]) == Core.KING and absi(to - from) == 2 and square == (from + to) / 2:
		return _square((from & 56) + (7 if to > from else 0)).get_center().lerp(at, part)
	return at


func _man(piece: int, at: Vector2, grow: float) -> void:
	var side := 0 if piece > 0 else 1
	Men.draw(self, absi(piece), side, at, board.size.x / 8.0 * 0.42 * grow, Ui.ACCENT if side == 0 else Color.WHITE)
