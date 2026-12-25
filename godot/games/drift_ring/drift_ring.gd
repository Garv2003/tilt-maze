extends Node3D
## Drift Ring: the car drives itself. Hold to drift round the bend, let go to
## straighten. A long drift pays more but slides you outwards, and its points
## only count once you drive straight again.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")

## Tracks as corners of a convex loop with a radius each, driven towards -y on
## the right and always turning left. All share the straight where a lap begins.
const TRACKS := [
	[Vector3(2.75, 4.3, 2.7), Vector3(2.75, -4.3, 2.7), Vector3(-2.75, -4.3, 2.7), Vector3(-2.75, 4.3, 2.7)],
	[Vector3(2.75, 4.3, 1.9), Vector3(2.75, -4.3, 1.9), Vector3(-2.75, -4.3, 1.9), Vector3(-2.75, 4.3, 1.9)],
	[Vector3(2.75, 4.4, 1.6), Vector3(2.75, -4.4, 2.0), Vector3(-2.75, -2.2, 1.7), Vector3(-2.75, 2.2, 1.7)],
	[Vector3(2.75, 4.5, 1.35), Vector3(2.75, -3.0, 1.7), Vector3(-0.6, -4.7, 1.35), Vector3(-2.75, -2.6, 1.7), Vector3(-2.75, 4.5, 1.35)],
	[Vector3(2.75, 3.0, 1.5), Vector3(2.75, -4.6, 1.3), Vector3(-2.75, -4.6, 1.3), Vector3(-2.75, 0.6, 1.5), Vector3(0.4, 4.7, 1.3)],
]
const LAPS_EACH := 3  # laps before the track changes
const TURN := 1.0 / 1.2  # sharpest turn, in radians per unit driven
const WASH := 0.62  # share of the turn lost in a long drift
const LONG := 4.0  # units of drifting until that much is lost
const EASE := 0.32  # units driven while the turn builds up or fades
const BACK := 0.7  # units driven to come back from turning too far
const LIP := 0.16  # how far the middle of the car may be over the edge
const SETTLE := 0.45  # seconds straight before drift points count
const RACE := 5  # laps with two players
const LESSON := 2  # laps in which going off costs nothing
const SPARES := 2

var rng := RandomNumberGenerator.new()
var score := 0
var laps := 0  # finished by the car below
var track := 0
var spares := SPARES
var over := false
var clock := 0.0
## {at, way (radians), bend, held, drift, bank, settle, boost, lap, half, wait, time}
var cars: Array[Dictionary] = []

var hud := Hud.new()
var duel := Duel.new()
var _line := PackedVector2Array()  # middle of the track, evenly spaced
var _camera := Camera3D.new()
var _road := MeshInstance3D.new()
var _edges := MeshInstance3D.new()
var _start := MeshInstance3D.new()
var _nodes: Array[Node3D] = []
var _bodies: Array[Node3D] = []
var _ghost := Node3D.new()
var _marks := MultiMeshInstance3D.new()
var _mark := 0
var _mark_gap := 0.0
var _path := PackedVector3Array()  # this lap: place and heading, every frame
var _best_path := PackedVector3Array()
var _best_time := INF
var _tag := Ui.label("", 40)


func _ready() -> void:
	hud.setup(self, "drift_ring", "DRIFT RING", "")
	duel.setup(self, hud, RACE)
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 31.0
	_camera.position = Vector3(0, 14.6, 3.4)
	add_child(_camera)
	_camera.look_at(Vector3(0, 0, 0.1))
	for pair in [[_road, Color(0.24, 0.24, 0.24)], [_edges, Color.WHITE]]:
		pair[0].mesh = ArrayMesh.new()
		pair[0].material_override = Ui.paint(pair[1])
		pair[0].material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		add_child(pair[0])
	_start.mesh = BoxMesh.new()
	_start.material_override = Ui.paint(Color.WHITE)
	add_child(_start)
	_marks.multimesh = MultiMesh.new()
	_marks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_marks.multimesh.mesh = BoxMesh.new()
	_marks.multimesh.mesh.size = Vector3(0.09, 0.01, 0.3)
	_marks.multimesh.instance_count = 160
	_marks.material_override = Ui.paint(Color.BLACK)
	add_child(_marks)
	for side in 2:
		_add_car(side)
	# The ghost is only an outline.
	for bar in [[Vector3(0.05, 0.05, 0.86), Vector3(0.23, 0.1, 0)], [Vector3(0.05, 0.05, 0.86), Vector3(-0.23, 0.1, 0)],
			[Vector3(0.5, 0.05, 0.05), Vector3(0, 0.1, 0.42)], [Vector3(0.5, 0.05, 0.05), Vector3(0, 0.1, -0.42)]]:
		var node := Ui.block(bar[0], _edges.material_override)
		node.position = bar[1]
		_ghost.add_child(node)
	add_child(_ghost)
	hud.add_child(_tag)
	restart()


