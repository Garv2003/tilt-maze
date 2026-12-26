extends Node2D
## Room for One More: lay three pieces on the board, then get three more. Full
## rows and columns vanish, and two at once pay triple.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")
const Hud := preload("res://shared/hud.gd")
const Rules := preload("res://games/one_more_room/rules.gd")

const LIFT := 90.0  # how far a dragged piece floats above the finger
const SNAP := 1.2  # squares between a piece and the place it clicks into
const VANISH := 0.3
const GONE := -1
const TALL := 1.36  # the board and the tray, for a board of 1

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var board := 0
var tray: Array = [GONE, GONE, GONE]
var score := 0
var laid := 0
var cleared := 0  # rows and columns so far
var held := -1  # which of the three is in hand
var ended := false

var _hold := Vector2.ZERO  # corner of the piece in hand, in pixels
var _grab := Vector2.ZERO
var _finger := -1
var _keys := false
var _pick := 0
var _spot := Vector2i(3, 3)
var _fits := [true, true, true]
var _fade := {}  # square -> delay before it goes
var _age := 0.0
var _dirty := true
var _seen := Rect2()


func _ready() -> void:
	Rules.prepare()
	Shapes.prepare(self)
	hud.setup(self, "one_more_room", "Room for One More", "Drag the pieces onto the board")
	restart()


func restart() -> void:
	board = 0
	score = 0
	laid = 0
	cleared = 0
	held = -1
	ended = false
	_finger = -1
	_fade.clear()
	tray = Rules.deal(board, rng)
	hud.score(0)
	hud.show_hint("Drag the pieces onto the board", 9999.0)
	_changed()


func _changed() -> void:
	for i in 3:
		_fits[i] = tray[i] != GONE and Rules.fits(board, tray[i])
	_dirty = true


## Lays one of the three with its corner on a square. False if it does not fit.
func place(which: int, spot: Vector2i) -> bool:
	if ended or tray[which] == GONE:
		return false
	var bits := Rules.mask(tray[which], spot)
	if bits == 0 or board & bits != 0:
		return false
	var size: int = Rules.cells[tray[which]].size()
	var middle := Vector2(spot) + Vector2(Rules.wide[tray[which]]) / 2.0
	board |= bits
	tray[which] = GONE
	held = -1
	laid += 1
	score += size
	hud.buzz(10)
	hud.play("tap", 0.8 + size * 0.04)
	var lines := Rules.lines(board)
	if lines > 0:
		_clear(lines, middle)
	if tray == [GONE, GONE, GONE]:
		tray = Rules.deal(board, rng)
		hud.play("tick", 1.3)
	hud.score(score)
	_changed()
	if laid == 3:
		hud.show_hint("Fill a row or column", 9999.0)
	if not _fits.has(true):
		ended = true
		hud.shake(6.0)
		hud.finish(score)
	return true


## One line pays 10, two 30, three 60, and so on.
func _clear(lines: int, middle: Vector2) -> void:
	var gone := Rules.full(board)
	board &= ~gone
	cleared += lines
	score += 5 * lines * (lines + 1)
	_fade.clear()
	_age = 0.0
	for square in 64:
		if gone >> square & 1:
			_fade[square] = Vector2(square % 8 + 0.5, square / 8 + 0.5).distance_to(middle) * 0.03
	var at := _board().position + middle * _cell()
	hud.burst(at, Ui.ACCENT, 10 * lines)
	hud.buzz(20)
	if board == 0:
		score += 100
		hud.play("win")
		hud.show_hint("All clear! +100", 4.0)
	elif lines > 1:
		hud.play("great")
		hud.shake(3.0 * lines)
		hud.show_hint("%d lines at once: +%d" % [lines, 5 * lines * (lines + 1)], 4.0)
	else:
		hud.play("good", 0.9 + (cleared % 5) * 0.12)
		if cleared == 1:
			hud.show_hint("Two lines at once pay triple", 9999.0)
		elif cleared > 3:
			hud.show_hint("", 0.1)


func advance(delta: float) -> void:
	if not _fade.is_empty():
		_age += delta
		_dirty = true
		if _age > VANISH + 0.35:
			_fade.clear()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	if _board() != _seen:
		_seen = _board()
		_dirty = true
	if _dirty:
		_dirty = false
		queue_redraw()


# Places on screen.

func _board() -> Rect2:
	var all := hud.fit(Vector2(1.0, TALL))
	return Rect2(all.position, Vector2(all.size.x, all.size.x))


func _cell() -> float:
	return _board().size.x / 8.0


func _slot(which: int) -> Rect2:
	var all := hud.fit(Vector2(1.0, TALL))
	var top := all.size.x * 1.04
	return Rect2(all.position + Vector2(which * all.size.x / 3.0, top), Vector2(all.size.x / 3.0, all.size.y - top))


## Small enough for the largest piece, five squares long.
func _small() -> float:
	return minf(_slot(0).size.y / 5.0, _slot(0).size.x / 5.4)


func _rest(which: int) -> Vector2:
	return _slot(which).get_center() - Vector2(Rules.wide[tray[which]]) * _small() / 2.0


