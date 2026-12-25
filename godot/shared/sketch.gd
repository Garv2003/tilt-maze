extends Node2D
## A sheet to draw on with a finger or the mouse. Lines are kept as points in
## sheet units (the sheet is 600 wide), so a drawing can be shown at any size.
## Everything already drawn sits in one mesh, and only the last few points of the
## moving line are drawn anew, so a full sheet costs two draw calls.
##
## Set `enabled` to let people draw. Read `strokes`; call undo(), clear(),
## load_strokes(), replay() and place(). picture() makes a mesh for galleries.

signal began
signal ended  ## a line is finished, by lifting the finger or running dry

const Ui := preload("res://shared/ui.gd")
const Shapes := preload("res://shared/shapes.gd")

const STEP := 6.0  # least distance between two points
const CHUNK := 40  # points drawn anew before they join the mesh
const MOST := 5000  # points on a sheet, against endless scribbling
const SHORTEST := 30.0  # a line below this is a slip when `real_lines` is on

var paper := Vector2(600, 600)
var thick := 11.0
var ink := Color.WHITE
var framed := true
var enabled := false
var most_strokes := 0  # 0 for any number
var longest := 0.0  # sheet units of ink per line, 0 for no limit
var real_lines := false  # dots and slips do not count as lines
var strokes: Array[PackedVector2Array] = []
var replaying := false

var _wet := Wet.new()
var _marks: Array[Vector2i] = []  # size of the mesh before each line, for undo
var _finger := -2
var _tail := 0  # first point of the moving line not in the mesh yet
var _length := 0.0
var _points := 0
var _script: Array[PackedVector2Array] = []
var _line := 0  # the line being replayed
var _rate := 0.0
var _due := 0.0


## Lines as triangles with a soft edge, collected into one mesh.
class Wet extends RefCounted:
	const SOFT := 1.3
	const SIDES := 12
	var mesh := ArrayMesh.new()
	var spots := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()

	func add(line: PackedVector2Array, thick: float, ink: Color) -> void:
		var half := thick / 2.0
		var clear := Color(ink, 0.0)
		var count := line.size()
		if count == 0:
			return
		_dot(line[0], half, ink, clear)
		if count == 1:
			return
		_dot(line[count - 1], half, ink, clear)
		var base := spots.size()
		for i in count:
			var before := (line[i] - line[i - 1]).normalized() if i > 0 else Vector2.ZERO
			var after := (line[i + 1] - line[i]).normalized() if i < count - 1 else Vector2.ZERO
			var way := (before + after).normalized()
			if way == Vector2.ZERO:
				way = before
			var side := way.orthogonal()
			for off in [half + SOFT, half, -half, -half - SOFT]:
				spots.append(line[i] + side * off)
			colors.append(clear)
			colors.append(ink)
			colors.append(ink)
			colors.append(clear)
			if i > 0 and i < count - 1 and before.dot(after) < 0.8:
				_dot_later.append(line[i])
			if i > 0:
				for strip in 3:
					var a := base + (i - 1) * 4 + strip
					for corner in [a, a + 1, a + 4, a + 1, a + 5, a + 4]:
						order.append(corner)
		for at in _dot_later:
			_dot(at, half, ink, clear)
		_dot_later.clear()

	var _dot_later := PackedVector2Array()

	func _dot(at: Vector2, half: float, ink: Color, clear: Color) -> void:
		var base := spots.size()
		spots.append(at)
		colors.append(ink)
		for i in SIDES:
			var way := Vector2.from_angle(TAU * i / SIDES)
			spots.append(at + way * half)
			colors.append(ink)
			spots.append(at + way * (half + SOFT))
			colors.append(clear)
		for i in SIDES:
			var a := base + 1 + i * 2
			var b := base + 1 + (i + 1) % SIDES * 2
			for corner in [base, a, b, a, a + 1, b, a + 1, b + 1, b]:
				order.append(corner)

	func size() -> Vector2i:
		return Vector2i(spots.size(), order.size())

	func cut(to: Vector2i) -> void:
		spots.resize(to.x)
		colors.resize(to.x)
		order.resize(to.y)

	func dry() -> void:
		mesh.clear_surfaces()
		if order.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = spots
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = order
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _ready() -> void:
	Shapes.prepare(self)


## A finished drawing as one mesh, in sheet units: draw_mesh(it, null, transform).
static func picture(lines: Array[PackedVector2Array], wide := 11.0, color := Color.WHITE) -> ArrayMesh:
	var wet := Wet.new()
	for line in lines:
		wet.add(line, wide, color)
	wet.dry()
	return wet.mesh


