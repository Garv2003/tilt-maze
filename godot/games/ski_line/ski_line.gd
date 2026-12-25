extends Node3D
## Ski Line: downhill through the gates. Turning hard costs speed. Passing under
## the flag, right beside a pole, gives speed, and a gate is worth your speed.
##
## x is across the slope, `at` is how far down the slope the skier is.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")

const GATES := 5
const TREES := 72
const TREES_PER_GATE := 14
const FLECKS := 90
const MARKS := 40
const SIGHT := 85.0
const EDGE := 11.0  # gates stay this close to the middle
const MOST_TURN := 0.85  # radians from straight down
const FLAG := 1.0  # width of the fast lane beside each pole
const TRUNK := 0.5
const MISSES := 3
const STEP := 5.0  # between the lines across the slope

var rng := RandomNumberGenerator.new()
var x := 0.0
var at := 0.0
var turn := 0.0
var speed := 0.0
var passed := 0
var score := 0
var missed := 0
var chain := 0
var over := false
## Nearest first: {x, at, half, left, right, line, paint}
var gates: Array[Dictionary] = []
var trees: Array[Vector2] = []  # x and at
var hud := Hud.new()

var _from := Vector2.ZERO  # the gate behind the skier
var _made := 0
var _next_tree := 0
var _next_mark := 0
var _marked := 0.0
var _tilt := Tilt.new()
var _smooth := 0.0
var _lost := Ui.label("", 28)
var _camera := Camera3D.new()
var _slope := Node3D.new()
var _steps := MeshInstance3D.new()
var _skier := MeshInstance3D.new()
var _tree_mesh := MultiMesh.new()
var _fleck_mesh := MultiMesh.new()
var _mark_mesh := MultiMesh.new()
var _flecks: Array[Vector2] = []
var _shown_speed := -1


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "ski_line", "SKI LINE", "SKI THROUGH THE GATES")
	_lost.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_lost.offset_top = 152
	_lost.offset_bottom = 188
	hud.message.get_parent().add_child(_lost)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 56.0
	_camera.rotation_degrees.x = -27.0
	add_child(_camera)
	add_child(_slope)
	_steps.mesh = _steps_mesh()
	_steps.material_override = _paint()
	add_child(_steps)
	_many(_fleck_mesh, _flat_mesh(0.09, 0.9, 0.0), FLECKS)
	_many(_mark_mesh, _flat_mesh(0.1, 0.8, 0.2), MARKS)
	_many(_tree_mesh, _pine_mesh(), TREES)
	trees.resize(TREES)
	_flecks.resize(FLECKS)
	for i in GATES:
		var paint := _paint()
		var gate := {"paint": paint}
		for side in ["left", "right"]:
			var node := MeshInstance3D.new()
			node.mesh = _pole_mesh(1.0 if side == "left" else -1.0)
			node.material_override = paint
			_slope.add_child(node)
			gate[side] = node
		gates.append(gate)
	_skier.mesh = _skier_mesh()
	_skier.material_override = _paint()
	add_child(_skier)
	restart()


func restart() -> void:
	x = 0.0
	at = 0.0
	turn = 0.0
	speed = 13.0
	passed = 0
	score = 0
	missed = 0
	chain = 0
	over = false
	_made = 0
	_from = Vector2.ZERO
	_smooth = 0.0
	_marked = 0.0
	_shown_speed = -1
	_tilt.calibrate()
	trees.fill(Vector2(0, -1000))
	for i in TREES:
		_tree_mesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0, 0, 1000)))
	for i in MARKS:
		_mark_mesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0, 0, 1000)))
	for i in FLECKS:
		_place_fleck(i, rng.randf_range(-12.0, SIGHT))
	var before := Vector2.ZERO
	for gate in gates:
		_place(gate, before)
		before = Vector2(gate.x, gate.at)
	_lost.text = ""
	hud.score(0)
	refresh()