## One is a wedge with a pointed nose, the other a white box with a black roof.
func _add_car(side: int) -> void:
	var car := Node3D.new()
	var body := Node3D.new()
	var black := Ui.paint(Color.BLACK)
	var paint := Ui.paint(Ui.ACCENT if side == 0 else Color.WHITE)
	body.add_child(Ui.block(Vector3(0.62, 0.04, 1.02), black))
	if side == 0:
		var wedge := MeshInstance3D.new()
		wedge.mesh = PrismMesh.new()
		wedge.mesh.size = Vector3(0.5, 0.98, 0.2)
		wedge.rotation.x = -PI / 2.0
		wedge.position = Vector3(0, 0.12, -0.06)
		wedge.material_override = paint
		body.add_child(wedge)
		var tail := Ui.block(Vector3(0.5, 0.2, 0.4), paint)
		tail.position = Vector3(0, 0.12, 0.24)
		body.add_child(tail)
	else:
		var box := Ui.block(Vector3(0.46, 0.2, 0.86), paint)
		box.position.y = 0.12
		body.add_child(box)
		var roof := Ui.block(Vector3(0.26, 0.05, 0.36), black)
		roof.position = Vector3(0, 0.23, 0.05)
		body.add_child(roof)
	car.add_child(body)
	add_child(car)
	_nodes.append(car)
	_bodies.append(body)


func restart() -> void:
	over = false
	score = 0
	laps = 0
	spares = SPARES
	clock = 0.0
	duel.begin("HOLD TO TURN, LET GO TO STRAIGHTEN")
	if duel.two:
		hud.show_hint("HOLD YOUR HALF: FIRST TO 5 LAPS" if DisplayServer.is_touchscreen_available() else "ARROWS AGAINST WASD: 5 LAPS")
	else:
		hud.score(0)
	duel.plain = not duel.two
	cars.clear()
	for side in 2 if duel.two else 1:
		cars.append({"at": Vector2(2.75 + (side * 0.8 - 0.4 if duel.two else 0.0), 0.6), "way": 0.0, "bend": 0.0, "held": 0.0,
			"drift": 0, "bank": 0, "settle": 0.0, "boost": 0.0, "lap": 0, "half": false, "wait": 0.0, "time": 0.0, "last": false})
	_lay(rng.randi_range(1, TRACKS.size() - 1) if duel.two else 0)
	for i in _marks.multimesh.instance_count:
		_marks.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	refresh()


## Radians per unit driven: the longer the drift, the wider the car slides.
static func sharpness(held: float) -> float:
	return TURN * (1.0 - WASH * clampf((held - 0.7) / LONG, 0.0, 1.0))


## Units per second, before any boost.
func speed() -> float:
	if duel.two:
		return 4.2
	return minf(3.1 + laps * 0.17, 6.6)


func half_width() -> float:
	if duel.two:
		return 0.95
	return maxf(1.02 - laps * 0.022, 0.66)


func _lay(which: int) -> void:
	track = which
	_line.clear()
	var corners: Array = TRACKS[which]
	var count := corners.size()
	for i in count:
		var at := Vector2(corners[i].x, corners[i].y)
		var before := Vector2(corners[i - 1].x, corners[i - 1].y)
		var after := Vector2(corners[(i + 1) % count].x, corners[(i + 1) % count].y)
		var from := (before - at).normalized()
		var to := (after - at).normalized()
		var open := absf(from.angle_to(to)) / 2.0
		var r: float = corners[i].z
		var middle := at + (from + to).normalized() * r / sin(open)
		var start := at + from * r / tan(open) - middle
		var turn := start.angle_to(at + to * r / tan(open) - middle)
		var steps := ceili(absf(turn) / 0.09)
		for step in steps + 1:
			_line.append(middle + start.rotated(turn * step / steps))
	_best_path.clear()
	_path.clear()
	_best_time = INF
	_build()


