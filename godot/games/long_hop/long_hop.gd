extends Node3D
## Long Hop: a ball bounces forward on a steady beat. Steer the ring, which shows
## where it will land, onto the next disc. Landing in the middle again and again
## raises what a landing is worth. A small six-sided disc to the side is worth
## more, but it is easier to miss.
##
## Time is counted in beats: the ball lands on disc number n at beat n.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")

const STEER := 7.5  # units per second at full tilt
const EDGE := 5.0  # discs stay this close to the middle
const AHEAD := 8
const SMALL := 0.62  # radius of a side disc
const FORGIVE := 0.22
const MIDDLE := 0.42  # share of a disc that counts as its middle
const MAX_TIMES := 5
const HIGH := 1.9
const NOTES := [1.0, 1.125, 1.25, 1.5, 1.6875, 2.0, 2.25, 2.5]

var rng := RandomNumberGenerator.new()
var x := 0.0
var beat := 0.0  # beats since the start of the hop
var landed := 0
var score := 0
var streak := 0
var over := false
## The disc the ball left, then the ones to come:
## {number, at, x, wide, sway, phase, side, node, paint, side_node, side_paint}
## `x` is where the middle is when the ball gets there. `side` is the x of a
## small disc, or INF.
var discs: Array[Dictionary] = []
var hud := Hud.new()

var _made := 0
var _dip := 0.0
var _hit_side := false
var _tilt := Tilt.new()
var _smooth := 0.0
var _camera := Camera3D.new()
var _look := 0.0
var _ball: MeshInstance3D
var _ring := MeshInstance3D.new()


func _ready() -> void:
	add_child(_tilt)
	hud.setup(self, "long_hop", "LONG HOP", "STEER THE RING ONTO THE DISC")
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 50.0
	_camera.rotation_degrees.x = -33.0
	add_child(_camera)
	var disc := _disc_mesh(28, Color(0.92, 0.92, 0.92), Ui.ACCENT)
	var small := _disc_mesh(6, Ui.ACCENT, Color.BLACK)
	for i in AHEAD:
		var entry := {}
		for part in [["node", "paint", disc], ["side_node", "side_paint", small]]:
			var node := MeshInstance3D.new()
			var paint := Ui.paint(Color.WHITE)
			paint.vertex_color_use_as_albedo = true
			node.mesh = part[2]
			node.material_override = paint
			add_child(node)
			entry[part[0]] = node
			entry[part[1]] = paint
		discs.append(entry)
	_ball = Ui.ball(0.36, Ui.paint(Ui.ACCENT))
	_edge(_ball, _ball.mesh, 1.2)
	add_child(_ball)
	_ring.mesh = TorusMesh.new()
	_ring.mesh.inner_radius = 0.36
	_ring.mesh.outer_radius = 0.5
	_ring.mesh.rings = 28
	_ring.mesh.ring_segments = 6
	_ring.material_override = Ui.paint(Ui.ACCENT)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.29
	rim.outer_radius = 0.57
	rim.rings = 28
	rim.ring_segments = 6
	# Lies flat under the ring, so it is not hidden inside the disc.
	var under := MeshInstance3D.new()
	under.mesh = rim
	under.material_override = Ui.paint(Color.BLACK)
	under.scale.y = 0.15
	under.position.y = 0.02
	_ring.add_child(under)
	add_child(_ring)
	restart()


func restart() -> void:
	x = 0.0
	beat = 0.0
	landed = 0
	score = 0
	streak = 0
	over = false
	_made = 0
	_dip = 0.0
	_hit_side = false
	_smooth = 0.0
	_look = 0.0
	_tilt.calibrate()
	for i in AHEAD:
		_place(discs[i], discs[i - 1])
	hud.score(0)
	refresh()


static func beat_time(number: int) -> float:
	return 0.5 + 0.38 * exp(-number / 50.0)


static func wide_at(number: int) -> float:
	return 0.75 + 0.85 * exp(-number / 45.0)


## The next disc is never further than the ball can steer in one beat, also from
## a side disc.
func _place(disc: Dictionary, before: Dictionary) -> void:
	disc.number = _made
	disc.wide = wide_at(_made)
	disc.side = INF
	disc.sway = 0.0
	disc.phase = 0.0
	if _made == 0:
		disc.at = 0.0
		disc.x = 0.0
	else:
		disc.at = before.at + minf(4.2 + _made * 0.02, 5.6)
		var reach := STEER * beat_time(_made) * minf(0.18 + _made * 0.006, 0.6)
		var middle: float = before.x
		if before.side != INF:
			middle = (before.x + before.side) / 2.0
			reach = maxf(reach - absf(before.x - before.side) / 2.0, 0.2)
		var by := rng.randf_range(0.3, 1.0) * reach * (1.0 if rng.randf() < 0.5 else -1.0)
		if absf(middle + by) > EDGE:
			by = -by
		disc.x = middle + by
		if _made >= 20 and _made % 3 != 0:
			disc.sway = minf(0.1 + _made * 0.012, 1.3) * (1.0 if rng.randf() < 0.5 else -1.0)
		elif _made >= 6 and rng.randf() < 0.6:
			var way := -signf(disc.x) if absf(disc.x) > EDGE - 2.5 else (1.0 if by > 0.0 else -1.0)
			# The side disc lies further on, but still within one beat's reach.
			var most := STEER * beat_time(_made) * 0.78
			var gap: float = disc.wide + SMALL + 0.35
			disc.side = disc.x + way * gap
			if absf(disc.side - middle) > most - (absf(before.x - before.side) / 2.0 if before.side != INF else 0.0):
				disc.side = INF
	_made += 1


