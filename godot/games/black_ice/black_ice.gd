extends Node2D
## Black Ice: you slide until something stops you. Come to a stop exactly on the
## ring. Thin ice turns to rock once you have crossed it.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Save := preload("res://shared/save.gd")

const HINT := "SWIPE TO SLIDE AND STOP ON THE RING"
const HINT_THIN := "THIN ICE TURNS TO ROCK BEHIND YOU"
const BAR := 96.0
const SPEED := 26.0  # tiles a second
const GROW := 0.18  # seconds a rock takes to rise
const WAYS := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}

var level := 1
var par := 0
## Shortest route as U, D, L and R. The bot uses it.
var answer := ""
var size := Vector2i.ONE
var rock := {}
var thin := {}
var at := Vector2i.ZERO
var ring := Vector2i.ZERO
var won := false

var hud := Hud.new()

var _levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/black_ice/levels.json"))
## Undo list: [place before, thin tiles that turned to rock].
var _trail: Array = []
var _shown := Vector2.ZERO
var _path: Array[Vector2i] = []  # stops the puck still has to be drawn reaching
var _rising := {}  # thin tile -> seconds since it was crossed
var _bump := 0.0
var _bump_way := Vector2.ZERO
var _ending := -1.0
var _moving := true
var _input := GridInput.new()
var _box := StyleBoxFlat.new()
var _undo := _make_button("Undo", undo)
var _reset := _make_button("Start over", restart)


func _ready() -> void:
	hud.setup(self, "black_ice", "BLACK ICE", HINT)
	hud.next.connect(func() -> void: deal(level + 1))
	_input.arrows_swipe = true
	_input.swiped.connect(swipe)
	add_child(_input)
	deal(Save.best("black_ice") + 1)
	refresh()


func restart() -> void:
	deal(level)


## The shipped rinks in order. After the last one the harder half comes back
## turned round, three ways in turn.
func deal(number: int) -> void:
	level = number
	var index := level - 1
	var turn := 0
	if index >= _levels.size():
		var half := _levels.size() / 2
		turn = (index - _levels.size()) / half % 3 + 1
		index = half + (index - _levels.size()) % half
	var rows: PackedStringArray = _levels[index][0].split("/")
	answer = _levels[index][1]
	if turn & 1:
		answer = answer.replace("L", "l").replace("R", "L").replace("l", "R")
	if turn & 2:
		answer = answer.replace("U", "u").replace("D", "U").replace("u", "D")
	par = answer.length()
	size = Vector2i(rows[0].length(), rows.size())
	rock.clear()
	thin.clear()
	for y in size.y:
		for x in size.x:
			var tile := Vector2i(x, y)
			match rows[size.y - 1 - y if turn & 2 else y][size.x - 1 - x if turn & 1 else x]:
				"#":
					rock[tile] = true
				"x":
					thin[tile] = true
				"S":
					at = tile
				"O":
					ring = tile
	won = false
	_ending = -1.0
	_trail.clear()
	_path.clear()
	_rising.clear()
	_shown = at
	_bump = 0.0
	_moving = true
	_input.cells = size
	hud.title.text = "LEVEL %d     GOAL: %d SWIPE%s" % [level, par, "" if par == 1 else "S"]
	var new_ice := index in range(30, 36) and not thin.is_empty()
	hud.show_hint(HINT if level <= 3 else HINT_THIN if new_ice else "", 9999.0)
	_count()


func moves() -> int:
	return _trail.size()


func _blocked(tile: Vector2i) -> bool:
	return rock.has(tile) or not Rect2i(Vector2i.ZERO, size).has_point(tile)


## Slides until something is in the way. Only stopping on the ring counts.
func swipe(way: Vector2i) -> void:
	if won:
		return
	if _blocked(at + way):
		_bump = 0.12
		_bump_way = way
		_moving = true
		hud.play("hit", 1.8)
		return
	var from := at
	var raised: Array[Vector2i] = []
	while not _blocked(at + way):
		if thin.has(at):
			rock[at] = true
			raised.append(at)
			_rising[at] = -Vector2(at - from).length() / SPEED
		at += way
	_trail.append([from, raised])
	_path.append(at)
	_moving = true
	hud.play("whoosh", 1.3)
	hud.buzz()
	_count()
	if at == ring:
		won = true


func undo() -> void:
	if won or _trail.is_empty():
		return
	var last: Array = _trail.pop_back()
	at = last[0]
	for tile in last[1]:
		rock.erase(tile)
		_rising.erase(tile)
	_path.clear()
	_shown = at
	_moving = true
	hud.play("tick", 0.8)
	_count()


func _count() -> void:
	hud.message.text = "%d swipe%s" % [moves(), "" if moves() == 1 else "s"]


