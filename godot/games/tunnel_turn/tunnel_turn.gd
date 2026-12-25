extends Node3D
## Tunnel Turn: you race along the inside of a tube. Steering turns the tube, so
## you are always at the bottom. Slip through the opening in each wall. Passing
## over an orange edge builds a chain.
##
## Angles go round the tube in radians, 0 at the bottom, growing to the right.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")

const RADIUS := 3.0
const INNER := 1.15  # the walls are rings, so the next wall can be seen
const RIDE := 2.6  # how far from the middle the ship rides
const SHIP := 0.05  # half the ship's angle when hitting; it is drawn wider
const GRAZE := 0.24  # this close to an edge counts as a graze
const MAX_CHAIN := 5
const WALLS := 7
const SIGHT := 62.0
const RIB := 4.0
const RIBS := 14
const WIDEST := 2.0
const NARROWEST := 0.95
const STEP := 0.05

var rng := RandomNumberGenerator.new()
var angle := 0.0
var passed := 0
var score := 0
var chain := 0
var over := false
## Nearest first: {depth, arrive, twist, gap, done, node, paint}
var walls: Array[Dictionary] = []
var hud := Hud.new()

var _made := 0
var _last := 0.0  # where the newest wall's opening will be when reached
var _run := 0.0
var _pulse := 0.0
var _tilt := Tilt.new()
var _smooth := 0.0
var _world := Node3D.new()
var _lining := MeshInstance3D.new()
var _ship := MeshInstance3D.new()
var _ship_paint := Ui.paint(Color.WHITE)
var _camera := Camera3D.new()
var _meshes := {}


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "tunnel_turn", "TUNNEL TURN", "TURN TO THE OPENINGS")
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 64.0
	_camera.position.z = 5.6
	add_child(_camera)
	add_child(_world)
	for i in roundi((WIDEST - NARROWEST) / STEP) + 1:
		_meshes[i] = _wall_mesh(NARROWEST + i * STEP)
	for i in WALLS:
		var node := MeshInstance3D.new()
		var paint := Ui.paint(Color.WHITE)
		paint.vertex_color_use_as_albedo = true
		node.material_override = paint
		_world.add_child(node)
		walls.append({"node": node, "paint": paint})
	_lining.mesh = _lining_mesh()
	var lining := Ui.paint(Color.WHITE)
	lining.vertex_color_use_as_albedo = true
	_lining.material_override = lining
	_world.add_child(_lining)
	_ship.mesh = _ship_mesh()
	_ship_paint.vertex_color_use_as_albedo = true
	_ship.material_override = _ship_paint
	_ship.position.y = -RIDE
	add_child(_ship)
	restart()


func restart() -> void:
	angle = 0.0
	passed = 0
	score = 0
	chain = 0
	over = false
	_made = 0
	_last = 0.0
	_run = 0.0
	_pulse = 0.0
	_smooth = 0.0
	_tilt.calibrate()
	var depth := 20.0
	for wall in walls:
		_place(wall, depth)
		depth += _spacing(_made)
	hud.score(0)
	refresh()


static func speed_at(number: int) -> float:
	return 25.0 - 15.0 * exp(-number / 45.0)


static func turn_at(number: int) -> float:
	return minf(4.2 + number * 0.015, 5.4)


static func gap_at(number: int) -> float:
	return NARROWEST + (WIDEST - NARROWEST) * exp(-number / 32.0)


## Every fourth wall from the 20th on follows close behind the one before.
static func is_double(number: int) -> bool:
	return number >= 20 and number % 4 == 1


static func _spacing(number: int) -> float:
	var full := minf(13.0 + number * 0.06, 17.0)
	return full * 0.5 if is_double(number) else full


## An opening is never further round than the ship can turn in time.
func _place(wall: Dictionary, depth: float) -> void:
	var time := _spacing(_made) / speed_at(_made)
	var reach := minf(turn_at(_made) * time * minf(0.36 + _made * 0.008, 0.62), PI)
	if _made < 4:
		reach = 0.5 + _made * 0.25
	elif is_double(_made):
		reach *= 0.75
	var by := rng.randf_range(0.35, 1.0) * reach * (1.0 if rng.randf() < 0.5 else -1.0)
	_last = wrapf(_last + by, -PI, PI)
	wall.depth = depth
	wall.arrive = _last
	wall.twist = 0.0
	if _made >= 10 and _made % 3 != 0:
		var most := minf(0.02 + _made * 0.0006, 0.05)
		wall.twist = rng.randf_range(0.4, 1.0) * most * (1.0 if rng.randf() < 0.5 else -1.0)
	var step := clampi(roundi((gap_at(_made) - NARROWEST) / STEP), 0, _meshes.size() - 1)
	wall.gap = NARROWEST + step * STEP
	wall.done = false
	wall.node.mesh = _meshes[step]
	_made += 1


func advance(delta: float, steer: float) -> void:
	if over:
		return
	angle = wrapf(angle + clampf(steer, -1, 1) * turn_at(passed) * delta, -PI, PI)
	var ahead := speed_at(passed) * delta
	_run += ahead
	_pulse = maxf(0.0, _pulse - delta * 4.0)
	for wall in walls:
		wall.depth -= ahead
	for wall in walls:
		if not wall.done and wall.depth <= 0.0:
			_pass(wall)
			if over:
				return
	if walls[0].depth < -1.0:
		var wall: Dictionary = walls.pop_front()
		_place(wall, walls[-1].depth + _spacing(_made))
		walls.append(wall)


