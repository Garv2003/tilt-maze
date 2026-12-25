extends Node3D
## Downdraft: you fall down a shaft, seen from above. Steer through the gap in
## each floor. The circle shows where you would land on the next one.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")

const HALF := 3.5  # half the width of the shaft
const SPACING := 7.0
const RADIUS := 0.35
const STEER := 8.0  # sideways units per second at full tilt
const FLOORS := 6
const GEM_REACH := 0.75
const GEM := 3
const START_SPEED := 4.5
const MAX_SPEED := 13.0

var rng := RandomNumberGenerator.new()
var ball := Vector2.ZERO
var score := 0
var passed := 0
var gems := 0  # taken in a row
var over := false
var floors: Array[Dictionary] = []  # {depth, hole, node, paint, gem}

var _made := 0
var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var hud := Hud.new()
var _ball := MeshInstance3D.new()
var _mark := MeshInstance3D.new()
var _gem_shape := BoxMesh.new()


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "downdraft", "DOWNDRAFT", "STEER THROUGH THE GAPS")

	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = 48.0
	camera.position.y = 9.0
	camera.rotation_degrees.x = -90.0
	add_child(camera)

	_gem_shape.size = Vector3(0.42, 0.1, 0.42)
	_ball.mesh = SphereMesh.new()
	_ball.mesh.radius = RADIUS
	_ball.mesh.height = RADIUS * 2.0
	_ball.material_override = Ui.paint(Ui.ACCENT)
	add_child(_ball)
	_mark.mesh = TorusMesh.new()
	_mark.mesh.inner_radius = RADIUS * 0.8
	_mark.mesh.outer_radius = RADIUS * 1.1
	_mark.material_override = Ui.paint(Ui.ACCENT)
	add_child(_mark)
	restart()


func restart() -> void:
	for item in floors:
		item.node.queue_free()
	floors.clear()
	_made = 0
	score = 0
	passed = 0
	gems = 0
	over = false
	ball = Vector2.ZERO
	_smooth = Vector2.ZERO
	_tilt.calibrate()
	for i in FLOORS:
		_add_floor((i + 1.5) * SPACING)
	hud.score(0)
	refresh()


static func speed_at(passed: int) -> float:
	return minf(START_SPEED + passed * 0.13, MAX_SPEED)


static func gap_at(passed: int) -> float:
	return maxf(3.4 - passed * 0.035, 1.6)


## The next gap is never further than the ball can travel in time.
func _add_floor(depth: float) -> void:
	var gap := gap_at(_made)
	var last: Vector2 = floors[-1].hole.get_center() if not floors.is_empty() else Vector2.ZERO
	var reach := STEER * SPACING / speed_at(_made) * 0.55
	var edge := HALF - gap / 2.0
	var centre := Vector2(
		clampf(last.x + rng.randf_range(-reach, reach), -edge, edge),
		clampf(last.y + rng.randf_range(-reach, reach), -edge, edge)
	)
	var hole := Rect2(centre - Vector2(gap, gap) / 2.0, Vector2(gap, gap))
	var paint := Ui.paint(Color.WHITE)
	var node := Node3D.new()
	add_child(node)
	var wide := HALF * 2.0
	for slab in [
		Rect2(-HALF, -HALF, wide, hole.position.y + HALF),
		Rect2(-HALF, hole.end.y, wide, HALF - hole.end.y),
		Rect2(-HALF, hole.position.y, hole.position.x + HALF, gap),
		Rect2(hole.end.x, hole.position.y, HALF - hole.end.x, gap),
	]:
		if slab.size.x < 0.01 or slab.size.y < 0.01:
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.mesh.size = Vector3(slab.size.x, 0.1, slab.size.y)
		mesh.position = Vector3(slab.get_center().x, 0, slab.get_center().y)
		mesh.material_override = paint
		node.add_child(mesh)
	# Now and then a gem sits near a corner of the gap: worth more, but close to
	# the rim.
	var gem := Vector2.INF
	if _made >= 4 and rng.randf() < 0.45:
		var corner := Vector2(1 if rng.randf() < 0.5 else -1, 1 if rng.randf() < 0.5 else -1)
		gem = centre + corner * (gap / 2.0 - 0.55)
		var shine := MeshInstance3D.new()
		shine.mesh = _gem_shape
		shine.material_override = _ball.material_override
		shine.position = Vector3(gem.x, 0.1, gem.y)
		node.add_child(shine)
	floors.append({"depth": depth, "hole": hole, "node": node, "paint": paint, "gem": gem})
	_made += 1


func advance(delta: float, tilt: Vector2) -> void:
	if over:
		return
	var edge := HALF - RADIUS
	ball = (ball + tilt * STEER * delta).clampf(-edge, edge)
	for item in floors:
		item.depth -= speed_at(passed) * delta
	if floors[0].depth <= 0.0:
		# A little of the ball may overlap the rim.
		if not floors[0].hole.grow(-RADIUS * 0.5).has_point(ball):
			over = true
			hud.shake(16)
			hud.finish(score)
			return
		var gem: Vector2 = floors[0].gem
		floors[0].node.queue_free()
		floors.pop_front()
		passed += 1
		score += 1
		if gem != Vector2.INF and ball.distance_to(gem) < GEM_REACH:
			gems += 1
			score += GEM
			hud.show_hint("GEM +%d" % GEM, 1.2)
			hud.play("good", 1.0 + minf(gems, 10) * 0.1)
			hud.burst(get_viewport().get_camera_3d().unproject_position(_ball.position))
		elif gem != Vector2.INF:
			gems = 0
		hud.score(score)
		hud.play("whoosh", 1.0 + minf(passed * 0.01, 0.6))
		hud.buzz()
		_add_floor(floors[-1].depth + SPACING)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value - _smooth) * minf(1.0, dt * 14.0)
	advance(dt, _smooth)
	refresh()


## Floors fade with depth, which is what makes the shaft read as deep.
func refresh() -> void:
	_ball.position = Vector3(ball.x, 0.0, ball.y)
	_mark.position = Vector3(ball.x, 0.1 - floors[0].depth, ball.y)
	for item in floors:
		item.node.position.y = -item.depth
		var light := clampf(1.0 - item.depth / (SPACING * 4.0), 0.0, 1.0)
		item.paint.albedo_color = Color(light, light, light)