static func top_at(number: int) -> float:
	return 38.0 - 23.0 * exp(-number / 45.0)


static func half_at(number: int) -> float:
	return 1.4 + 1.3 * exp(-number / 25.0)


## Sideways distance between gates, as a share of the distance down the slope.
static func swing_at(number: int) -> float:
	return minf(0.12 + number * 0.011, 0.46)


## The clear line through the gates: smooth, straight down at every gate.
static func line_between(a: Vector2, b: Vector2, down: float) -> float:
	return lerpf(a.x, b.x, smoothstep(a.y, b.y, down))


func _place(gate: Dictionary, before: Vector2) -> void:
	var drop := minf(25.0 + _made * 0.18, 38.0)
	var most := drop * swing_at(_made)
	var by := rng.randf_range(0.45, 1.0) * most * (1.0 if _made % 2 == 0 else -1.0)
	if rng.randf() < 0.25:
		by = -by
	if absf(before.x + by) > EDGE:
		by = -by
	gate.x = before.x + by
	gate.at = before.y + drop
	gate.half = half_at(_made)
	gate.left.position = Vector3(gate.x - gate.half, 0, -gate.at)
	gate.right.position = Vector3(gate.x + gate.half, 0, -gate.at)
	# Trees never stand on the line between two gates or in the fast lanes.
	var clear: float = gate.half + maxf(2.4 - _made * 0.02, 1.4)
	var here := Vector2(gate.x, gate.at)
	for i in TREES_PER_GATE:
		var spot := Vector2(0, before.y + (i + rng.randf_range(0.1, 0.9)) * drop / TREES_PER_GATE)
		var middle := line_between(before, here, spot.y)
		var side := 1.0 if i % 2 == 0 else -1.0
		spot.x = middle + side * (clear + rng.randf() * rng.randf() * 13.0)
		trees[_next_tree] = spot
		var size := rng.randf_range(0.85, 1.35)
		_tree_mesh.set_instance_transform(_next_tree, Transform3D(
			Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, size, 1.0)), Vector3(spot.x, 0, -spot.y)))
		_next_tree = (_next_tree + 1) % TREES
	_made += 1


func advance(delta: float, steer: float) -> void:
	if over:
		return
	turn += (clampf(steer, -1, 1) * MOST_TURN - turn) * minf(1.0, delta * 8.0)
	var top := top_at(passed)
	speed += (top - speed) * delta * (0.7 if speed < top else 0.3)
	speed = maxf(speed - speed * turn * turn * 0.55 * delta, 9.0)
	x += sin(turn) * speed * delta
	at += cos(turn) * speed * delta
	for tree in trees:
		if absf(tree.y - at) < TRUNK and Vector2(x, at).distance_squared_to(tree) < TRUNK * TRUNK:
			_end("TREE")
			return
	if at >= gates[0].at:
		_pass(gates[0])
		if over:
			return
		var gate: Dictionary = gates.pop_front()
		_from = Vector2(gate.x, gate.at)
		_place(gate, Vector2(gates[-1].x, gates[-1].at))
		gates.append(gate)


func _pass(gate: Dictionary) -> void:
	var room: float = gate.half - absf(x - gate.x)
	if room < -0.35:  # brushing a pole still counts
		missed += 1
		chain = 0
		speed *= 0.8
		_lost.text = "Missed %d of %d" % [missed, MISSES]
		hud.play("bad")
		hud.shake(8)
		if missed >= MISSES:
			_end("3 GATES MISSED")
		return
	passed += 1
	var point := _camera.unproject_position(Vector3(x, 1.0, 0.0))
	if room < FLAG:
		chain += 1
		speed = minf(speed + 3.5, top_at(passed) * 1.45)
		hud.play("good", 1.0 + minf(chain * 0.08, 0.8))
		hud.burst(point)
		hud.buzz()
	else:
		chain = 0
		hud.play("tick", 1.0)
		hud.burst(point, Color.WHITE, 4)
	# Worth a tenth of the speed shown, twice that in the fast lane.
	var worth := roundi(kmh() / 10.0) * (2 if chain > 0 else 1)
	score += worth
	hud.score(score)
	hud.show_hint(("FAST LANE  +%d" if chain > 0 else "+%d") % worth, 1.2)