## Where a disc's middle is now. Swaying discs are in place exactly on time.
func disc_x(disc: Dictionary) -> float:
	return disc.x + disc.sway * sin((disc.number - landed - beat) * 1.3)


func advance(delta: float, steer: float) -> void:
	if over:
		return
	x = clampf(x + clampf(steer, -1, 1) * STEER * delta, -EDGE - 2.0, EDGE + 2.0)
	beat += delta / beat_time(landed)
	_dip = maxf(0.0, _dip - delta * 3.0)
	if beat >= 1.0:
		beat -= 1.0
		_land()


func times() -> int:
	return mini(1 + streak / 2, MAX_TIMES)


func _land() -> void:
	var disc: Dictionary = discs[1]
	var off := absf(x - disc.x)
	_hit_side = disc.side != INF and absf(x - disc.side) < SMALL + FORGIVE
	if not _hit_side and off > disc.wide + FORGIVE:
		over = true
		hud.shake(12)
		hud.play("whoosh", 0.7)
		hud.finish(score, "MISSED")
		return
	landed += 1
	_dip = 1.0
	var point := _camera.unproject_position(Vector3(x, 0, 0))
	if _hit_side or off < clampf(disc.wide * MIDDLE, 0.36, 0.52):
		streak += 1
		var worth := times() * (3 if _hit_side else 1)
		score += worth
		hud.play("great" if _hit_side else "good", NOTES[(streak - 1) % NOTES.size()])
		hud.show_hint("%s  +%d" % ["SIDE DISC" if _hit_side else "MIDDLE", worth], 1.2)
		hud.burst(point, Ui.ACCENT, 20 if _hit_side else 8)
		hud.buzz()
	else:
		streak = 0
		score += 1
		hud.play("tap", NOTES[landed % 3])
	hud.score(score)
	var old: Dictionary = discs.pop_front()
	_place(old, discs[-1])
	discs.append(old)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value.x - _smooth) * minf(1.0, dt * 16.0)
	advance(dt, _smooth)
	_look = lerpf(_look, x, minf(1.0, dt * 5.0))
	refresh()


## The ball stays put and the discs come to it.
func refresh() -> void:
	if absf(_look - x) > 1.5:
		_look = x + clampf(_look - x, -1.5, 1.5)
	var at: float = lerpf(discs[0].at, discs[1].at, beat)
	_camera.position = Vector3(_look, 7.6, 7.4)
	var flat := maxf(0.0, 1.0 - beat * 6.0) * 0.3 if landed > 0 else 0.0
	_ball.position = Vector3(x, 0.36 + HIGH * 4.0 * beat * (1.0 - beat), 0)
	_ball.scale = Vector3(1.0 + flat, 1.0 - flat, 1.0 + flat)
	_ring.position = Vector3(x, 0.08, at - discs[1].at)
	# Closes in as the ball comes down, to show the beat.
	var size := 1.9 - 0.9 * beat
	_ring.scale = Vector3(size, 1.0, size)
	for i in AHEAD:
		var disc := discs[i]
		var z: float = at - disc.at
		var low := -0.35 * _dip if i == 0 else 0.0
		# Never darker than Ui.DIM, except while coming into sight.
		var near := clampf(1.0 + z / 32.0, 0.0, 1.0)
		var light := lerpf(0.42, 1.0, near * near) * minf(1.0, near * 7.0)
		if i == 0:
			light = 0.55 * (1.0 - beat)
		disc.node.position = Vector3(disc_x(disc), low, z)
		disc.node.scale = Vector3(disc.wide, 1.0, disc.wide)
		disc.paint.albedo_color = Color(light, light, light)
		disc.side_node.visible = disc.side != INF
		if disc.side != INF:
			disc.side_node.position = Vector3(disc.side, low, z)
			disc.side_node.scale = Vector3(SMALL, 1.0, SMALL)
			disc.side_paint.albedo_color = Color(light, light, light)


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


## A disc of radius 1 on a stem, with a coloured dot in the middle.
static func _disc_mesh(sides: int, top: Color, dot: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / sides)
		var foot := Vector3.DOWN * 0.3
		var shade := 0.3 + 0.25 * clampf((a + b).normalized().dot(Vector3(-0.8, 0, 0.6)), 0.0, 1.0)
		_face(tool, Vector3.ZERO, b, a, top)
		for ring in [[0.3, Color.BLACK, 0.03], [0.21, dot, 0.04]]:
			var up: Vector3 = Vector3.UP * ring[2]
			_face(tool, up, b * ring[0] + up, a * ring[0] + up, ring[1])
		var side := Color(top.r * shade, top.g * shade, top.b * shade)
		_face(tool, a, b, b + foot, side)
		_face(tool, a, b + foot, a + foot, side)
	for i in 6:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6) * 0.16
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 6) * 0.16
		var foot := Vector3.DOWN * 5.0
		for point in [a, b, b + foot, a, b + foot, a + foot]:
			tool.set_color(Color(0.3, 0.3, 0.3) if point.y == 0.0 else Color.BLACK)
			tool.add_vertex(point)
	return tool.commit()


static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for point in [a, b, c]:
		tool.set_color(color)
		tool.add_vertex(point)
