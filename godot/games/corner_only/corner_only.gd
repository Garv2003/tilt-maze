extends "res://shared/board_duel.gd"
## Corners Only: lay ten odd pieces on a shared board. Yours may touch each
## other only at the corners. Drag a piece out of the tray; a tap on it turns it.

const Rules := preload("res://games/corner_only/rules.gd")
const DROP := 0.16
const TRAY := 100  # spots from here on are pieces in the tray
const GAPS := 0.03
const TRAY_TALL := 0.36

var _fit := {}  # piece -> every place it can still go
var _held := -1
var _way := PackedInt32Array()  # how each piece in the tray is turned
var _moved := false  # the finger has taken the piece out of the tray
var _lifting := false
var _was := false  # the piece was already in hand when touched
var _age := -1.0


func _init() -> void:
	rules = Rules.new()
	_way.resize(Rules.PIECES.size())


func _ready() -> void:
	open_duel("corner_only", "Corners Only", "Drag a piece onto the ring")


func proportions() -> Vector2:
	return Vector2(1.0, 1.0 + GAPS + TRAY_TALL)


func dealt() -> void:
	_way.fill(0)


## Whose pieces lie in the tray.
func _owner() -> int:
	return maxi(turn(), 0) if duo else 0


func turned() -> void:
	_held = -1
	_lifting = false
	_fit.clear()
	for place in rules.places(pos, _owner()):
		var which: int = Rules.piece[place]
		if not _fit.has(which):
			_fit[which] = PackedInt32Array()
		_fit[which].append(place)


func played(before: PackedInt64Array, _move: int, side: int) -> void:
	_age = 0.0
	hud.play("tap", 0.9 if side == 0 else 0.75)
	if past.size() == 2:
		hud.show_hint("Yours touch only at the corners", 9999.0)
	elif past.size() == 6:
		hud.show_hint("", 0.1)
	if over:
		hud.show_hint("", 0.1)
		if rules.result(pos) < 2:
			hud.play("great" if rules.result(pos) == 0 or duo else "bad")
	elif turn() == side:
		say("%s no room. Go again" % ("Computer has" if side == 0 and not duo else "You have" if not duo else "Player %d has" % (2 - side)), 2.0)
	if pos[12 + side] == 0 and before[12 + side] > 0:
		say("All ten pieces!")
		hud.play("good")


func busy() -> bool:
	return _age >= 0.0


func animate(delta: float) -> void:
	_age += delta
	if _age >= DROP:
		settle()


func settle() -> void:
	_age = -1.0
	dirty = true


func _cell() -> float:
	return board.size.x / Rules.SIZE


func _field() -> Rect2:
	return Rect2(board.position, Vector2(board.size.x, board.size.x))


func _slot(which: int) -> Rect2:
	var size := Vector2(board.size.x / 5.0, board.size.x * TRAY_TALL / 2.0)
	return Rect2(board.position + Vector2(0, board.size.x * (1.0 + GAPS)) + Vector2(which % 5, which / 5) * size, size)


func spot_at(at: Vector2) -> int:
	if _lifting:
		if not _moved and _slot(_held).grow(8.0).has_point(at):
			return TRAY + _held
		_moved = true
		# The piece floats above the finger, so it can be seen. Let go over the
		# tray and it goes back.
		at.y -= _cell() * 1.7
		if at.y > _field().end.y + _cell() * 0.5:
			return TRAY + _held
		at = at.clamp(_field().position, _field().end - Vector2.ONE)
	if _field().has_point(at):
		var cell := Vector2i((at - _field().position) / _cell()).clampi(0, 9)
		return cell.y * 10 + cell.x
	for which in Rules.PIECES.size():
		if _slot(which).has_point(at):
			return TRAY + which
	return -1


func first_spot() -> int:
	for which in Rules.PIECES.size():
		if _fit.has(which):
			return TRAY + which
	return TRAY