func kmh() -> int:
	return roundi(speed * 3.6)


func _end(why: String) -> void:
	over = true
	hud.shake(16)
	hud.play("hit")
	hud.burst(_camera.unproject_position(Vector3(x, 1.0, 0.0)), Color.WHITE, 24)
	hud.finish(score, why)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value.x - _smooth) * minf(1.0, dt * 14.0)
	advance(dt, _smooth)
	refresh()


func refresh() -> void:
	_slope.position.z = at
	_steps.position = Vector3(x, 0, fmod(at, STEP))
	_skier.position.x = x
	_skier.rotation = Vector3(0, -turn, -turn * 0.55)
	_camera.position = Vector3(x * 0.88 + gates[0].x * 0.12, 7.6, 9.6)
	if kmh() != _shown_speed:
		_shown_speed = kmh()
		hud.title.text = "%d km/h" % _shown_speed
	for i in gates.size():
		var light := maxf(_light(gates[i].at), 0.85 if i == 0 else 0.5 if i == 1 else 0.0)
		gates[i].paint.albedo_color = Color(light, light, light)
	for i in TREES:
		# A tree that has been passed would only hide the skier.
		var light := _light(trees[i].y) * clampf(1.0 + (trees[i].y - at - 1.0) / 5.0, 0.5, 1.0)
		_tree_mesh.set_instance_color(i, Color(light, light, light))
	for i in FLECKS:
		if _flecks[i].y < at - 12.0:
			_place_fleck(i, at + SIGHT)
		var light := _light(_flecks[i].y) * 0.4
		_fleck_mesh.set_instance_color(i, Color(light, light, light))
	if at - _marked > 0.8:
		_marked = at
		_mark_mesh.set_instance_transform(_next_mark, Transform3D(Basis(Vector3.UP, -turn), Vector3(x, 0.01, -at)))
		_next_mark = (_next_mark + 1) % MARKS


func _light(down: float) -> float:
	return _fade(1.0 - (down - at) / SIGHT, 0.5)


## Bright up close and never darker than Ui.DIM, except while coming into sight.
static func _fade(near: float, least: float) -> float:
	near = clampf(near, 0.0, 1.0)
	return lerpf(least, 1.0, near * near) * minf(1.0, near * 7.0)


func _place_fleck(i: int, down: float) -> void:
	_flecks[i] = Vector2(x + rng.randf_range(-24, 24), down)
	_fleck_mesh.set_instance_transform(i, Transform3D(Basis(), Vector3(_flecks[i].x, 0, -down)))


