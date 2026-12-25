extends Node3D
## Tip Over: roll a 1x1x2 block over floating tiles and stand it up in the hole.
## Every roll can be rolled back, and a fall only costs the move, so no board
## can be spoiled.
##
## Board letters: # tile, S start, O hole, w weak (breaks under a standing
## block), a and b pads that raise the bridges A and B when stood on.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const GridInput := preload("res://shared/grid_input.gd")
const Save := preload("res://shared/save.gd")

const FILE := "res://games/tip_over/levels.json"
const WAYS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
## How the block lies, kept in z of its state. x and y are its first cell.
const STAND := 0
const ALONG_X := 1
const ALONG_Y := 2

const ROLL_TIME := 0.15
const FALL_TIME := 0.5
const SINK_TIME := 0.4
const RISE_TIME := 0.7  # the board floating up at the start of a level
const TILE := Vector3(0.94, 0.3, 0.94)
const BLOCK := Vector3(0.9, 1.9, 0.9)
const EDGE := 0.08
const MOST_PARTS := 400

enum { READY, ROLLING, FALLING, SINKING, DONE }

static var _boards: Array = []

var level := 1
var par := 0
var moves := 0
var falls := 0
var board := {}  # cell -> letter
var size := Vector2i.ONE
var block := Vector3i.ZERO
var open := 0  # bit 0: bridges A are up, bit 1: bridges B
var phase := READY

var hud := Hud.new()

var _from := Vector3i.ZERO
var _way := Vector2i.ZERO
var _queued := Vector2i.ZERO
var _time := 0.0
var _rise := 0.0
var _raised := [0.0, 0.0]
var _start := Vector3i.ZERO
var _dirty := true
var _input := GridInput.new()
var _camera := Camera3D.new()
var _block := Ui.block(BLOCK, Ui.lit(Ui.ACCENT))
var _parts := MultiMesh.new()


