extends Node3D
## Low Pass: fly a dart over ridges, between towers and through gates. The lower
## you fly, the faster the score climbs. The ground itself is safe to skim.
##
## x is sideways, y is height, and a row's `depth` is how far ahead it is.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")

const HALF := 6.0  # half the width of the valley
const FLOOR := 0.4
const CEILING := 7.0
const ACROSS := 9.0  # units per second at full tilt
const CLIMB := 8.0
const BODY := Vector2(0.24, 0.1)  # half the dart when hitting; it is drawn larger
const THICK := 1.4
const ROWS := 7
const PARTS := 6
const SIGHT := 80.0
const STEP := 4.0
## Below each height the score climbs 5, 4, 3 and 2 times as fast.
const BANDS := [1.2, 2.2, 3.4, 4.8]
const LOW := 3  # passing a ridge at this rate or better builds a streak
const UNDER := 20  # points for flying through a gate

enum Kind { RIDGE, TOWERS, GATE }

var rng := RandomNumberGenerator.new()
var at := Vector2(0, 3)
var passed := 0
var points := 0.0
var times := 0
var over := false
var _low := 0  # ridges passed low in a row
## Nearest first: {kind, depth, boxes: Array[Rect2], low, high, done, node, parts, paint}
## `low` and `high` are safe places to cross the row.
var rows: Array[Dictionary] = []
var hud := Hud.new()

var _made := 0
var _run := 0.0
var _shown := -1
var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var _bonus := Ui.label("", 34)
var _camera := Camera3D.new()
var _dart := MeshInstance3D.new()
var _ground := MeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _line: MeshInstance3D
var _clear := MeshInstance3D.new()
var _blocked := Node3D.new()


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "low_pass", "LOW PASS", "FLY LOW FOR MORE POINTS")
	_bonus.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bonus.offset_top = 150
	_bonus.offset_bottom = 192
	hud.message.get_parent().add_child(_bonus)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 58.0
	_camera.rotation_degrees.x = -9.0
	add_child(_camera)
	var block := _block_mesh()
	for i in ROWS:
		var node := Node3D.new()
		var paint := _paint()
		var parts: Array[MeshInstance3D] = []
		for k in PARTS:
			var part := MeshInstance3D.new()
			part.mesh = block
			part.material_override = paint
			node.add_child(part)
			parts.append(part)
		add_child(node)
		rows.append({"node": node, "paint": paint, "parts": parts})
	_ground.mesh = _ground_mesh()
	_ground.material_override = _paint()
	add_child(_ground)
	_dart.mesh = _dart_mesh()
	_dart.material_override = _paint()
	# The same shape in black, larger and just beyond it, is its edge.
	var behind := MeshInstance3D.new()
	behind.mesh = _dart.mesh
	behind.material_override = Ui.paint(Color.BLACK)
	behind.scale = Vector3(1.25, 1.35, 1.1)
	behind.position = Vector3(0, -0.03, -0.35)
	_dart.add_child(behind)
	add_child(_dart)
	var orange := Ui.paint(Ui.ACCENT)
	_shadow.mesh = TorusMesh.new()
	_shadow.mesh.inner_radius = 0.26
	_shadow.mesh.outer_radius = 0.36
	_shadow.mesh.ring_segments = 4
	_shadow.mesh.rings = 20
	_shadow.material_override = orange
	add_child(_shadow)
	_line = Ui.block(Vector3(0.05, 1, 0.05), orange)
	add_child(_line)
	# Ahead of the dart: a ring where it will cross the next row, or a cross if
	# something is in the way.
	_clear.mesh = TorusMesh.new()
	_clear.mesh.inner_radius = 0.4
	_clear.mesh.outer_radius = 0.52
	_clear.mesh.ring_segments = 4
	_clear.mesh.rings = 24
	_clear.material_override = orange
	_clear.rotation.x = PI / 2.0
	var rim := TorusMesh.new()
	rim.inner_radius = 0.32
	rim.outer_radius = 0.6
	rim.ring_segments = 4
	rim.rings = 24
	_edge(_clear, rim, 1.0)
	add_child(_clear)
	for turn in [PI / 4.0, -PI / 4.0]:
		var bar := Ui.block(Vector3(1.3, 0.2, 0.05), orange)
		bar.rotation.z = turn
		_blocked.add_child(bar)
		var edge := Ui.block(Vector3(1.46, 0.36, 0.03), Ui.paint(Color.BLACK))
		edge.rotation.z = turn
		edge.position.z = -0.03
		_blocked.add_child(edge)
	add_child(_blocked)
	restart()