## The road and its two edges, made anew only when a lap changes the width.
func _build() -> void:
	var wide := half_width()
	var road := PackedVector3Array()
	var edges := PackedVector3Array()
	var count := _line.size()
	for i in count + 1:
		var at := _line[i % count]
		var out := (_line[(i + 1) % count] - _line[i - 1 if i < count else count - 1]).normalized().orthogonal() * -1.0
		if i == count:
			out = (_line[1] - _line[count - 1]).normalized().orthogonal() * -1.0
		road.append(_flat(at + out * wide, 0.0))
		road.append(_flat(at - out * wide, 0.0))
		edges.append(_flat(at + out * (wide + 0.1), 0.01))
		edges.append(_flat(at + out * wide, 0.01))
	for i in count + 1:
		var at := _line[i % count]
		var out := (_line[(i + 1) % count] - _line[(i - 1) % count if i > 0 else count - 1]).normalized().orthogonal() * -1.0
		if i == 0:
			# Joins the two edges with a strip nobody can see.
			edges.append(edges[-1])
			edges.append(_flat(at - out * wide, 0.01))
		edges.append(_flat(at - out * wide, 0.01))
		edges.append(_flat(at - out * (wide + 0.1), 0.01))
	for pair in [[_road, road], [_edges, edges]]:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pair[1]
		pair[0].mesh.clear_surfaces()
		pair[0].mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	_start.mesh.size = Vector3(wide * 2.0, 0.02, 0.12)
	_start.position = Vector3(2.75, 0.0, 0)


static func _flat(at: Vector2, high: float) -> Vector3:
	return Vector3(at.x, high, at.y)


## Nearest place on the middle line, the way it runs there, and how far outside
## of it (positive) or inside the car is.
func where(at: Vector2) -> Dictionary:
	var best := INF
	var found := {}
	for i in _line.size():
		var from := _line[i]
		var to := _line[(i + 1) % _line.size()]
		var near := Geometry2D.get_closest_point_to_segment(at, from, to)
		var away := at.distance_squared_to(near)
		if away < best and from != to:
			best = away
			var way := (to - from).normalized()
			found = {"near": near, "way": way, "off": sqrt(away) * signf(way.cross(at - near))}
	return found


static func heading(way: float) -> Vector2:
	return Vector2.UP.rotated(way)


func advance(delta: float, first: bool, second := false) -> void:
	if over:
		return
	clock += delta
	for side in cars.size():
		_drive(side, delta, first if side == 0 else second)
		if over:
			return


func _drive(side: int, delta: float, hold: bool) -> void:
	var car := cars[side]
	car.time += delta
	if car.wait > 0.0:
		car.wait -= delta
		return
	car.boost = maxf(0.0, car.boost - delta * 0.9)
	var fast := speed() * (1.0 + minf(car.boost, 1.0) * 0.35)
	var by := fast * delta
	if hold:
		if not car.last:
			# Turning again before the car has settled throws the points away.
			if car.bank > 0:
				car.bank = 0
				hud.play("tick", 0.6)
			car.held = 0.0
			hud.play("tap", 0.8)
		car.held += by
		var worth := int(pow(car.held / 1.1, 1.7))
		if worth > car.drift:
			hud.play("tick", 0.9 + worth * 0.08)
		car.drift = worth
	elif car.last:
		car.bank = car.drift
		car.drift = 0
		car.settle = SETTLE
		hud.play("whoosh", 1.0 + car.bank * 0.03)
	car.last = hold
	car.bend = lerpf(car.bend, sharpness(car.held) if hold else 0.0, 1.0 - exp(-by / EASE))
	car.way -= car.bend * by
	if not hold:
		# The car can only turn one way, so it comes back by itself from having
		# turned too far. Turning too little is up to the driver.
		var over_turned: float = heading(car.way).angle_to(where(car.at).way)
		if over_turned > 0.0:
			car.way += over_turned * (1.0 - exp(-by / BACK))
	car.at += heading(car.way) * by
	if car.bank > 0:
		car.settle -= delta
		if car.settle <= 0.0:
			_bank(side)
	if side == 0 and not duel.two:
		_path.append(Vector3(car.at.x, car.at.y, _lean(car)))
	var place := where(car.at)
	if absf(place.off) > half_width() + LIP:
		_off(side, place)
		return
	if place.near.y > 0.3 and place.near.x < 0.0:
		car.half = true
	if car.half and car.at.x > 0.8 and car.at.y < 0.0:
		car.half = false
		_lap(side)


## How far the car is turned across its path, from drifting.
func _lean(car: Dictionary) -> float:
	return car.way - car.bend / TURN * lerpf(0.25, 0.7, clampf(car.held / 4.0, 0.0, 1.0))


func _bank(side: int) -> void:
	var car := cars[side]
	var gain: int = car.bank
	car.bank = 0
	car.boost = minf(car.boost + 0.2 + gain * 0.06, 1.0)
	hud.play("good", 0.9 + gain * 0.05)
	hud.buzz(12)
	if gain >= 6:
		hud.play("great")
		hud.burst(_camera.unproject_position(_flat(car.at, 0.2)), Ui.ACCENT if side == 0 else Color.WHITE, 8 + mini(gain, 12))
	if not duel.two:
		score += gain
		hud.score(score)


