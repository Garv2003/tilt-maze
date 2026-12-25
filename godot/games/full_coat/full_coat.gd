extends Node3D
## Full Coat: a paint ball slides until something stops it and coats the floor
## on its way. Coat every tile. No room has a spot you cannot get back from, so
## there is no way to lose.
##
## Room letters: # wall, . floor, S the floor tile the ball starts on.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Save := preload("res://shared/save.gd")

const FILE := "res://games/full_coat/levels.json"
const WAYS := {"U": Vector2i.UP, "R": Vector2i.RIGHT, "D": Vector2i.DOWN, "L": Vector2i.LEFT}
const SPEED := 24.0  # tiles per second
const POP_TIME := 0.32
const WAVE_TIME := 0.9  # the last wave over a finished floor
const RADIUS := 0.4
const RIM := 0.3  # width of the outer wall
const MOST_CELLS := 200
const BARE := Color(0.42, 0.42, 0.42)
const WALL := Color(0.17, 0.17, 0.17)

static var _rooms: Array = []

var level := 1
var par := 0
var swipes := 0
var size := Vector2i.ONE
var floor_cells := {}  # cell -> its place in the MultiMesh
var painted := {}  # cell -> seconds since it was painted
var at := Vector2i.ZERO
var sliding := false
var done := false

var hud := Hud.new()

var _way := Vector2i.ZERO
var _queued := Vector2i.ZERO
var _part := 0.0  # how far the ball is on its way to the next tile
var _run := 0  # fresh tiles in this slide, for the rising pitch
var _popping: Array[Vector2i] = []
var _wave := 0.0
var _input := GridInput.new()
var _camera := Camera3D.new()
var _ball := Ui.ball(RADIUS, Ui.lit(Ui.ACCENT))
var _tiles := MultiMesh.new()