## The nearest place where the piece in hand fits, or -1,-1.
func _best() -> Vector2i:
	var none := Vector2i(-1, -1)
	if held < 0:
		return none
	var want := (_hold - _board().position) / _cell()
	var best := none
	var top := SNAP if not _keys else 0.1
	for y in range(floori(want.y) - 1, ceili(want.y) + 2):
		for x in range(floori(want.x) - 1, ceili(want.x) + 2):
			var off := want.distance_to(Vector2(x, y))
			if off < top:
				var bits := Rules.mask(tray[held], Vector2i(x, y))
				if bits != 0 and board & bits == 0:
					top = off
					best = Vector2i(x, y)
	return best


func _unhandled_input(event: InputEvent) -> void:
	if ended:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_touch(event.index, event.position)
		elif not event.pressed and event.index == _finger:
			_drag(event.position)
			_finger = -1
			_let_go()
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event.position)
	elif event.is_action_pressed("ui_accept"):
		_use_key()
	else:
		for way in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
			if event.is_action_pressed(way[0], true):
				_arrow(way[1])


func _touch(finger: int, point: Vector2) -> void:
	_keys = false
	held = -1
	for i in 3:
		if tray[i] != GONE and _slot(i).grow(10.0).has_point(point):
			lift(i)
			_finger = finger
			_grab = ((point - _rest(i)) / _small()).clamp(Vector2.ZERO, Vector2(Rules.wide[tray[i]]))
			_drag(point)
			return


func lift(which: int) -> void:
	held = which
	hud.play("tick")
	_dirty = true


func _drag(point: Vector2) -> void:
	_hold = point - _grab * _cell() - Vector2(0, LIFT)
	_dirty = true


func _let_go() -> void:
	var spot := _best()
	if spot.x >= 0:
		place(held, spot)
	else:
		if _hold.y + _cell() < _board().end.y:
			hud.play("tick", 0.6)
		held = -1
	_dirty = true


func _arrow(way: Vector2i) -> void:
	_dirty = true
	if _finger != -1:
		return
	_keys = true
	if held < 0:
		for i in 3:
			_pick = posmod(_pick + (way.x if way.x != 0 else 1), 3)
			if tray[_pick] != GONE:
				break
		return
	var room := Vector2i(8, 8) - Rules.wide[tray[held]]
	if _spot.y + way.y > room.y:
		held = -1  # down and off the board means back to the tray
		return
	_spot = (_spot + way).clamp(Vector2i.ZERO, room)
	_hold = _board().position + Vector2(_spot) * _cell()


## Space takes the marked piece, or lays the one in hand.
func _use_key() -> void:
	_dirty = true
	if _finger != -1:
		return
	if not _keys or held < 0:
		_keys = true
		if tray[_pick] == GONE:
			_arrow(Vector2i.RIGHT)
		lift(_pick)
		_spot = _spot.clamp(Vector2i.ZERO, Vector2i(8, 8) - Rules.wide[tray[held]])
		_hold = _board().position + Vector2(_spot) * _cell()
	elif not place(held, _spot):
		hud.play("hit")


func _draw() -> void:
	var rect := _board()
	var cell := _cell()
	var spot := _best()
	var ghost := Rules.mask(tray[held], spot) if spot.x >= 0 else 0
	var soon := Rules.full(board | ghost) if ghost != 0 else 0
	for square in 64:
		var at := rect.position + (Vector2(square % 8, square / 8) + Vector2(0.5, 0.5)) * cell
		var ink := Color(0.15, 0.15, 0.15)
		var size := 0.94
		if ghost >> square & 1:
			ink = Ui.ACCENT.darkened(0.45)
		elif board >> square & 1:
			ink = Color.WHITE
		if soon >> square & 1 and ghost >> square & 1 == 0:
			# These squares will go: they shrink to show it.
			Shapes.tile(self, at, cell * 0.94, 0.16, Color(0.15, 0.15, 0.15))
			ink = Ui.ACCENT
			size = 0.66
		Shapes.tile(self, at, cell * size, 0.16, ink)
	for square: int in _fade:
		var part := clampf((_age - _fade[square]) / VANISH, 0.0, 1.0)
		if part < 1.0 and board >> square & 1 == 0:
			var at := rect.position + (Vector2(square % 8, square / 8) + Vector2(0.5, 0.5)) * cell
			Shapes.tile(self, at, cell * 0.94 * (1.0 - part), 0.16, Ui.ACCENT)
	for i in 3:
		if tray[i] == GONE or i == held:
			continue
		_piece(tray[i], _rest(i), _small(), Color.WHITE if _fits[i] else Ui.DIM)
		if _keys and held < 0 and i == _pick:
			draw_rect(_slot(i).grow(-6.0), Ui.ACCENT, false, 6.0)
	if held >= 0:
		_piece(tray[held], _hold, cell, Color.BLACK, 0.1)
		_piece(tray[held], _hold, cell, Ui.ACCENT)


func _piece(piece: int, corner: Vector2, size: float, ink: Color, more := 0.0) -> void:
	for cell: Vector2i in Rules.cells[piece]:
		Shapes.tile(self, corner + (Vector2(cell) + Vector2(0.5, 0.5)) * size, size * (0.94 + more), 0.16, ink)