func arrow(from: int, way: Vector2i) -> int:
	if from >= TRAY:
		var to := Vector2i((from - TRAY) % 5, (from - TRAY) / 5) + way
		if to.y < 0:
			return 90 + to.x * 2
		to = to.clamp(Vector2i.ZERO, Vector2i(4, 1))
		return TRAY + to.y * 5 + to.x
	var at := Vector2i(from % 10, from / 10) + way
	if at.y > 9:
		return TRAY + at.x / 2
	at = at.clampi(0, 9)
	return at.y * 10 + at.x


func pressed(at: int) -> void:
	_lifting = false
	_moved = false
	if at < TRAY:
		return
	var which := at - TRAY
	if Rules.used(pos, turn(), which):
		return
	if not _fit.has(which):
		hud.play("tick", 0.6)
		say("No room for this one")
		return
	_was = _held == which
	_held = which
	_lifting = true
	dirty = true
	hud.play("tick")
	if not _was and _places().is_empty():
		_turn()


## The places left for the piece in hand, turned as it is now.
func _places() -> PackedInt32Array:
	var found := PackedInt32Array()
	for place: int in _fit.get(_held, PackedInt32Array()):
		if Rules.turned[place] == _way[_held]:
			found.append(place)
	return found


## Turns the piece in hand to the next way round that fits somewhere.
func _turn() -> void:
	for i in Rules.shapes[_held].size():
		_way[_held] = (_way[_held] + 1) % Rules.shapes[_held].size()
		if not _places().is_empty():
			break
	dirty = true


## The place nearest to a square for the piece in hand, or -1 if none is near.
func _near(square: int) -> int:
	var middle := _middle(_way[_held])
	var best := -1
	var gap := 1.7
	for place in _places():
		var at := Vector2(Rules.corner[place] % 10, Rules.corner[place] / 10) + middle
		var away := at.distance_to(Vector2(square % 10, square / 10))
		if away < gap:
			gap = away
			best = place
	return best


## Where the piece in hand is held, from its top left square.
func _middle(way: int) -> Vector2:
	var most := Vector2i.ZERO
	for cell: Vector2i in Rules.shapes[_held][way]:
		most = most.max(cell)
	return Vector2(most) / 2.0


func choose(at: int) -> void:
	_lifting = false
	dirty = true
	if at >= TRAY:
		if _was and at - TRAY == _held and not _moved:
			_turn()
			hud.play("tick", 1.2)
		return
	if _held < 0:
		say("Pick a piece first")
		hud.play("tick", 0.6)
		return
	var place := _near(at)
	if place >= 0:
		commit(place)
		return
	hud.play("bad", 1.2)
	say("Cover your ring first" if pos[10 + turn()] == 0 else "Touch a corner of yours")


func plate_score(side: int) -> int:
	return pos[12 + side]


func plate_unit() -> String:
	return "squares left"


func score_line() -> String:
	return "%d squares left to %d" % [mini(pos[12], pos[13]), maxi(pos[12], pos[13])]


## A solid square and an open one.
func draw_piece(side: int, at: Vector2, radius: float) -> void:
	_lay(side, [Vector2i.ZERO], at - Vector2.ONE * radius * 0.92, radius * 1.84, 1.0)


## A whole piece, solid or open.
func _lay(side: int, cells: Array, at: Vector2, size: float, light: float) -> void:
	var ink := (Ui.ACCENT if side == 0 else Color.WHITE) * light
	ink.a = 1.0
	_join(cells, at, size, size * 0.05, ink)
	if side == 1:
		_join(cells, at, size, size * 0.19, Color(0.12, 0.12, 0.12))


## Every run of squares as one block, so there are no seams.
func _join(cells: Array, at: Vector2, size: float, inset: float, ink: Color) -> void:
	for way: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		for cell: Vector2i in cells:
			if cells.has(cell - way):
				continue
			var long := 1
			while cells.has(cell + way * long):
				long += 1
			if long == 1 and (way == Vector2i.DOWN or cells.has(cell + Vector2i.DOWN) or cells.has(cell + Vector2i.UP)) and cells.size() > 1:
				continue
			var tall := Vector2.ONE * size + Vector2(way) * size * (long - 1)
			Shapes.bar(self, Rect2(at + Vector2(cell) * size, tall).grow(-inset), size * 0.18, ink)