func _pass(wall: Dictionary) -> void:
	wall.done = true
	var off := wrapf(wall.arrive - angle, -PI, PI)
	var room: float = wall.gap / 2.0 - absf(off)
	if room < SHIP:
		over = true
		hud.shake(16)
		hud.play("hit")
		hud.burst(_camera.unproject_position(_ship.position), Color.WHITE, 24)
		hud.finish(score)
		return
	passed += 1
	if room < GRAZE + SHIP:
		chain = mini(chain + 1, MAX_CHAIN)
		score += 1 + chain
		_pulse = 1.0
		hud.play("good", 1.0 + chain * 0.12)
		hud.show_hint("EDGE  +%d" % (1 + chain), 1.2)
		hud.burst(_camera.unproject_position(_ship.position + Vector3(signf(off) * -0.4, 0, 0)))
		hud.buzz()
	else:
		chain = 0
		score += 1
		hud.play("whoosh", 1.0 + minf(passed * 0.008, 0.6))
	hud.score(score)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value.x - _smooth) * minf(1.0, dt * 16.0)
	advance(dt, _smooth)
	refresh()


## Things fade with distance, which is what makes the tube read as deep.
func refresh() -> void:
	_world.rotation.z = -angle
	_lining.position.z = fmod(_run, RIB)
	_ship.rotation.z = -_smooth * 0.45
	_ship.scale = Vector3.ONE * (1.0 + _pulse * 0.35)
	for wall in walls:
		wall.node.position.z = -wall.depth
		wall.node.rotation.z = wall.arrive - wall.twist * maxf(wall.depth, 0.0)
		var light := _fade(1.0 - wall.depth / SIGHT, 0.55)
		wall.node.visible = light > 0.01
		wall.paint.albedo_color = Color(light, light, light)


## Bright up close and never darker than Ui.DIM, except while coming into sight.
static func _fade(near: float, least: float) -> float:
	near = clampf(near, 0.0, 1.0)
	return lerpf(least, 1.0, near * near) * minf(1.0, near * 7.0)


static func _at(turn: float, far: float, z := 0.0) -> Vector3:
	return Vector3(sin(turn) * far, -cos(turn) * far, z)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	for point in [a, b, c, a, c, d]:
		tool.set_color(color)
		tool.add_vertex(point)
	for point in [a, c, b, a, d, c]:
		tool.set_color(color)
		tool.add_vertex(point)


## A ring with one opening, bright rims and orange strips along the opening.
static func _wall_mesh(gap: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := 40
	var from := gap / 2.0
	var by := (TAU - gap) / parts
	for i in parts:
		var a := from + i * by
		var b := a + by
		_quad(tool, _at(a, INNER), _at(a, RADIUS), _at(b, RADIUS), _at(b, INNER), Color(0.62, 0.62, 0.62))
		_quad(tool, _at(a, INNER, 0.02), _at(a, INNER + 0.09, 0.02), _at(b, INNER + 0.09, 0.02), _at(b, INNER, 0.02), Color.WHITE)
	for side in [-1.0, 1.0]:
		var edge: float = side * from
		_quad(tool, _at(edge, INNER), _at(edge, RADIUS), _at(edge, RADIUS, -0.8), _at(edge, INNER, -0.8), Color(0.3, 0.3, 0.3))
		_quad(tool, _at(edge, INNER, 0.03), _at(edge, RADIUS, 0.03), _at(edge + side * 0.045, RADIUS, 0.03), _at(edge + side * 0.07, INNER, 0.03), Color.WHITE)
		# Dashes, so the strip differs from the wall in shape as well as colour.
		for i in 4:
			var near := 1.75 + i * 0.32
			_quad(tool, _at(edge - side * 0.05, near, 0.03), _at(edge - side * 0.05, near + 0.2, 0.03),
				_at(edge - side * GRAZE * 0.8, near + 0.2, 0.03), _at(edge - side * GRAZE * 0.8, near, 0.03), Ui.ACCENT)
	return tool.commit()


## Dashes along the tube. They slide by one rib and start again.
static func _lining_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rib in RIBS + 1:
		var z := (1 - rib) * RIB
		var light := 0.34 * pow(1.0 - float(rib) / (RIBS + 1), 1.6) if rib > 1 else 0.1 + rib * 0.1
		for i in 36:
			var a := i * TAU / 36.0
			var b := a + TAU / 36.0
			var hoop := Color(light, light, light) * 0.55
			_quad(tool, _at(a, RADIUS, z), _at(b, RADIUS, z), _at(b, RADIUS, z - 0.12), _at(a, RADIUS, z - 0.12), hoop)
		for i in 12:
			var turn := i * TAU / 12.0
			_quad(tool, _at(turn - 0.018, RADIUS, z), _at(turn + 0.018, RADIUS, z),
				_at(turn + 0.018, RADIUS, z - 1.8), _at(turn - 0.018, RADIUS, z - 1.8), Color(light, light, light))
	return tool.commit()


## A dart with a line ahead of it that shows where it is heading.
static func _ship_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0, -0.05, -0.9)
	var top := Vector3(0, 0.26, 0.35)
	var left := Vector3(-0.36, -0.12, 0.4)
	var right := Vector3(0.36, -0.12, 0.4)
	_quad(tool, nose, left, top, nose, Ui.ACCENT)
	_quad(tool, nose, top, right, nose, Ui.ACCENT.darkened(0.25))
	_quad(tool, left, right, top, left, Ui.ACCENT.lightened(0.25))
	for i in 7:
		var z := -1.6 - i * 1.6
		var color := Ui.ACCENT.darkened(i * 0.12)
		_quad(tool, Vector3(-0.035, -0.32, z), Vector3(0.035, -0.32, z), Vector3(0.035, -0.32, z - 0.8), Vector3(-0.035, -0.32, z - 0.8), color)
	return tool.commit()