func _lap(side: int) -> void:
	var car := cars[side]
	car.lap += 1
	hud.play("great", 1.0 + car.lap * 0.04)
	hud.buzz(20)
	if duel.two:
		duel.point(side)
		if duel.done():
			over = true
			duel.finish()
		return
	laps += 1
	duel.hide_switch()
	score += 10
	hud.score(score)
	hud.burst(_camera.unproject_position(_flat(car.at, 0.2)), Color.WHITE, 10)
	var quicker: bool = car.time < _best_time
	if quicker:
		_best_time = car.time
		_best_path = _path.duplicate()
	_path.clear()
	if laps % LAPS_EACH == 0:
		var next := laps / LAPS_EACH
		_lay(next if next < TRACKS.size() else 1 + (next - 1) % (TRACKS.size() - 1))
		hud.show_hint("NEW TRACK", 2.0)
	else:
		_build()
		hud.show_hint("LONGER DRIFTS PAY MORE" if laps == 1 else "LAP %d: %.1f SECONDS" % [laps, car.time], 3.0)
	car.time = 0.0


## Off the track: back to the middle of the road, a second lost.
func _off(side: int, place: Dictionary) -> void:
	var car := cars[side]
	hud.shake(9)
	hud.buzz(40)
	hud.burst(_camera.unproject_position(_flat(car.at, 0.2)), Ui.ACCENT if side == 0 else Color.WHITE, 16)
	if not duel.two and laps >= LESSON:
		if spares == 0:
			over = true
			hud.finish(score)
			return
		spares -= 1
	hud.play("hit")
	if not duel.two:
		hud.show_hint("OFF THE TRACK" if laps < LESSON else ("LAST CAR" if spares == 0 else "ONE SPARE CAR LEFT"), 2.0)
	car.at = place.near
	car.way = -place.way.angle_to(Vector2.UP)
	car.bend = 0.0
	car.held = 0.0
	car.drift = 0
	car.bank = 0
	car.boost = 0.0
	car.last = false
	car.wait = 1.0
	if side == 0:
		_path.clear()
		car.time = 1000.0  # this lap cannot be the best one


func _process(delta: float) -> void:
	advance(minf(delta, 0.033), duel.holds(0), duel.two and duel.holds(1))
	refresh()


func refresh() -> void:
	# Wide screens would cut off the top and bottom of the track.
	var view := get_viewport().get_visible_rect().size
	_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(15.5)) * maxf(1.0, view.x / view.y * 1280.0 / 720.0)))
	for side in 2:
		_nodes[side].visible = side < cars.size()
		if side >= cars.size():
			continue
		var car := cars[side]
		# Blinks slowly while waiting to go on.
		_nodes[side].visible = car.wait <= 0.0 or fmod(car.wait, 0.34) > 0.12
		_nodes[side].position = _flat(car.at, 0.04 + side * 0.01)
		_nodes[side].rotation.y = -_lean(car)
		_bodies[side].scale = Vector3(1, 1, 1.0 + minf(car.boost, 1.0) * 0.25)
		if car.last and car.held > 0.6 and car.wait <= 0.0:
			_skid(car)
	var beat := _path.size() - 1
	_ghost.visible = not duel.two and beat >= 0 and beat < _best_path.size()
	if _ghost.visible:
		_ghost.position = _flat(Vector2(_best_path[beat].x, _best_path[beat].y), 0.02)
		_ghost.rotation.y = -_best_path[beat].z
	_label()


func _skid(car: Dictionary) -> void:
	_mark_gap += 1.0
	if _mark_gap < 3.0:
		return
	_mark_gap = 0.0
	var basis := Basis(Vector3.UP, -_lean(car))
	for wheel in [-0.2, 0.2]:
		_marks.multimesh.set_instance_transform(_mark, Transform3D(basis, _flat(car.at, 0.004) + basis * Vector3(wheel, 0, 0.35)))
		_mark = (_mark + 1) % _marks.multimesh.instance_count


## Points of the drift, in the middle of the ring until they count.
func _label() -> void:
	var car := cars[0]
	var worth: int = maxi(car.drift, car.bank)
	_tag.visible = worth > 0 and not over and not duel.two
	if _tag.visible:
		_tag.text = "+%d" % worth
		_tag.add_theme_font_size_override("font_size", 72)
		_tag.modulate = Color.WHITE if car.bank > 0 else Color(0.62, 0.62, 0.62)
		_tag.size = Vector2(300, 100)
		_tag.position = _camera.unproject_position(Vector3(0, 0, 0)) - _tag.size / 2.0