## Puts the sheet in the middle of this box, as large as fits.
func place(box: Rect2) -> void:
	var by := minf(box.size.x / paper.x, box.size.y / paper.y)
	scale = Vector2(by, by)
	position = box.get_center() - paper * by / 2.0


## The sheet on the screen.
func sheet() -> Rect2:
	return Rect2(position, paper * scale.x)


func clear() -> void:
	strokes = []
	_marks.clear()
	_wet.cut(Vector2i.ZERO)
	_wet.dry()
	_finger = -2
	_points = 0
	replaying = false
	queue_redraw()


func load_strokes(lines: Array[PackedVector2Array]) -> void:
	clear()
	for line in lines:
		_start()
		for at in line:
			_add(at)
		_stop()
	_wet.dry()


func undo() -> void:
	if strokes.is_empty() or drawing():
		return
	_points -= strokes.pop_back().size()
	_wet.cut(_marks.pop_back())
	_wet.dry()
	queue_redraw()


func drawing() -> bool:
	return _finger != -2


## Draws the strokes again from nothing in this many seconds.
func replay(lines: Array[PackedVector2Array], seconds: float) -> void:
	clear()
	_script = lines.duplicate()
	var total := 0
	for line in lines:
		total += line.size()
	replaying = total > 0
	_rate = total / seconds
	_due = 0.0
	_line = 0


func advance(delta: float) -> void:
	if not replaying:
		return
	_due += _rate * delta
	while _due >= 1.0 and replaying:
		_due -= 1.0
		if strokes.size() <= _line:
			_start()
		_add(_script[_line][strokes[_line].size()])
		if strokes[_line].size() == _script[_line].size():
			_stop()
			_line += 1
			replaying = _line < _script.size()
	_wet.dry()
	queue_redraw()


func _start() -> void:
	_marks.append(_wet.size())
	strokes.append(PackedVector2Array())
	_tail = 0
	_length = 0.0


func _add(at: Vector2) -> void:
	var line := strokes[-1]
	if not line.is_empty():
		_length += line[-1].distance_to(at)
	line.append(at)
	strokes[-1] = line
	_points += 1
	if line.size() - _tail >= CHUNK:
		_wet.add(line.slice(_tail), thick, ink)
		_tail = line.size() - 1


func _stop() -> void:
	_wet.add(strokes[-1].slice(_tail), thick, ink)
	_tail = strokes[-1].size()


## A finger or a test puts the pen down, moves it and lifts it, in sheet units.
func pen_down(at: Vector2, finger := 0) -> void:
	if not enabled or drawing() or _points >= MOST or (most_strokes > 0 and strokes.size() >= most_strokes):
		return
	_finger = finger
	_start()
	_add(at.clamp(Vector2.ZERO, paper))
	queue_redraw()
	began.emit()


func pen_move(to: Vector2) -> void:
	if not drawing():
		return
	to = to.clamp(Vector2.ZERO, paper)
	var from: Vector2 = strokes[-1][-1]
	if from.distance_to(to) < STEP:
		return
	if longest > 0.0 and _length + from.distance_to(to) >= longest:
		_add(from.move_toward(to, longest - _length))
		pen_up()
		return
	var baked := _tail
	_add(to)
	if _tail != baked:
		_wet.dry()
	queue_redraw()
	if _points >= MOST:
		pen_up()


func pen_up() -> void:
	if not drawing():
		return
	_finger = -2
	_stop()
	_wet.dry()
	queue_redraw()
	if real_lines and _length < SHORTEST:
		undo()
		return
	ended.emit()


## Stops people drawing, and keeps a line that is still being drawn.
func close() -> void:
	pen_up()
	enabled = false


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var at := to_local(event.position)
			if Rect2(Vector2.ZERO, paper).grow(24.0).has_point(at):
				pen_down(at, event.index)
		elif event.index == _finger:
			pen_up()
	elif event is InputEventScreenDrag and event.index == _finger:
		pen_move(to_local(event.position))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		pen_up()


func _draw() -> void:
	if framed:
		draw_rect(Rect2(Vector2.ZERO, paper), Ui.DIM, false, 4.0)
	if _wet.mesh.get_surface_count() > 0:
		draw_mesh(_wet.mesh, null)
	if strokes.is_empty() or _tail >= strokes[-1].size():
		return
	var tail := strokes[-1].slice(_tail)
	if tail.size() > 1:
		draw_polyline(tail, ink, thick, true)
	Shapes.disc(self, tail[0], thick / 2.0, ink)
	Shapes.disc(self, tail[-1], thick / 2.0, ink)
