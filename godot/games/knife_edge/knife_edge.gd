extends Node3D
## Knife Edge: a ball rolls along a zigzag ledge and a tap turns it. Gems sit on
## the far rim of the corners, so they need the latest possible turn. The
## ring round the ball saves it from one fall.
##
## Places are Vector2(a, b): a runs up and to the right on screen, b up and to
## the left. Even segments run along a, odd ones along b.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const SEGMENTS := 14
const RADIUS := 0.34
const LATE := 0.1  # seconds a tap may come before or after the corner
const MAX_CHAIN := 5
const DEEP := 7.0

var rng := RandomNumberGenerator.new()
var ball := Vector2.ZERO
var way := 0  # 0 along a, 1 along b
var on := 0  # number of the segment the ball is on, and of turns made
var score := 0
var chain := 0
var over := false
var safe := true  # the ring is still there
## segments[0] is the one behind the ball, then the one it is on.
## {number, start, long, wide, gem, node, paint, jewel}
var segments: Array[Dictionary] = []
var hud := Hud.new()

var _made := 0
var _took := false  # the gem on the coming corner
var _roll := 0.0
var _view := Vector3.ZERO
var _time := 0.0
var _board := Node3D.new()
var _ball: MeshInstance3D
var _ring := MeshInstance3D.new()
var _camera := Camera3D.new()


func _ready() -> void:
	hud.setup(self, "knife_edge", "KNIFE EDGE", "TAP TO TURN AT THE CORNER")
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 40.0
	_camera.rotation_degrees.x = -50.0
	add_child(_camera)
	_board.rotation.y = PI / 4.0
	add_child(_board)
	var block := _block_mesh()
	var gem := _gem_mesh()
	var gem_paint := _paint()
	for i in SEGMENTS:
		var node := MeshInstance3D.new()
		node.mesh = block
		node.material_override = _paint()
		_board.add_child(node)
		var jewel := MeshInstance3D.new()
		jewel.mesh = gem
		jewel.material_override = gem_paint
		_edge(jewel, gem, 1.3)
		_board.add_child(jewel)
		segments.append({"node": node, "paint": node.material_override, "jewel": jewel})
	_ball = Ui.ball(RADIUS, Ui.paint(Ui.ACCENT))
	_edge(_ball, _ball.mesh, 1.22)
	var band := MeshInstance3D.new()
	band.mesh = TorusMesh.new()
	band.mesh.inner_radius = RADIUS * 0.8
	band.mesh.outer_radius = RADIUS * 1.06
	band.mesh.rings = 24
	band.mesh.ring_segments = 6
	band.material_override = Ui.paint(Color.BLACK)
	_ball.add_child(band)
	_board.add_child(_ball)
	_ring.mesh = TorusMesh.new()
	_ring.mesh.inner_radius = RADIUS * 1.5
	_ring.mesh.outer_radius = RADIUS * 1.85
	_ring.mesh.rings = 32
	_ring.mesh.ring_segments = 6
	_ring.material_override = Ui.paint(Color.BLACK)
	_board.add_child(_ring)
	restart()


func restart() -> void:
	ball = Vector2.ZERO
	way = 0
	on = 0
	score = 0
	chain = 0
	over = false
	safe = true
	_made = 0
	_took = false
	_roll = 0.0
	for i in SEGMENTS:
		_place(segments[i], segments[i - 1])
	hud.score(0)
	_view = _spot(ball)
	refresh()


static func speed_at(turns: int) -> float:
	return 10.5 - 5.9 * exp(-turns / 60.0)


static func width_at(turns: int) -> float:
	return 1.05 + 1.45 * exp(-turns / 35.0)


## The newest segment starts where the one before it ends.
func _place(segment: Dictionary, before: Dictionary) -> void:
	segment.number = _made
	segment.wide = width_at(_made)
	# Time to breathe: never less than half a second from corner to corner.
	var time := rng.randf_range(0.62, 1.25) if _made < 12 else rng.randf_range(0.5, 1.1)
	segment.long = 5.0 if _made == 0 else speed_at(_made) * time + segment.wide * 0.4
	segment.start = _end_of(before) if _made > 0 else Vector2.ZERO
	segment.gem = _made >= 2 and rng.randf() < 0.65
	_made += 1


static func _axis(number: int) -> Vector2:
	return Vector2(0, 1) if number % 2 else Vector2(1, 0)


static func _end_of(segment: Dictionary) -> Vector2:
	return segment.start + _axis(segment.number) * segment.long


func _here() -> Dictionary:
	return segments[mini(on, 1)]


func _coming() -> Dictionary:
	return segments[mini(on, 1) + 1]


## How far the ball is past the middle of the coming corner; negative before it.
func past_corner() -> float:
	return (ball - _end_of(_here())).dot(_axis(on))


## Where on that scale the far rim is.
func rim() -> float:
	return _coming().wide / 2.0


func gem_at() -> float:
	return rim() - 0.36


func tap() -> void:
	if over:
		return
	var grace := speed_at(on) * LATE
	if way != on % 2:
		# Back in line after an early turn, if it is still on the ledge.
		way = on % 2
		hud.play("tap", 0.8)
		return
	way = 1 - way
	var past := past_corner()
	if absf(past) > rim() + grace:
		hud.play("tap", 0.8)
		return
	# A tap a moment early or late is moved onto the ledge.
	ball += _axis(on) * (clampf(past, -rim() + 0.08, rim() - 0.08) - past)
	if _here().gem and not _took:
		chain = 0
	score += 1
	_next()
	hud.score(score)
	hud.play("tap", 1.0 + (on % 8) * 0.06)
	hud.buzz(8)
	if on % 25 == 0:
		hud.play("great")
		hud.show_hint("%d TURNS" % on, 1.5)