func draw_board() -> void:
	var cell := _cell()
	var field := _field()
	var mine := can_act()
	for i in 100:
		draw_rect(Rect2(field.position + Vector2(i % 10, i / 10) * cell, Vector2(cell, cell)).grow(-2.0), Color(0.17, 0.17, 0.17))
	for side in 2:
		if pos[10 + side] == 0:
			var at := field.position + (Vector2(Rules.STARTS[side] % 10, Rules.STARTS[side] / 10) + Vector2(0.5, 0.5)) * cell
			Shapes.ring(self, at, cell * 0.38, 0.35, Ui.ACCENT if side == 0 else Color.WHITE)
	for i in range(17, pos.size()):
		var side := int(pos[i] >= Rules.SECOND)
		var place := pos[i] % Rules.SECOND
		var at := field.position + Vector2(Rules.corner[place] % 10, Rules.corner[place] / 10) * cell
		_lay(side, Rules.shapes[Rules.piece[place]][Rules.turned[place]], at, cell, 1.0)
		if i == pos.size() - 1 and not over:
			for square in Rules.squares(place):
				Shapes.disc(self, field.position + (Vector2(square % 10, square / 10) + Vector2(0.5, 0.5)) * cell, cell * 0.1, Color.BLACK if side == 0 else Color.WHITE)
	# Where the next piece can be hooked on.
	if mine and pos[10 + turn()] > 0:
		for square in Rules.tips(pos, turn()):
			var at := field.position + (Vector2(square % 10, square / 10) + Vector2(0.5, 0.5)) * cell
			if turn() == 0:
				Shapes.disc(self, at, cell * 0.12, Ui.ACCENT)
			else:
				Shapes.ring(self, at, cell * 0.15, 0.4, Color.WHITE)
	_draw_tray(mine)
	if mine and _held >= 0 and spot >= 0 and spot < TRAY:
		var place := _near(spot)
		var cells: Array = Rules.shapes[_held][_way[_held]]
		if place >= 0:
			_lay(turn(), cells, field.position + Vector2(Rules.corner[place] % 10, Rules.corner[place] / 10) * cell, cell, 0.75)
		else:
			var at := Vector2(spot % 10, spot / 10) - _middle(_way[_held])
			_join(cells, field.position + at * cell, cell, cell * 0.12, Color(0.45, 0.45, 0.45))
	if keys and spot >= 0:
		if spot >= TRAY:
			draw_cursor(_slot(spot - TRAY).grow(-4.0))
		else:
			draw_cursor(Rect2(field.position + Vector2(spot % 10, spot / 10) * cell, Vector2(cell, cell)))


func _draw_tray(mine: bool) -> void:
	var owner := _owner()
	for which in Rules.PIECES.size():
		var slot := _slot(which)
		var gone: bool = Rules.used(pos, owner, which)
		if which == _held and mine:
			rounded(slot.grow(-4.0), Color(0.2, 0.2, 0.2), 14.0, Ui.ACCENT if owner == 0 else Color.WHITE, 5)
		if gone or (which == _held and _moved and _lifting):
			continue
		var cells: Array = Rules.shapes[which][_way[which]]
		var most := Vector2i.ZERO
		for at: Vector2i in cells:
			most = most.max(at)
		var size := board.size.x * TRAY_TALL / 2.0 * 0.3
		var from := slot.get_center() - Vector2(most + Vector2i.ONE) * size / 2.0
		if _fit.has(which):
			_lay(owner, cells, from, size, 1.0)
		else:
			_join(cells, from, size, size * 0.05, Color(0.3, 0.3, 0.3))