static func _paint() -> StandardMaterial3D:
	var paint := Ui.paint(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	return paint


func _many(many: MultiMesh, mesh: Mesh, count: int) -> void:
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = count
	var grey := Color(0.34, 0.34, 0.34)
	for i in count:
		many.set_instance_color(i, grey)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = _paint()
	# Its own bounds are only worked out now and then, and these always show.
	node.custom_aabb = AABB(Vector3(-1e6, -10, -1e6), Vector3(2e6, 20, 2e6))
	_slope.add_child(node)


## Light is painted into the corners, so nothing needs a real light.
static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var light := clampf(0.62 + normal.dot(Vector3(-0.35, 0.3, 0.2)), 0.5, 1.0)
	for point in [a, b, c]:
		tool.set_color(Color(color.r * light, color.g * light, color.b * light))
		tool.add_vertex(point)


static func _box(tool: SurfaceTool, centre: Vector3, size: Vector3, color: Color) -> void:
	# A black shell seen only from inside keeps the accent apart from white trees.
	if color.s > 0.0:
		_sides(tool, centre, size + Vector3.ONE * 0.12, Color.BLACK, -1.0)
	_sides(tool, centre, size, color, 1.0)


static func _sides(tool: SurfaceTool, centre: Vector3, size: Vector3, color: Color, turned: float) -> void:
	for axis in 3:
		for side in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = side * size[axis] / 2.0
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = size[(axis + 1) % 3] / 2.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = turned * side * size[(axis + 2) % 3] / 2.0
			var mid := centre + out
			_face(tool, mid - u - v, mid - u + v, mid + u + v, color)
			_face(tool, mid - u - v, mid + u + v, mid + u - v, color)


static func _pine_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(tool, Vector3(0, 0.3, 0), Vector3(0.3, 0.6, 0.3), Color(0.6, 0.6, 0.6))
	for tier in 3:
		var low := 0.5 + tier * 0.8
		var wide := 1.05 - tier * 0.25
		for i in 7:
			var a := Vector3.BACK.rotated(Vector3.UP, i * TAU / 7) * wide + Vector3.UP * low
			var b := Vector3.BACK.rotated(Vector3.UP, (i + 1) * TAU / 7) * wide + Vector3.UP * low
			_face(tool, a, Vector3.UP * (low + 1.35), b, Color.WHITE)
	return tool.commit()


## A pole whose flag hangs inwards over the fast lane, to the right if `way` is 1.
static func _pole_mesh(way: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(tool, Vector3(0, 1.3, 0), Vector3(0.2, 2.6, 0.2), Ui.ACCENT.lightened(0.2))
	_box(tool, Vector3(way * FLAG / 2.0, 2.2, 0), Vector3(FLAG, 0.7, 0.06), Ui.ACCENT.lightened(0.1))
	for i in 3:
		_box(tool, Vector3(way * (0.2 + i * 0.33), 0.02, 0), Vector3(0.2, 0.03, 1.6), Ui.ACCENT)
	return tool.commit()


## Lines across the slope. They slide by one step and start again.
static func _steps_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		var z := -i * STEP
		var light := 0.2 * pow(1.0 - i / 20.0, 1.3)
		var wide := Vector3(80, 0, 0)
		var a := Vector3(-40, -0.05, z)
		var b := a + Vector3.BACK * 0.14
		for point in [a, a + wide, b + wide, a, b + wide, b]:
			tool.set_color(Color(light, light, light))
			tool.add_vertex(point)
	return tool.commit()


## Two flat strips on the snow, `apart` from the middle; one if that is 0.
static func _flat_mesh(wide: float, long: float, apart: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in ([-apart, apart] if apart > 0.0 else [0.0]):
		var a := Vector3(side - wide / 2, 0, -long / 2)
		var b := Vector3(side + wide / 2, 0, -long / 2)
		for point in [a, b, b + Vector3.BACK * long, a, b + Vector3.BACK * long, a + Vector3.BACK * long]:
			tool.set_color(Color.WHITE)
			tool.add_vertex(point)
	return tool.commit()


static func _skier_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(side * 0.2, 0.05, -0.15), Vector3(0.16, 0.07, 2.0), Color.WHITE)
		_box(tool, Vector3(side * 0.2, 0.4, 0.0), Vector3(0.2, 0.65, 0.26), Ui.ACCENT.darkened(0.2))
		_box(tool, Vector3(side * 0.48, 1.0, -0.05), Vector3(0.16, 0.55, 0.2), Ui.ACCENT)
		_box(tool, Vector3(side * 0.66, 0.6, 0.35), Vector3(0.05, 0.05, 1.1), Color.WHITE)
	_box(tool, Vector3(0, 1.05, 0.0), Vector3(0.75, 0.75, 0.4), Ui.ACCENT)
	_box(tool, Vector3(0, 1.65, 0.0), Vector3(0.36, 0.36, 0.36), Color.WHITE)
	return tool.commit()