func _next() -> void:
	_took = false
	on += 1
	if on > 1:
		var old: Dictionary = segments.pop_front()
		_place(old, segments[-1])
		segments.append(old)


func advance(delta: float) -> void:
	if over:
		return
	var step := speed_at(on) * delta
	ball += _axis(way) * step
	_roll += step / RADIUS
	_time += delta
	var grace := speed_at(on) * LATE
	if way != on % 2:
		var off: float = (ball - _here().start).dot(_axis(way))
		if off > _here().wide / 2.0 + grace:
			_fall()
		return
	if _here().gem and not _took and past_corner() >= gem_at():
		_took = true
		chain = mini(chain + 1, MAX_CHAIN)
		score += chain
		hud.score(score)
		hud.play("good", 1.0 + chain * 0.12)
		hud.show_hint("GEM  +%d" % chain, 1.2)
		hud.burst(_camera.unproject_position(_board.transform * _spot(ball)))
	if past_corner() > rim() + grace:
		_fall()


func _fall() -> void:
	if safe:
		_save()
		return
	over = true
	hud.shake(14)
	hud.play("hit")
	hud.finish(score)


## Puts the ball back on the ledge, rolling the right way.
func _save() -> void:
	safe = false
	chain = 0
	hud.shake(8)
	hud.play("bad", 1.4)
	hud.show_hint("SAVED! THE RING IS GONE", 2.5)
	hud.burst(_camera.unproject_position(_board.transform * _spot(ball)), Color.WHITE)
	if way == on % 2:
		ball = _end_of(_here())
		way = 1 - way
		_next()
	else:
		way = on % 2
		var along := _axis(on)
		var from: Vector2 = _here().start
		ball = from + along * (ball - from).dot(along)


func _unhandled_input(event: InputEvent) -> void:
	if Ui.is_tap(event):
		tap()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	_view = _view.lerp(_spot(ball), minf(1.0, delta * 5.0))
	refresh()


static func _spot(at: Vector2) -> Vector3:
	return Vector3(at.x, 0, -at.y)


func refresh() -> void:
	if _view.distance_to(_spot(ball)) > 4.0:
		_view = _spot(ball)
	var centre := _board.transform * _view
	_camera.position = centre + Vector3(0, 13.4, 9.0)
	_ball.position = _spot(ball) + Vector3.UP * RADIUS
	_ball.basis = Basis(Vector3.FORWARD if way == 0 else Vector3.LEFT, _roll) * Basis(Vector3.RIGHT if way == 0 else Vector3.BACK, PI / 2.0)
	_ring.visible = safe
	_ring.position = _spot(ball) + Vector3.UP * 0.1
	for i in segments.size():
		var segment := segments[i]
		var axis := _axis(segment.number)
		# The ends reach over the neighbours' width, so corners are square.
		var ends: float = segment.wide / 2.0
		if i + 1 < segments.size():
			ends = segments[i + 1].wide / 2.0
		var from: Vector2 = segment.start - axis * segment.wide / 2.0
		var to: Vector2 = _end_of(segment) + axis * ends
		var node: MeshInstance3D = segment.node
		var long: float = (to - from).dot(axis)
		node.scale = Vector3(long, DEEP, segment.wide) if segment.number % 2 == 0 else Vector3(segment.wide, DEEP, long)
		node.position = _spot((from + to) / 2.0) + Vector3.UP * -0.004 * i
		# Fades out before it reaches the score at the top.
		var far := (_board.transform * _spot(_end_of(segment))).z - centre.z
		var light := minf(clampf(1.12 + far / 20.0, 0.36, 1.0), clampf((far + 15.0) / 2.0, 0.0, 1.0)) if segment.number >= on else 0.34
		segment.paint.albedo_color = Color(light, light, light)
		var jewel: MeshInstance3D = segment.jewel
		jewel.visible = segment.gem and segment.number >= on and i < segments.size() - 1 and light > 0.2 and not (segment.number == on and _took)
		if jewel.visible:
			var rest: float = segments[i + 1].wide / 2.0 - 0.3
			jewel.position = _spot(_end_of(segment) + axis * rest) + Vector3.UP * (0.55 + sin(_time * 4.0) * 0.06)
			jewel.rotation.y = _time * 2.5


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


## A unit box hanging below its top face, darker on the sides, black at the foot.
static func _block_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]
	for i in [0, 1, 2, 0, 2, 3]:
		tool.set_color(Color(0.95, 0.95, 0.95))
		tool.add_vertex(corners[i])
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var shade := Color(0.5, 0.5, 0.5) if i % 2 == 0 else Color(0.28, 0.28, 0.28)
		for corner in [[b, shade], [a, shade], [a + Vector3.DOWN, Color.BLACK], [b, shade], [a + Vector3.DOWN, Color.BLACK], [b + Vector3.DOWN, Color.BLACK]]:
			tool.set_color(corner[1])
			tool.add_vertex(corner[0])
	return tool.commit()


static func _gem_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2) * 0.3
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * PI / 2) * 0.3
		for half in [[a, Vector3.UP * 0.45, b, 0.0], [b, Vector3.DOWN * 0.45, a, 0.3]]:
			for k in 3:
				tool.set_color(Ui.ACCENT.darkened(half[3] + (i % 2) * 0.25))
				tool.add_vertex(half[k])
	return tool.commit()
