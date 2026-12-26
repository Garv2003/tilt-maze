extends Node3D
## Gathering Snow: roll a snowball through a tiny village. It picks up whatever
## is smaller than itself. A little too big still works at full speed; far too
## big knocks snow off.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Tilt := preload("res://shared/tilt.gd")
const Things := preload("res://games/gathering_snow/things.gd")

const DAY := 120.0
const SMALL := 0.3
const WORLD := 34.0
const GAIN := 0.066  # how much things add
const CHARGE := 1.35  # this much bigger than the ball can be taken at speed
const FAST := 0.72  # share of full speed that counts as a charge
const LOSS := 0.98
const CARE := 0.01  # each thing taken since the last bump adds this much growth
const MOST_CARE := 40
const STUCK := 16  # things of each kind seen on the ball
const TRAIL := 70
const CELL := 4.0

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var score := 0
var size := SMALL
var at := Vector2.ZERO
var speed := Vector2.ZERO
var left := DAY
var ended := false
var taken := 0
var bumps := 0
var smashed := 0
var reach := 0  # kinds that can be picked up now
var places := PackedVector2Array()
var kinds := PackedInt32Array()  # -1 once taken
var starts := PackedInt32Array()  # first number of each kind

var _cells := {}
var _slow := 0.0  # after a bump
var _tick := 0.0
var _chain := 0
var _row := 0  # taken since the last bump
var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var _camera := Camera3D.new()
var _far := 0.0
var _ball := Node3D.new()
var _snow: MeshInstance3D
var _ring: MeshInstance3D
var _lying: Array[MultiMeshInstance3D] = []
var _on_ball: Array[MultiMeshInstance3D] = []
var _next_stuck := PackedInt32Array()
var _paints: Array[StandardMaterial3D] = []
var _trail := MultiMeshInstance3D.new()
var _mark := 0
var _marked := Vector2.ZERO
var _sun := Control.new()
var _called := false
var _look := 0.0
var lead := Vector2.ZERO  # way to the nearest thing to take, when none is close


func _ready() -> void:
	hud.setup(self, "gathering_snow", "Gathering Snow", "Roll over things smaller than you")
	Ui.light_scene(self)
	add_child(_tilt)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 42.0
	_camera.far = 200.0
	add_child(_camera)
	var ground := Ui.block(Vector3(WORLD * 2.0 + 8.0, 0.1, WORLD * 2.0 + 8.0), Ui.paint(Color(0.09, 0.09, 0.09)))
	ground.position.y = -0.06
	add_child(ground)
	var fence := Ui.lit(Color(0.5, 0.5, 0.5))
	for side in 4:
		var wall := Ui.block(Vector3(WORLD * 2.0 + 8.4, 0.7, 0.4), fence)
		wall.position = Vector3(0, 0.35, -WORLD - 4.0).rotated(Vector3.UP, side * PI / 2.0)
		wall.rotation.y = side * PI / 2.0
		add_child(wall)
	# Dots on the ground make small movements visible.
	var dots := _many(BoxMesh.new(), 34 * 34, self)
	dots.multimesh.mesh.size = Vector3(0.09, 0.01, 0.09)
	dots.material_override = Ui.paint(Color(0.26, 0.26, 0.26))
	for i in 34 * 34:
		dots.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3((i % 34 - 16.5) * 2.1, 0, (i / 34 - 16.5) * 2.1)))
	_trail = _many(BoxMesh.new(), TRAIL, self)
	_trail.multimesh.mesh.size = Vector3(1, 0.01, 1)
	_trail.material_override = Ui.paint(Color(0.16, 0.16, 0.16))
	add_child(_ball)
	var black := Ui.paint(Color(0.05, 0.05, 0.05))
	starts.append(0)
	for kind in Things.KINDS.size():
		var paint := Ui.lit(Color.WHITE)
		_paints.append(paint)
		var mesh := Things.mesh(kind)
		mesh.surface_set_material(0, paint)
		if mesh.get_surface_count() > 1:
			mesh.surface_set_material(1, black)
		_lying.append(_many(mesh, Things.KINDS[kind][2], self))
		_on_ball.append(_many(mesh, STUCK, _ball))
		_next_stuck.append(0)
		starts.append(starts[-1] + Things.KINDS[kind][2])
	_snow = Ui.ball(1.0, Ui.lit(Color.WHITE))
	_snow.mesh.radial_segments = 32
	_snow.mesh.rings = 16
	_ball.add_child(_snow)
	var hoop := TorusMesh.new()
	hoop.inner_radius = 1.12
	hoop.outer_radius = 1.3
	hoop.rings = 32
	hoop.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.mesh = hoop
	_ring.material_override = Ui.paint(Ui.ACCENT)
	add_child(_ring)
	_sun.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sun.draw.connect(_draw_sun)
	hud.add_child(_sun)
	hud.move_child(_sun, 0)
	restart()