func restart() -> void:
	at = Vector2(0, 3)
	passed = 0
	points = 0.0
	times = 0
	over = false
	_made = 0
	_run = 0.0
	_shown = -1
	_smooth = Vector2.ZERO
	_tilt.calibrate()
	var depth := 34.0
	for row in rows:
		_place(row, depth)
		depth += _spacing()
	hud.score(0)
	_low = 0
	refresh()


static func speed_at(number: int) -> float:
	return 38.0 - 25.0 * exp(-number / 50.0)


## The time between rows shrinks too, but always leaves room to react.
func _spacing() -> float:
	return speed_at(_made) * (0.72 + 1.18 * exp(-_made / 32.0))


func _place(row: Dictionary, depth: float) -> void:
	row.depth = depth
	row.done = false
	var hard := 1.0 - exp(-_made / 30.0)
	var boxes: Array[Rect2] = []
	var roll := rng.randf()
	row.kind = Kind.RIDGE
	if _made >= 3 and roll < 0.36:
		row.kind = Kind.TOWERS
	elif _made >= 6 and roll < 0.66:
		row.kind = Kind.GATE
	match row.kind:
		Kind.RIDGE:
			var saddle := rng.randi_range(0, PARTS - 2)
			var low := lerpf(0.8, 2.3, hard)
			var tall := lerpf(1.9, 5.0, hard)
			for i in PARTS:
				var high := tall * rng.randf_range(0.75, 1.0)
				if i == saddle or i == saddle + 1:
					high = low
				boxes.append(Rect2(-HALF + i * 2.0, 0, 2.0, high))
			row.low = Vector2(-HALF + saddle * 2.0 + 2.0, low + 0.7)
			row.high = Vector2(INF, 6.0)
		Kind.TOWERS:
			# Two or three towers with a wide opening between each pair.
			var wide := lerpf(1.5, 2.1, hard)
			var first := rng.randf_range(-HALF, -HALF + 1.6)
			var pitch := wide + lerpf(3.6, 2.6, hard)
			var left := first
			while left < HALF - 0.4:
				boxes.append(Rect2(left, 0, minf(wide, HALF - left), 9.5 + rng.randf() * 2.0))
				left += pitch
			var middle := first + wide + (pitch - wide) / 2.0
			row.low = Vector2(middle + pitch * (rng.randi() % 2 if middle + pitch < HALF - 1.0 else 0), 1.0)
			row.high = Vector2(row.low.x, 5.5)
		Kind.GATE:
			var hole := lerpf(3.8, 2.4, hard)
			var high := lerpf(2.6, 1.8, hard)
			var top := lerpf(4.0, 5.0, hard)
			var middle := rng.randf_range(-HALF + hole, HALF - hole)
			boxes.append(Rect2(-HALF, 0, middle - hole / 2.0 + HALF, top))
			boxes.append(Rect2(middle + hole / 2.0, 0, HALF - middle - hole / 2.0, top))
			boxes.append(Rect2(middle - hole / 2.0, high, hole, top - high))
			row.low = Vector2(middle, high / 2.0)
			row.high = Vector2(INF, 6.0)
	row.boxes = boxes
	for i in PARTS:
		var part: MeshInstance3D = row.parts[i]
		part.visible = i < boxes.size()
		if part.visible:
			var box := boxes[i]
			part.position = Vector3(box.get_center().x, box.position.y, 0)
			part.scale = Vector3(box.size.x, box.size.y, THICK)
	_made += 1