func advance(delta: float) -> void:
	if not _path.is_empty():
		_moving = true
		var goal := Vector2(_path[0])
		# Swipes made ahead of the picture hurry it along.
		_shown = _shown.move_toward(goal, delta * SPEED * _path.size())
		if _shown == goal:
			_path.remove_at(0)
			_land(goal)
	if _bump > 0.0:
		_bump = maxf(0.0, _bump - delta)
		_moving = true
	for tile in _rising:
		if _rising[tile] < GROW:
			_rising[tile] += delta
			_moving = true
	if _ending > 0.0:
		_ending -= delta
		_moving = true
		if _ending <= 0.0:
			var headline := "PERFECT" if moves() <= par else "GREAT" if moves() <= par * 1.5 + 1 else "SOLVED"
			hud.cleared(level, headline, "%d SWIPES     GOAL %d" % [moves(), par])


func _land(where: Vector2) -> void:
	if won and _path.is_empty():
		_ending = 0.7
		hud.play("great")
		hud.buzz(30)
		hud.burst(_centre(where), Ui.ACCENT, 28)
	else:
		hud.play("tap", 0.8)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	var room := hud.area()
	var half := (minf(room.size.x, 700.0) - 16.0) / 2.0
	_undo.position = Vector2(room.get_center().x - half - 8.0, room.end.y - BAR)
	_reset.position = Vector2(room.get_center().x + 8.0, room.end.y - BAR)
	_undo.size = Vector2(half, BAR)
	_reset.size = _undo.size
	room.size.y -= BAR + 16.0
	room = room.grow(-12.0)
	var cell := minf(minf(room.size.x / size.x, room.size.y / size.y), 120.0)
	var board := Rect2(room.get_center() - Vector2(size) * cell / 2.0, Vector2(size) * cell)
	if board != _input.rect or _moving:
		_input.rect = board
		_moving = false
		queue_redraw()


func _centre(tile: Vector2) -> Vector2:
	return _input.rect.position + (tile + Vector2(0.5, 0.5)) * _input.rect.size.x / size.x


func _draw() -> void:
	var board := _input.rect
	var cell := board.size.x / size.x
	_box.draw_center = false
	_box.border_color = Color.WHITE
	_box.set_border_width_all(6)
	_box.set_corner_radius_all(18)
	draw_style_box(_box, board.grow(11.0))
	_box.draw_center = true
	_box.set_border_width_all(0)

	for y in size.y:
		for x in size.x:
			draw_circle(_centre(Vector2(x, y)), 3.0, Ui.DIM)
	_draw_tracks(cell)
	for tile in thin:
		_draw_thin(tile, cell)
	for tile in rock:
		if not thin.has(tile):
			_square(tile, cell * 0.94, Color.WHITE)

	var goal := _centre(ring)
	draw_circle(goal, cell * 0.34, Ui.ACCENT, false, cell * 0.1, true)
	var puck := _centre(_shown + _bump_way * 0.14 * sin(PI * _bump / 0.12))
	draw_circle(puck, cell * 0.34, Color.BLACK)
	draw_circle(puck, cell * 0.28, Ui.ACCENT, true, -1.0, true)
	if _ending > 0.0:
		var out := 1.0 - _ending / 0.7
		draw_circle(goal, cell * (0.34 + out * 1.1), Color(Ui.ACCENT, 1.0 - out), false, 6.0, true)


## Scratches left on the ice, so you can see where you have been.
func _draw_tracks(cell: float) -> void:
	var done := _trail.size() - _path.size()
	for i in mini(done + 1, _trail.size()):
		var from := _centre(_trail[i][0])
		var to := _centre(_shown)
		if i < done:
			to = _centre(_trail[i + 1][0] if i + 1 < _trail.size() else at)
		draw_line(from, to, Ui.DIM, cell * 0.07)


func _draw_thin(tile: Vector2i, cell: float) -> void:
	var up := clampf(_rising.get(tile, 0.0) / GROW, 0.0, 1.0)
	var middle := _centre(tile)
	if up < 1.0:
		_box.draw_center = false
		_box.border_color = Color(0.55, 0.55, 0.55)
		_box.set_border_width_all(4)
		_square(tile, cell * 0.84, Color.BLACK)
		_box.draw_center = true
		_box.set_border_width_all(0)
		_draw_crack(middle, cell, Color(0.55, 0.55, 0.55))
	if up > 0.0:
		_square(tile, cell * 0.94 * up, Color.WHITE)
		_draw_crack(middle, cell * up, Color.BLACK)


func _draw_crack(middle: Vector2, cell: float, color: Color) -> void:
	draw_polyline(PackedVector2Array([
		middle + Vector2(-0.26, -0.3) * cell, middle + Vector2(0.02, -0.1) * cell,
		middle + Vector2(-0.08, 0.08) * cell, middle + Vector2(0.24, 0.3) * cell,
	]), color, 4.0)


func _square(tile: Vector2i, side: float, color: Color) -> void:
	_box.bg_color = color
	_box.set_corner_radius_all(int(side * 0.16))
	draw_style_box(_box, Rect2(_centre(tile) - Vector2(side, side) / 2.0, Vector2(side, side)))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode in [KEY_Z, KEY_BACKSPACE]:
			undo()
		elif event.keycode == KEY_R:
			restart()


func _make_button(text: String, action: Callable) -> Button:
	var node := Ui.button(text, Ui.Kind.OUTLINE)
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2.ZERO
	node.pressed.connect(action)
	add_child(node)
	return node