func _many(mesh: Mesh, count: int, parent: Node3D) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = count
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func restart() -> void:
	size = SMALL
	at = Vector2.ZERO
	speed = Vector2.ZERO
	left = DAY
	ended = false
	taken = 0
	bumps = 0
	smashed = 0
	reach = -1
	_slow = 0.0
	_chain = 0
	_row = 0
	_smooth = Vector2.ZERO
	_marked = Vector2.ZERO
	_called = false
	_look = 0.0
	lead = Vector2.ZERO
	_far = 7.0 + SMALL * 8.5
	_ball.basis = Basis()
	_tilt.calibrate()
	_scatter()
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	for node in _on_ball:
		for i in STUCK:
			node.multimesh.set_instance_transform(i, gone)
	for i in TRAIL:
		_trail.multimesh.set_instance_transform(i, gone)
	_sizes()
	hud.score(score)
	hud.show_hint("Roll over things smaller than you", 9999.0)
	refresh()


## Big things first, so that small ones find the gaps between them.
func _scatter() -> void:
	places.resize(starts[-1])
	kinds.resize(starts[-1])
	_cells.clear()
	for kind in range(Things.KINDS.size() - 1, -1, -1):
		var info: Array = Things.KINDS[kind]
		var wide: float = info[1]
		var spin := rng.randf() * TAU
		for i in range(starts[kind], starts[kind + 1]):
			var spot := Vector2.ZERO
			for go in 14:
				# Small things lie thickest in the middle, where the run begins.
				var far: float = info[3] + 1.0 + (WORLD - 1.0 - wide - info[3]) * pow(rng.randf(), 1.0 if kind > 2 else 0.85)
				# A slice of the village for each, so that no run has an empty side.
				spot = Vector2.from_angle(spin + (i + rng.randf() * (1.0 + go * 0.5)) * TAU / info[2]) * far
				if _free(spot, wide):
					break
			places[i] = spot
			kinds[i] = kind
			var cell := Vector2i((spot / CELL).floor())
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(i)
			# Houses look towards the player, so that their doors are seen.
			var turn := rng.randf_range(-0.5, 0.5) if kind > 4 or kind == 2 else rng.randf() * TAU
			_lying[kind].multimesh.set_instance_transform(i - starts[kind], Transform3D(Basis(Vector3.UP, turn), Vector3(spot.x, 0, spot.y)))


func _free(spot: Vector2, wide: float) -> bool:
	for i in near(spot, wide + 3.2):
		if places[i].distance_to(spot) < wide + Things.KINDS[kinds[i]][1] + 0.35:
			return false
	return true