func blocked(row: Dictionary, place: Vector2) -> bool:
	var body := Rect2(place - BODY, BODY * 2.0)
	for box in row.boxes:
		if box.intersects(body):
			return true
	return false


static func times_at(height: float) -> int:
	for i in BANDS.size():
		if height < BANDS[i]:
			return BANDS.size() + 1 - i
	return 1


## `steer` is x to the right and y down, like the tilt.
func advance(delta: float, steer: Vector2) -> void:
	if over:
		return
	var by := steer.clampf(-1, 1) * Vector2(ACROSS, -CLIMB)
	at += by * delta
	at.x = clampf(at.x, -HALF + 0.4, HALF - 0.4)
	at.y = clampf(at.y, FLOOR, CEILING)
	var ahead := speed_at(passed) * delta
	_run += ahead
	var now := times_at(at.y)
	if now != times:
		if now > times and times > 0:
			hud.play("tick", 0.8 + now * 0.15)
		times = now
	points += ahead * times * 0.1
	for row in rows:
		row.depth -= ahead
	var row := rows[0]
	if absf(row.depth) < THICK * 0.35 and blocked(row, at):
		over = true
		hud.shake(16)
		hud.play("hit")
		hud.burst(_camera.unproject_position(Vector3(at.x, at.y, 0)), Color.WHITE, 24)
		hud.finish(score())
		return
	if row.depth < -THICK * 0.5:
		_pass(row)
		rows.pop_front()
		_place(row, rows[-1].depth + _spacing())
		rows.append(row)


func _pass(row: Dictionary) -> void:
	passed += 1
	if row.kind == Kind.GATE and at.y < row.boxes[2].position.y:
		points += UNDER
		hud.play("great")
		hud.show_hint("THROUGH THE GATE  +%d" % UNDER, 1.5)
		hud.burst(_camera.unproject_position(Vector3(at.x, at.y, 0)))
		hud.buzz()
	elif times >= LOW:
		_low += 1
		var worth := mini(_low, 6) * 2
		points += worth
		hud.play("good", 1.0 + minf(_low, 12) * 0.08)
		hud.show_hint("LOW x%d  +%d" % [_low, worth], 1.5)
	else:
		_low = 0
		hud.play("whoosh", 0.8 + times * 0.12)


func score() -> int:
	return int(points)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value - _smooth) * minf(1.0, dt * 14.0)
	advance(dt, _smooth)
	refresh()


func refresh() -> void:
	if score() != _shown:
		_shown = score()
		hud.message.text = str(_shown)
	_bonus.text = "Points x%d" % maxi(times, 1)
	_camera.position = Vector3(at.x * 0.8, at.y * 0.62 + 3.3, 7.6)
	_dart.position = Vector3(at.x, at.y, 0)
	_dart.rotation = Vector3(-_smooth.y * 0.35, -_smooth.x * 0.25, -_smooth.x * 0.7)
	_shadow.position = Vector3(at.x, 0.03, 0)
	_line.position = Vector3(at.x, at.y / 2.0, 0)
	_line.scale.y = maxf(at.y - 0.1, 0.05)
	_ground.position.z = fmod(_run, STEP)
	for row in rows:
		row.node.position.z = -row.depth
		var light := _fade(1.0 - row.depth / SIGHT, 0.6)
		if row == rows[0]:
			light = maxf(light, 0.8)
		row.node.visible = light > 0.01
		row.paint.albedo_color = Color(light, light, light)
	var next := rows[0] if rows[0].depth > 1.5 else rows[1]
	var spot := Vector3(at.x, at.y, -next.depth + THICK / 2.0 + 0.1)
	var stop := blocked(next, at)
	_clear.visible = not stop and next.depth < 45.0
	_blocked.visible = stop and next.depth < 45.0
	_clear.position = spot
	_blocked.position = spot