func _ready() -> void:
	Ui.light_scene(self)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees = Vector3(-60, 0, 0)
	add_child(_camera)
	# A black shell seen from inside makes an edge that keeps the ball clear of
	# the white tiles.
	var shell := Ui.paint(Color.BLACK)
	shell.cull_mode = BaseMaterial3D.CULL_FRONT
	_ball.add_child(Ui.ball(RADIUS + 0.08, shell))
	add_child(_ball)

	_tiles.transform_format = MultiMesh.TRANSFORM_3D
	_tiles.use_colors = true
	_tiles.mesh = BoxMesh.new()
	_tiles.instance_count = MOST_CELLS
	var paint := Ui.lit(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	var node := MultiMeshInstance3D.new()
	node.multimesh = _tiles
	node.material_override = paint
	node.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	add_child(node)

	hud.setup(self, "full_coat", "FULL COAT", "SWIPE TO COAT EVERY TILE")
	hud.next.connect(func() -> void: deal(level + 1))
	_input.arrows_swipe = true
	_input.swiped.connect(swipe)
	add_child(_input)
	deal(Save.best("full_coat") + 1)


func restart() -> void:
	deal(level)


static func rooms() -> Array:
	if _rooms.is_empty():
		_rooms = load(FILE).data
	return _rooms


## Rows and shortest known answer of a level. After the last room the harder
## half comes round again, mirrored a new way each time.
static func room(number: int) -> Dictionary:
	var all := rooms()
	if number <= all.size():
		return all[number - 1]
	var half := all.size() / 2
	var extra := number - all.size() - 1
	var from: Dictionary = all[half + extra % (all.size() - half)]
	var rows: Array = from.rows.duplicate()
	var path: String = from.path
	var turn := 1 + (extra / (all.size() - half)) % 3
	if turn & 1:
		rows = rows.map(func(row: String) -> String: return row.reverse())
		path = path.replace("L", "l").replace("R", "L").replace("l", "R")
	if turn & 2:
		rows.reverse()
		path = path.replace("U", "u").replace("D", "U").replace("u", "D")
	return {"rows": rows, "path": path}


func deal(number: int) -> void:
	level = number
	var now := room(level)
	size = Vector2i(now.rows[0].length(), now.rows.size())
	par = now.path.length()
	floor_cells.clear()
	painted.clear()
	_popping.clear()
	var used := 0
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			var letter: String = now.rows[y][x]
			if letter == "#":
				_place_wall(used, Vector2(x, y), Vector2.ONE)
			else:
				floor_cells[cell] = used
				if letter == "S":
					at = cell
			used += 1
	var middle := Vector2(size - Vector2i.ONE) / 2.0
	for side in [-1.0, 1.0]:
		_place_wall(used, middle + Vector2(side * (size.x + RIM) / 2.0, 0), Vector2(RIM, size.y + RIM * 2.0))
		_place_wall(used + 1, middle + Vector2(0, side * (size.y + RIM) / 2.0), Vector2(size.x, RIM))
		used += 2
	_tiles.visible_instance_count = used
	for cell in floor_cells:
		_show_tile(cell, -1.0)
	swipes = 0
	sliding = false
	done = false
	_way = Vector2i.ZERO
	_queued = Vector2i.ZERO
	_part = 0.0
	_run = 0
	_wave = 0.0
	hud.title.text = "ROOM %d" % level
	hud.message.text = "0 / %d" % par
	if level <= 3:
		hud.show_hint("SWIPE TO COAT EVERY TILE")
	else:
		hud.show_hint("")
	_paint(at)
	painted[at] = POP_TIME
	_show_tile(at, POP_TIME)
	refresh()


func _place_wall(number: int, centre: Vector2, wide: Vector2) -> void:
	var box := Basis.from_scale(Vector3(wide.x, 0.7, wide.y))
	_tiles.set_instance_transform(number, Transform3D(box, Vector3(centre.x, 0.0, centre.y)))
	_tiles.set_instance_color(number, WALL)


## One swipe. During a slide it is kept for when the ball stops.
func swipe(way: Vector2i) -> void:
	if done:
		return
	if sliding:
		_queued = way
		return
	if not floor_cells.has(at + way):
		hud.play("tick", 0.6)
		return
	_way = way
	_part = 0.0
	_run = 0
	sliding = true
	swipes += 1
	hud.message.text = "%d / %d" % [swipes, par]
	hud.play("whoosh")


func advance(delta: float) -> void:
	for cell in _popping:
		painted[cell] += delta
	if done:
		if _wave < WAVE_TIME:
			_wave += delta
			if _wave >= WAVE_TIME:
				var headline := "PERFECT" if swipes <= par else "GREAT" if swipes <= par * 1.4 else "CLEARED"
				hud.cleared(level, headline, "%d swipes   Target %d" % [swipes, par])
		return
	if not sliding:
		return
	_part += SPEED * delta
	while sliding and _part >= 1.0:
		_part -= 1.0
		at += _way
		_paint(at)
		if done or not floor_cells.has(at + _way):
			sliding = false
			_part = 0.0
			hud.play("tap", 0.8)
			hud.buzz(8)
	if not sliding and not done and _queued != Vector2i.ZERO:
		var way := _queued
		_queued = Vector2i.ZERO
		swipe(way)


func _paint(cell: Vector2i) -> void:
	if painted.has(cell):
		return
	painted[cell] = 0.0
	_popping.append(cell)
	if painted.size() == 1:
		return
	_run += 1
	hud.play("tick", 1.0 + _run * 0.08)
	if painted.size() == floor_cells.size():
		done = true
		hud.play("great")
		hud.buzz(20)
		hud.burst(_camera.unproject_position(Vector3(cell.x, 0.5, cell.y)))


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	_fit_camera()
	for cell in painted if done else _popping:
		_show_tile(cell, painted[cell])
	for i in range(_popping.size() - 1, -1, -1):
		if painted[_popping[i]] >= POP_TIME:
			_popping.remove_at(i)
	var ahead := Vector2(at) + Vector2(_way) * _part
	var spot := Vector3(ahead.x, 0.4 + RADIUS, ahead.y)
	if spot != _ball.position:  # a still picture is not drawn again
		_ball.position = spot
	# Stretches along the slide, which reads as speed.
	var pull := 0.35 if sliding else 0.0
	var shape := Vector3(1.0 + absi(_way.x) * pull, 1.0 - pull * 0.3, 1.0 + absi(_way.y) * pull)
	if not shape.is_equal_approx(_ball.scale):
		_ball.scale = shape


## A bare tile lies low and dark. Paint makes it jump up and turn white.
func _show_tile(cell: Vector2i, age: float) -> void:
	var high := -0.12
	var color := BARE
	var side := 0.9
	if age >= 0.0:
		var t := clampf(age / POP_TIME, 0.0, 1.0)
		high = lerpf(-0.12, 0.14, t) + sin(t * PI) * 0.35
		color = BARE.lerp(Color.WHITE, minf(1.0, t * 2.5))
		side = 0.95
	if done:
		var late := (_wave - Vector2(cell).distance_to(Vector2(at)) * 0.05) / 0.3
		high += sin(clampf(late, 0.0, 1.0) * PI) * 0.45
	var box := Basis.from_scale(Vector3(side, 0.3, side))
	_tiles.set_instance_transform(floor_cells[cell], Transform3D(box, Vector3(cell.x, high, cell.y)))
	_tiles.set_instance_color(floor_cells[cell], color)


## Fits the room between the score and the hint.
func _fit_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	var space := hud.area()
	var box := Rect2()
	for i in 8:
		var corner := Vector3(
			-0.5 - RIM if i & 1 else size.x - 0.5 + RIM,
			-0.35 if i & 2 else 0.35,
			-0.5 - RIM if i & 4 else size.y - 0.5 + RIM
		) * _camera.basis
		var flat := Vector2(corner.x, corner.y)
		box = Rect2(flat, Vector2.ZERO) if i == 0 else box.expand(flat)
	# One tile is never wider than about 110 px, so small rooms stay calm.
	var unit := maxf(maxf(box.size.x / space.size.x, box.size.y / space.size.y), 1.0 / 110.0)
	var off := (space.get_center() - view / 2.0) * unit
	var middle := box.get_center() + Vector2(-off.x, off.y)
	var place: Vector3 = _camera.basis * Vector3(middle.x, middle.y, 40.0)
	if not is_equal_approx(_camera.size, view.x * unit) or not place.is_equal_approx(_camera.position):  # a still picture is not drawn again
		_camera.size = view.x * unit
		_camera.position = place
