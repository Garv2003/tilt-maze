extends "res://shared/board_duel.gd"
## Flip Side: trap a line of the other side's discs between two of yours and
## they all turn over. The number on a square is how many would turn.

const Rules := preload("res://games/flip_side/rules.gd")
const TURN := 0.26  # time one disc takes to turn
const STAGGER := 0.07

var _options := {}  # square: the discs it turns, as bits
var _turning := {}  # square: delay
var _placed := -1
var _age := 0.0
var _long := 0.0
var _rings := 0


func _init() -> void:
	rules = Rules.new()


func _ready() -> void:
	open_duel("flip_side", "Flip Side", "Trap a line of theirs to flip it")


func turned() -> void:
	_options.clear()
	var side := turn()
	if is_human(side):
		for square in rules.moves(pos):
			_options[square] = rules.flips(pos[side], pos[1 - side], square)


func played(before: PackedInt64Array, move: int, side: int) -> void:
	var bits: int = rules.flips(before[side], before[1 - side], move)
	var at := Vector2i(move % 8, move / 8)
	_placed = move
	_turning.clear()
	_age = 0.0
	_rings = 0
	_long = TURN
	for square in rules.order:
		if (bits >> square) & 1:
			var by := (Vector2i(square % 8, square / 8) - at).abs()
			_turning[square] = maxi(by.x, by.y) * STAGGER
			_long = maxf(_long, _turning[square] + TURN)
	hud.play("tap", 1.0 if side == 0 else 0.8)
	var many := _turning.size()
	if past.size() == 6:
		hud.show_hint("A corner can never be flipped back", 9999.0)
	elif past.size() == 14:
		hud.show_hint("", 0.1)
	if over:
		return
	if turn() == side:
		say("%s must pass" % side_name(1 - side) if duo or side == 0 else "You must pass", 1.8)
	elif many >= 7:
		say("%d flips!" % many)
		hud.play("great")
		hud.shake(6.0)
		hud.burst(_square(move).get_center(), Ui.ACCENT if side == 0 else Color.WHITE, 16)


func busy() -> bool:
	return _placed >= 0


func animate(delta: float) -> void:
	_age += delta
	# One rising note for each step the flip spreads.
	while _rings < 7 and _age >= (_rings + 1) * STAGGER and (_rings + 1) * STAGGER + TURN <= _long + 0.001:
		_rings += 1
		hud.play("tick", pow(1.12, _rings))
	if _age >= _long:
		settle()


func settle() -> void:
	_placed = -1
	_turning.clear()
	dirty = true


func spot_at(at: Vector2) -> int:
	if not board.has_point(at):
		return -1
	var side: int = rules.size
	var cell := Vector2i((at - board.position) / board.size * side).clampi(0, side - 1)
	return (cell.y + _off()) * 8 + cell.x + _off()


func first_spot() -> int:
	return _options.keys()[0] if not _options.is_empty() else 27


func arrow(from: int, way: Vector2i) -> int:
	var to := (Vector2i(from % 8, from / 8) + way).clampi(_off(), 7 - _off())
	return to.y * 8 + to.x


func choose(at: int) -> void:
	if _options.has(at):
		commit(at)
	else:
		hud.play("tick", 0.6)
		if past.size() < 6:
			hud.show_hint("Tap a number to go there", 4.0)


func plate_score(side: int) -> int:
	return Rules.count(pos[side])


func plate_unit() -> String:
	return "discs"


func score_line() -> String:
	var a := plate_score(0)
	var b := plate_score(1)
	return "%d to %d" % [maxi(a, b), mini(a, b)]


func _off() -> int:
	return (8 - rules.size) / 2


func _square(square: int) -> Rect2:
	var cell: float = board.size.x / rules.size
	return Rect2(board.position + Vector2(square % 8 - _off(), square / 8 - _off()) * cell, Vector2(cell, cell))


func draw_board() -> void:
	var side: int = rules.size
	var cell := board.size.x / side
	for i in side + 1:
		var by := i * cell
		draw_line(board.position + Vector2(by, 0), board.position + Vector2(by, board.size.y), Ui.DIM, 3.0)
		draw_line(board.position + Vector2(0, by), board.position + Vector2(board.size.x, by), Ui.DIM, 3.0)
	var aimed: int = _options.get(spot, 0)
	var radius := cell * 0.38
	for square in rules.order:
		var middle := _square(square).get_center()
		var owner := 0 if (pos[0] >> square) & 1 else 1 if (pos[1] >> square) & 1 else -1
		if owner < 0:
			if _options.has(square) and square != spot:
				draw_circle(middle, radius * 0.86, Color(0.5, 0.5, 0.5), false, 3.0, true)
				write(str(Rules.count(_options[square])), middle, 32, Color(0.85, 0.85, 0.85))
			continue
		if square == _placed:
			var grow := minf(1.0, 0.6 + _age * 3.0)
			draw_piece(owner, middle, radius * grow)
		elif _turning.has(square):
			var part := clampf((_age - _turning[square]) / TURN, 0.0, 1.0)
			draw_set_transform(middle, 0.0, Vector2(maxf(0.06, absf(1.0 - part * 2.0)), 1.0))
			draw_piece(owner if part > 0.5 else 1 - owner, Vector2.ZERO, radius)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_piece(owner, middle, radius)
		if square == last and not busy():
			draw_circle(middle, radius * 0.26, Color.BLACK if owner == 0 else Color.WHITE, true, -1.0, true)
		if (aimed >> square) & 1:
			# Would turn: shows the mover's piece inside.
			draw_circle(middle, radius * 0.74, Color.BLACK, true, -1.0, true)
			draw_piece(turn(), middle, radius * 0.56)
	if aimed != 0:
		draw_piece(turn(), _square(spot).get_center(), radius)
	if keys and spot >= 0:
		draw_cursor(_square(spot).grow(-4.0))