func _ready() -> void:
	Ui.light_scene(self)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees = Vector3(-52, 14, 0)
	add_child(_camera)
	# A black shell seen from inside makes an edge that keeps the block clear of
	# the white tiles.
	var shell := Ui.paint(Color.BLACK)
	shell.cull_mode = BaseMaterial3D.CULL_FRONT
	_block.add_child(Ui.block(BLOCK + Vector3.ONE * EDGE * 2.0, shell))
	add_child(_block)

	_parts.transform_format = MultiMesh.TRANSFORM_3D
	_parts.use_colors = true
	_parts.mesh = BoxMesh.new()
	_parts.instance_count = MOST_PARTS
	var paint := Ui.lit(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	var tiles := MultiMeshInstance3D.new()
	tiles.multimesh = _parts
	tiles.material_override = paint
	tiles.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	add_child(tiles)

	hud.setup(self, "tip_over", "TIP OVER", "Swipe to roll. Stand in the hole")
	hud.next.connect(func() -> void: deal(level + 1))
	_input.arrows_swipe = true
	_input.swiped.connect(move)
	add_child(_input)
	deal(Save.best("tip_over") + 1)


func restart() -> void:
	deal(level)


static func boards() -> Array:
	if _boards.is_empty():
		_boards = load(FILE).data
	return _boards


## Rows of a level. After the last board the harder half comes round again,
## mirrored a new way each time, which keeps it just as solvable.
static func rows_of(number: int) -> Array:
	var all := boards()
	if number <= all.size():
		return all[number - 1].rows
	var half := all.size() / 2
	var extra := number - all.size() - 1
	var rows: Array = all[half + extra % (all.size() - half)].rows.duplicate()
	var turn := 1 + (extra / (all.size() - half)) % 3
	if turn & 1:
		rows = rows.map(func(row: String) -> String: return row.reverse())
	if turn & 2:
		rows.reverse()
	return rows


static func par_of(number: int) -> int:
	var all := boards()
	if number <= all.size():
		return int(all[number - 1].par)
	var half := all.size() / 2
	return int(all[half + (number - all.size() - 1) % (all.size() - half)].par)


static func read(rows: Array) -> Dictionary:
	var found := {}
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != ".":
				found[Vector2i(x, y)] = rows[y][x]
	return found


static func start_of(cells: Dictionary) -> Vector3i:
	var at: Vector2i = cells.find_key("S")
	return Vector3i(at.x, at.y, STAND)


## Where the block ends up after rolling once.
static func rolled(from: Vector3i, way: Vector2i) -> Vector3i:
	var along := ALONG_X if way.x != 0 else ALONG_Y
	var far := way.x + way.y > 0
	var by := 1
	var lie := from.z
	if from.z == STAND:
		lie = along
		by = 1 if far else 2
	elif from.z == along:
		lie = STAND
		by = 2 if far else 1
	return Vector3i(from.x + way.x * by, from.y + way.y * by, lie)


static func second_cell(at: Vector3i) -> Vector2i:
	return Vector2i(at.x + int(at.z == ALONG_X), at.y + int(at.z == ALONG_Y))


## Can the block rest here? `up` holds the bridges that are raised.
static func holds(cells: Dictionary, at: Vector3i, up: int) -> bool:
	var one: String = cells.get(Vector2i(at.x, at.y), ".")
	if at.z == STAND:
		return one != "." and one != "w" and _solid(one, up)
	var two: String = cells.get(second_cell(at), ".")
	return _solid(one, up) and _solid(two, up)


static func _solid(letter: String, up: int) -> bool:
	match letter:
		".": return false
		"A": return up & 1 != 0
		"B": return up & 2 != 0
	return true


## The raised bridges after the block comes to rest.
static func pressed(cells: Dictionary, at: Vector3i, up: int) -> int:
	if at.z == STAND:
		match cells[Vector2i(at.x, at.y)]:
			"a": return up | 1
			"b": return up | 2
	return up


static func is_home(cells: Dictionary, at: Vector3i) -> bool:
	return at.z == STAND and cells.get(Vector2i(at.x, at.y), ".") == "O"


func deal(number: int) -> void:
	level = number
	var rows := rows_of(level)
	board = read(rows)
	size = Vector2i(rows[0].length(), rows.size())
	par = par_of(level)
	_start = start_of(board)
	block = _start
	_from = block
	open = 0
	_raised = [0.0, 0.0]
	moves = 0
	falls = 0
	phase = READY
	_queued = Vector2i.ZERO
	_time = 0.0
	_rise = 0.0
	_dirty = true
	hud.title.text = "LEVEL %d" % level
	hud.message.text = "0 / %d" % par
	hud.show_hint(_lesson(), 6.0)
	refresh()


## Says what is new the first time a kind of tile turns up.
func _lesson() -> String:
	var letters := board.values()
	if level <= 3:
		return "Swipe to roll. Stand in the hole"
	if "a" in letters and "w" not in letters:
		return "STAND ON THE PAD TO RAISE TILES"
	if "w" in letters and "a" not in letters:
		return "DO NOT STAND ON CRACKED TILES"
	return ""


## One roll. A swipe during a roll is kept for when it ends.
func move(way: Vector2i) -> void:
	if phase == ROLLING:
		_queued = way
	if phase != READY:
		return
	_from = block
	_way = way
	block = rolled(block, way)
	moves += 1
	hud.message.text = "%d / %d" % [moves, par]
	phase = ROLLING
	_time = 0.0


func advance(delta: float) -> void:
	if phase == DONE:
		return
	if _rise < RISE_TIME:
		_rise += delta
		_dirty = true
	for i in 2:
		if open & (1 << i) and _raised[i] < 1.0:
			_raised[i] = minf(1.0, _raised[i] + delta * 4.0)
			_dirty = true
	if phase == READY:
		return
	_time += delta
	if phase == ROLLING and _time >= ROLL_TIME:
		_land()
	elif phase == FALLING and _time >= FALL_TIME:
		block = _from
		phase = READY
		_queued = Vector2i.ZERO
	elif phase == SINKING and _time >= SINK_TIME:
		phase = DONE
		var headline := "PERFECT" if moves <= par else "GREAT" if moves <= par * 1.4 else "CLEARED"
		hud.cleared(level, headline, "%d moves   Target %d" % [moves, par])


func _land() -> void:
	_time = 0.0
	if not holds(board, block, open):
		phase = FALLING
		falls += 1
		hud.play("bad", 1.2)
		hud.buzz(30)
		return
	if is_home(board, block):
		phase = SINKING
		hud.play("great")
		hud.burst(_camera.unproject_position(_centre(block)))
		return
	phase = READY
	var now := pressed(board, block, open)
	if now != open:
		open = now
		hud.play("good")
		hud.buzz(20)
	else:
		hud.play("tap", 0.8 if block.z == STAND else 1.0)
	hud.buzz(8)
	if _queued != Vector2i.ZERO:
		var way := _queued
		_queued = Vector2i.ZERO
		move(way)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	_fit_camera()
	var pose := _pose()
	if pose != _block.transform:  # a still picture is not drawn again
		_block.transform = pose
	if _dirty:
		_dirty = false
		_place_tiles()


func _centre(at: Vector3i) -> Vector3:
	var two := second_cell(at)
	var high := BLOCK.y / 2.0 if at.z == STAND else BLOCK.x / 2.0
	return Vector3((at.x + two.x) / 2.0, high, (at.y + two.y) / 2.0)


func _rest(at: Vector3i) -> Transform3D:
	var basis := Basis.IDENTITY
	if at.z == ALONG_X:
		basis = Basis(Vector3.FORWARD, PI / 2)
	elif at.z == ALONG_Y:
		basis = Basis(Vector3.RIGHT, PI / 2)
	return Transform3D(basis, _centre(at))


## The block on screen: tipping over an edge, tumbling, sinking or at rest.
func _pose() -> Transform3D:
	match phase:
		ROLLING:
			return _tipped(ease(_time / ROLL_TIME, 1.6))
		FALLING:
			var pose := _tipped(1.0 + _time / FALL_TIME * 0.7)
			pose.origin.y -= 26.0 * _time * _time
			return pose
		SINKING, DONE:
			var pose := _rest(block)
			pose.origin.y -= 2.3 * ease(minf(_time / SINK_TIME, 1.0), 2.0) if phase == SINKING else 2.3
			return pose
	var pose := _rest(block)
	pose.origin.y += 2.0 * ease(1.0 - minf(_rise / 0.35, 1.0), 2.0)
	return pose


func _tipped(turns: float) -> Transform3D:
	var two := second_cell(_from)
	var dir := Vector3(_way.x, 0, _way.y)
	var edge := Vector3(_from.x, 0, _from.y) + dir * 0.5
	if _way.x > 0 or _way.y > 0:
		edge = Vector3(two.x, 0, two.y) + dir * 0.5
	var turn := Basis(Vector3.UP.cross(dir), turns * PI / 2)
	var rest := _rest(_from)
	return Transform3D(turn * rest.basis, edge + turn * (rest.origin - edge))


## Draws every tile as one or more boxes of a single MultiMesh.
func _place_tiles() -> void:
	_parts.visible_instance_count = 0
	var used := 0
	for cell in board:
		var letter: String = board[cell]
		var wait := Vector2(cell).distance_to(Vector2(_start.x, _start.y)) * 0.035
		var low := ease(1.0 - clampf((_rise - wait) / 0.35, 0.0, 1.0), 2.5)
		var drop := -1.2 * low
		var wide := Vector3(1.0 - low * 0.5, 1.0, 1.0 - low * 0.5)
		var at := Vector3(cell.x, drop, cell.y)
		for part in _shape(letter):
			var middle: Vector3 = at + part[0] * wide
			_parts.set_instance_transform(used, Transform3D(Basis.from_scale(part[1] * wide), middle))
			_parts.set_instance_color(used, part[2])
			used += 1
	_parts.visible_instance_count = used


## Boxes that make up one tile: [offset, size, colour].
func _shape(letter: String) -> Array:
	var top := Vector3(0, -TILE.y / 2.0, 0)
	var dark := Color(0.1, 0.1, 0.1)
	match letter:
		"w":
			var parts := []
			for x in [-0.25, 0.25]:
				for z in [-0.25, 0.25]:
					parts.append([Vector3(x, -0.06, z), Vector3(0.36, 0.12, 0.36), Color(0.5, 0.5, 0.5)])
			return parts
		"O":
			var rim := []
			for side in [-0.52, 0.52]:
				rim.append([Vector3(side * 1.21, 0.0, 0), Vector3(0.14, 0.06, 1.4), Color.BLACK])
				rim.append([Vector3(side * 0.94, -0.18, 0), Vector3(0.06, 0.34, 1.0), Color.BLACK])
				rim.append([Vector3(0, 0.0, side * 1.21), Vector3(1.4, 0.06, 0.14), Color.BLACK])
				rim.append([Vector3(0, -0.18, side * 0.94), Vector3(1.0, 0.34, 0.06), Color.BLACK])
				rim.append([Vector3(side, 0.03, 0), Vector3(0.12, 0.08, 1.16), Ui.ACCENT])
				rim.append([Vector3(0, 0.03, side), Vector3(1.16, 0.08, 0.12), Ui.ACCENT])
			return rim
		"a", "b":
			var down: float = _raised[0 if letter == "a" else 1]
			var parts := [[top, TILE, Color.WHITE]]
			for mark in _marks(letter):
				parts.append([Vector3(mark.x, 0.06 - down * 0.06, 0), Vector3(mark.y, 0.12, 0.56), dark])
			return parts
		"A", "B":
			var up: float = _raised[0 if letter == "A" else 1]
			if up > 0.0:
				var full := TILE * Vector3(lerpf(0.5, 1.0, up), 1, lerpf(0.5, 1.0, up))
				return [[top + Vector3.DOWN * (1.0 - up), full, Color.WHITE]]
			var parts := []
			for mark in _marks(letter.to_lower()):
				parts.append([Vector3(mark.x, -0.2, 0), Vector3(mark.y, 0.06, 0.56), Color(0.55, 0.55, 0.55)])
			return parts
	return [[top, TILE, Color.WHITE]]


## Pad a and its tiles show one square, pad b and its tiles two bars. Each mark
## is its place across the tile and its width.
func _marks(letter: String) -> Array:
	return [Vector2(0, 0.56)] if letter == "a" else [Vector2(-0.19, 0.2), Vector2(0.19, 0.2)]


## Fits the board between the score and the hint.
func _fit_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	var room := hud.area()
	var box := Rect2()
	for i in 8:
		var corner := Vector3(
			-0.5 if i & 1 else size.x - 0.5,
			-0.3 if i & 2 else 1.2,
			-0.5 if i & 4 else size.y - 0.5
		) * _camera.basis
		var flat := Vector2(corner.x, corner.y)
		box = Rect2(flat, Vector2.ZERO) if i == 0 else box.expand(flat)
	# One tile is never wider than about 120 px, so small boards stay calm.
	var unit := maxf(maxf(box.size.x / room.size.x, box.size.y / room.size.y), 1.0 / 120.0)
	var off := (room.get_center() - view / 2.0) * unit
	var middle := box.get_center() + Vector2(-off.x, off.y)
	var place: Vector3 = _camera.basis * Vector3(middle.x, middle.y, 40.0)
	if not is_equal_approx(_camera.size, view.x * unit) or not place.is_equal_approx(_camera.position):  # a still picture is not drawn again
		_camera.size = view.x * unit
		_camera.position = place