## Numbers of the things in the cells around a place.
func near(spot: Vector2, far: float) -> Array:
	var found := []
	var from := Vector2i(((spot - Vector2(far, far)) / CELL).floor())
	var to := Vector2i(((spot + Vector2(far, far)) / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			var cell := Vector2i(x, y)
			if _cells.has(cell):
				found.append_array(_cells[cell])
	return found


## Where to go when the ground around is empty. Zero while something is near.
func _find() -> Vector2:
	var best := INF
	var spot := at
	for kind in Things.KINDS.size():
		var wide: float = Things.KINDS[kind][1]
		# Not worth a trip: crumbs for a ball this large.
		if wide > size or wide < size * 0.3:
			continue
		for i in range(starts[kind], starts[kind + 1]):
			if kinds[i] >= 0:
				var far := at.distance_squared_to(places[i])
				if far < best:
					best = far
					spot = places[i]
	return at.direction_to(spot) if best < INF and sqrt(best) > 2.5 + size * 3.0 else Vector2.ZERO


func top_speed() -> float:
	return 2.4 + 3.4 * pow(size, 0.8)


## Rolling with care pays: the longer without a bump, the faster it grows. A
## small ball gets help, so that nobody is stuck at the start.
func growth() -> float:
	return 1.0 + mini(_row, MOST_CARE) * CARE + maxf(0.0, 0.7 - size)


## True when a thing of this size can be taken, at this speed.
func takes(wide: float, quick: float) -> bool:
	return wide <= size or wide <= size * CHARGE and quick > top_speed() * FAST


func advance(delta: float, steer := Vector2.ZERO) -> void:
	if ended:
		return
	left -= delta
	_tick -= delta
	_slow -= delta
	if _tick < -1.2:
		_chain = 0
	_look -= delta
	if _look <= 0.0:
		_look = 0.4
		lead = _find()
	if left <= 12.0 and not _called:
		_called = true
		hud.show_hint("The sun is setting", 4.0)
		hud.play("tick", 0.8)
	if left <= 0.0:
		ended = true
		left = 0.0
		hud.finish(score, "Sunset")
		return
	# A heavy ball takes time to get going and to turn.
	var want := steer.limit_length(1.0) * top_speed()
	speed = speed.lerp(want, minf(1.0, delta * (2.6 if _slow <= 0.0 else 0.8)))
	var wide := 7.0 + size * 8.5
	_far = wide if _far == 0.0 else lerpf(_far, wide, minf(1.0, delta * 2.4))
	var before := at
	at += speed * delta
	var edge := WORLD + 3.6 - size
	for axis in 2:
		if absf(at[axis]) > edge:
			at[axis] = clampf(at[axis], -edge, edge)
			speed[axis] *= -0.4
	var moved := at - before
	if moved.length() > 0.00001:
		_ball.basis = (Basis(Vector3(moved.y, 0, -moved.x).normalized(), moved.length() / size) * _ball.basis).orthonormalized()
	_meet()


func _meet() -> void:
	var quick := speed.length()
	for i in near(at, size + 3.0):
		var kind := kinds[i]
		if kind < 0:
			continue
		var wide: float = Things.KINDS[kind][1]
		var gap := places[i].distance_to(at)
		if takes(wide, quick):
			if gap < size + wide * 0.8:
				_take(i, wide)
		elif gap < size * 0.75 + wide * 0.85:
			_bump(i, wide, gap)
			return


func _take(i: int, wide: float) -> void:
	var kind := kinds[i]
	var big := wide > size
	kinds[i] = -1
	taken += 1
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	_lying[kind].multimesh.set_instance_transform(i - starts[kind], gone)
	_cells[Vector2i((places[i] / CELL).floor())].erase(i)
	size += GAIN * wide * wide / size / (0.8 + 1.0 * size) * growth()
	# It sticks out of the side of the ball that touched it.
	var away := Vector3(places[i].x - at.x, -size * 0.35, places[i].y - at.y).normalized()
	var out := (_ball.basis.inverse() * away).normalized()
	var side := out.cross(Vector3.RIGHT if absf(out.x) < 0.8 else Vector3.UP).normalized()
	_on_ball[kind].multimesh.set_instance_transform(_next_stuck[kind], Transform3D(Basis(side, out, side.cross(out)), out * maxf(size - wide * 0.45, size * 0.55)))
	_next_stuck[kind] = (_next_stuck[kind] + 1) % STUCK
	if big:
		smashed += 1
		hud.play("good", 0.8)
		hud.shake(6.0)
		hud.buzz(25)
		hud.burst(_spot(), Ui.ACCENT, 18)
		hud.show_hint("Smash! You took a big one", 2.0)
	elif _tick <= 0.0:
		_tick = 0.09
		_chain = mini(_chain + 1, 14)
		hud.play("tick", 0.8 + _chain * 0.05)
		if wide > size * 0.5:
			hud.buzz(8)
	_row += 1
	if _row % 12 == 0:
		hud.play("good", 0.9 + minf(_row / 12.0, 8.0) * 0.06)
		hud.show_hint("%d without a bump, growing faster" % _row if _row <= MOST_CARE else "%d without a bump" % _row, 2.0)
	_sizes()


func _bump(i: int, wide: float, gap: float) -> void:
	bumps += 1
	var away := (at - places[i]) / maxf(gap, 0.01)
	speed = away * maxf(2.0, speed.length() * 0.7)
	at = places[i] + away * (size * 0.75 + wide * 0.85 + 0.05)
	if _slow > 0.0:
		return
	_slow = 0.45
	_row = 0
	_chain = 0
	# Snow is lost, but never the right to take what one could take.
	size = maxf(SMALL if reach < 1 else maxf(SMALL, Things.KINDS[reach - 1][1]), size * LOSS)
	hud.play("hit")
	hud.shake(7.0)
	hud.buzz(30)
	hud.burst(_spot(), Color.WHITE, 16)
	if wide <= size * CHARGE * 1.03:
		hud.show_hint("Almost! Hit it at full speed", 2.5)
	else:
		hud.show_hint("Too big! Grow first", 2.5)
	_sizes()


## The score, and which kinds are shown as small enough.
func _sizes() -> void:
	score = roundi(size * 100.0)
	hud.message.text = str(score)
	var now := 0
	for kind in Things.KINDS.size():
		var wide: float = Things.KINDS[kind][1]
		if wide <= size:
			now = kind + 1
		var ink := Color(0.42, 0.42, 0.42)
		if wide <= size:
			ink = Color.WHITE
		elif wide <= size * CHARGE:
			ink = Ui.ACCENT
		if _paints[kind].albedo_color != ink:
			_paints[kind].albedo_color = ink
	if now > reach and reach >= 0:
		hud.play("great", 0.9 + now * 0.05)
		hud.show_hint("Now you can take %s" % Things.KINDS[now - 1][0], 3.5)
	reach = maxi(reach, now)


func _spot() -> Vector2:
	return _camera.unproject_position(Vector3(at.x, size, at.y))


func _process(delta: float) -> void:
	_smooth += (_tilt.value - _smooth) * minf(1.0, delta * 14.0)
	advance(minf(delta, 0.033), _smooth)
	refresh()


func refresh() -> void:
	_ball.position = Vector3(at.x, size, at.y)
	_snow.scale = Vector3.ONE * size
	_ring.position = Vector3(at.x, 0.03, at.y)
	_ring.scale = Vector3(size, 0.2, size)
	_camera.position = Vector3(at.x, _far * 0.86, at.y + _far * 0.62)
	_camera.rotation = Vector3(-0.95, 0, 0)
	if at.distance_to(_marked) > size * 0.5:
		var way := at - _marked
		var middle := (at + _marked) / 2.0
		var basis := Basis(Vector3.UP, -way.angle()) * Basis.from_scale(Vector3(way.length() + 0.04, 1, size * 1.3))
		_trail.multimesh.set_instance_transform(_mark, Transform3D(basis, Vector3(middle.x, -0.004, middle.y)))
		_mark = (_mark + 1) % TRAIL
		_marked = at
	_sun.queue_redraw()


## The sun goes down along a curve at the top right.
func _draw_sun() -> void:
	# Dark bands keep the words readable over the village.
	if lead != Vector2.ZERO and not ended:
		var middle := _camera.unproject_position(Vector3(at.x, 0, at.y))
		var reach_out := middle.distance_to(_camera.unproject_position(Vector3(at.x + size, 0, at.y))) + 70.0
		var tip := middle + lead * (reach_out + 34.0)
		var side := lead.orthogonal() * 26.0
		_sun.draw_colored_polygon(PackedVector2Array([tip, middle + lead * reach_out + side, middle + lead * reach_out - side]), Ui.ACCENT)
	_sun.draw_rect(Rect2(0, 0, _sun.size.x, hud.area().position.y - 8.0), Color(0, 0, 0, 0.8))
	_sun.draw_rect(Rect2(0, hud.area().end.y + 8.0, _sun.size.x, _sun.size.y), Color(0, 0, 0, 0.8))
	var from := Vector2(_sun.size.x - 210.0, 150.0)
	var past := 1.0 - left / DAY
	_sun.draw_line(from - Vector2(10, 0), from + Vector2(180, 0), Ui.DIM, 4.0)
	_sun.draw_arc(from + Vector2(85, 0), 85.0, PI, TAU, 24, Ui.DIM, 3.0)
	var place := from + Vector2(85, 0) + Vector2.from_angle(PI + PI * past) * 85.0
	_sun.draw_circle(place, 15.0, Ui.ACCENT if left > 12.0 or int(left * 3.0) % 2 == 0 else Color.WHITE)