## Bright up close and never darker than Ui.DIM, except while coming into sight.
static func _fade(near: float, least: float) -> float:
	near = clampf(near, 0.0, 1.0)
	return lerpf(least, 1.0, near * near) * minf(1.0, near * 7.0)


## A black copy, slightly larger and seen only from inside: an edge that keeps
## the accent apart from white.
static func _edge(of: MeshInstance3D, mesh: Mesh, size: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.scale = Vector3.ONE * size
	var black := Ui.paint(Color.BLACK)
	black.cull_mode = BaseMaterial3D.CULL_FRONT
	node.material_override = black
	of.add_child(node)


static func _paint() -> StandardMaterial3D:
	var paint := Ui.paint(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	return paint


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, top: Color, foot: Color) -> void:
	for corner in [[a, top], [b, top], [c, foot], [a, top], [c, foot], [d, foot]]:
		tool.set_color(corner[1])
		tool.add_vertex(corner[0])


## A unit box standing on the ground; every face has its own grey.
static func _block_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := [Vector3(-0.5, 1, 0.5), Vector3(0.5, 1, 0.5), Vector3(0.5, 1, -0.5), Vector3(-0.5, 1, -0.5)]
	var down := Vector3.DOWN
	_quad(tool, p[3], p[2], p[1], p[0], Color.WHITE, Color.WHITE)
	_quad(tool, p[0], p[1], p[1] + down, p[0] + down, Color(0.75, 0.75, 0.75), Color(0.58, 0.58, 0.58))
	_quad(tool, p[1], p[2], p[2] + down, p[1] + down, Color(0.5, 0.5, 0.5), Color(0.42, 0.42, 0.42))
	_quad(tool, p[3], p[0], p[0] + down, p[3] + down, Color(0.55, 0.55, 0.55), Color(0.46, 0.46, 0.46))
	_quad(tool, p[0] + down, p[1] + down, p[2] + down, p[3] + down, Color(0.4, 0.4, 0.4), Color(0.4, 0.4, 0.4))
	return tool.commit()


## Lines across the valley, which slide by one step and start again.
static func _ground_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 22:
		var z := -i * STEP
		var light := 0.3 * pow(1.0 - i / 22.0, 1.4)
		var far := 0.3 * pow(1.0 - (i + 1) / 22.0, 1.4)
		var a := Color(light, light, light)
		_quad(tool, Vector3(-HALF, 0, z - 0.1), Vector3(HALF, 0, z - 0.1), Vector3(HALF, 0, z), Vector3(-HALF, 0, z), a, a)
		for x in [-HALF, HALF]:
			var b := Color(far, far, far)
			_quad(tool, Vector3(x - 0.06, 0, z - STEP), Vector3(x + 0.06, 0, z - STEP), Vector3(x + 0.06, 0, z), Vector3(x - 0.06, 0, z), b, a)
	return tool.commit()


static func _dart_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0, 0, -0.95)
	var keel := Vector3(0, -0.22, 0.5)
	for side in [-1.0, 1.0]:
		var tip := Vector3(side * 0.62, 0.14, 0.55)
		var root := Vector3(side * 0.09, 0.05, 0.5)
		var top := Ui.ACCENT.lightened(0.2) if side < 0 else Ui.ACCENT
		for face in [[nose, tip, root, top], [nose, root, keel, Ui.ACCENT.darkened(0.45)], [tip, root, nose, top]]:
			for k in 3:
				tool.set_color(face[3])
				tool.add_vertex(face[k])
			for k in [0, 2, 1]:
				tool.set_color(face[3])
				tool.add_vertex(face[k])
	return tool.commit()
