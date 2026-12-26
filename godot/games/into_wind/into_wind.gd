extends Node3D
## Into the Wind: a small race round three buoys. Nobody can sail straight at
## the wind, so the way up is a zigzag. The dotted boat is the one to beat.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Tilt := preload("res://shared/tilt.gd")
const Boat := preload("res://games/into_wind/boat.gd")

const REACH := 2.0  # this close counts as rounding a buoy
const EVERY := 0.1  # seconds between places of the ghost
const FLOATS := 12
const STREAKS := 54
const WAKE := 40
const GUST := 1.35
const PUSH := 2.6  # speed from a float
const LONGEST := 150.0

var hud := Hud.new()
var level := 1
var score := 0
var boat := Boat.new()
var clock := 0.0
var goals: Array[Vector2] = []  # three buoys and the finish
var rounded := 0
var rocks: Array[Dictionary] = []  # {at, size}
var gusts: Array[Dictionary] = []  # {at, size}: more wind here, drifting down
var over := false
var won := false
var bumps := 0
var pace_time := 0.0
var in_gust := false
var floats: Array[Dictionary] = []  # {at, taken}: a push for who picks them up

var _ghost := PackedVector3Array()
var _track := PackedVector3Array()
var _mine := false  # the ghost is the player's own best run
var _flap := 0.0
var _side := 1.0  # the side the sail was last filled on
var _kept := 0.0  # speed when the turn through the wind began
var _buoyant: MultiMeshInstance3D
var _told_dead := false
var _behind := false
var _tilt := Tilt.new()
var _smooth := 0.0
var _heel := 0.0
var _camera := Camera3D.new()
var _look := Vector2.ZERO
var _hull := Node3D.new()
var _sail := MeshInstance3D.new()
var _boom := Node3D.new()
var _other := Node3D.new()
var _wedge := MeshInstance3D.new()
var _arrow := Node3D.new()
var _buoys: Array[Node3D] = []
var _rings: Array[MeshInstance3D] = []
var _finish: Node3D
var _streaks: MultiMeshInstance3D
var _wake: MultiMeshInstance3D
var _wave: MultiMeshInstance3D
var _patches: MultiMeshInstance3D
var _stones := Node3D.new()
var _seen := PackedVector3Array()  # of every streak: place and length
var _mark := 0
var _marked := 0.0
var _white := Ui.lit(Color.WHITE)
var _bright := Ui.paint(Ui.ACCENT)
var _dim := Ui.paint(Color(0.3, 0.3, 0.3))
var _bar := Control.new()
var _font: Font


func _ready() -> void:
	hud.setup(self, "into_wind", "Into the Wind", "Steer in a zigzag against the wind")
	_font = hud.title.get_theme_font(&"font")
	Ui.light_scene(self)
	add_child(_tilt)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 42.0
	_camera.rotation.x = -1.05
	add_child(_camera)
	_wave = _many(Vector3(0.5, 0.01, 0.06), 26 * 34, Ui.paint(Color(0.17, 0.17, 0.17)))
	_patches = _many(Vector3(1, 0.01, 1), 6, Ui.paint(Color(0.13, 0.13, 0.13)))
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.55
	disc.height = 0.01
	disc.radial_segments = 28
	disc.rings = 1
	_patches.multimesh.mesh = disc
	_wake = _many(Vector3(0.16, 0.01, 0.16), WAKE, Ui.paint(Color(0.55, 0.55, 0.55)))
	_streaks = _many(Vector3(0.05, 0.02, 1.0), STREAKS, Ui.paint(Color(0.42, 0.42, 0.42)))
	_buoyant = _many(Vector3.ONE, FLOATS + 2, _white)
	var drum := CylinderMesh.new()
	drum.top_radius = 0.3
	drum.bottom_radius = 0.3
	drum.height = 0.4
	drum.radial_segments = 12
	drum.rings = 1
	_buoyant.multimesh.mesh = drum
	_make_boat()
	add_child(_stones)
	for i in 3:
		var buoy := Node3D.new()
		var body := _solid(0.0, 0.5, 1.5, _white)
		body.position.y = 0.75
		buoy.add_child(body)
		var ring := MeshInstance3D.new()
		ring.mesh = TorusMesh.new()
		ring.mesh.inner_radius = REACH - 0.1
		ring.mesh.outer_radius = REACH
		ring.mesh.rings = 40
		ring.mesh.ring_segments = 4
		buoy.add_child(ring)
		_rings.append(ring)
		add_child(buoy)
		_buoys.append(buoy)
	_finish = Node3D.new()
	for i in 14:
		var tile := Ui.block(Vector3(0.6, 0.02, 0.6), _white)
		tile.position = Vector3((i % 7 - 3) * 1.2 + (i / 7) * 0.6, 0, (i / 7) * 0.6)
		_finish.add_child(tile)
	add_child(_finish)
	_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	hud.add_child(_bar)
	hud.move_child(_bar, 0)
	hud.next.connect(func() -> void: open_level(level + 1))
	open_level(Save.best("into_wind") + 1)


func _many(size: Vector3, count: int, paint: Material) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = size
	node.multimesh.mesh = box
	node.multimesh.instance_count = count
	node.material_override = paint
	add_child(node)
	return node


func _solid(top: float, bottom: float, high: float, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = high
	shape.radial_segments = 14
	shape.rings = 1
	node.mesh = shape
	node.material_override = paint
	return node


## A flat outline with its bow at the top, drawn as a prism.
func _shape(points: PackedVector2Array, high: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := points.size()
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		var low := [Vector3(a.x * 0.75, 0, -a.y * 0.9), Vector3(b.x * 0.75, 0, -b.y * 0.9)]
		var top := [Vector3(a.x, high, -a.y), Vector3(b.x, high, -b.y)]
		for corner in [low[0], top[0], top[1], low[0], top[1], low[1], Vector3(0, high, 0), top[1], top[0]]:
			tool.add_vertex(corner)
	tool.generate_normals()
	return tool.commit()


func _make_boat() -> void:
	var outline := PackedVector2Array([Vector2(0, 1.05), Vector2(0.3, 0.55), Vector2(0.42, 0.0), Vector2(0.34, -0.8), Vector2(-0.34, -0.8), Vector2(-0.42, 0.0), Vector2(-0.3, 0.55)])
	var hull := MeshInstance3D.new()
	hull.mesh = _shape(outline, 0.4)
	hull.material_override = Ui.lit(Color.WHITE)
	hull.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hull.add_child(hull)
	var mast := _solid(0.04, 0.05, 2.3, _white)
	mast.position = Vector3(0, 1.5, -0.3)
	_hull.add_child(mast)
	_boom.position = Vector3(0, 0.6, -0.3)
	_hull.add_child(_boom)
	_sail.material_override = Ui.lit(Ui.ACCENT)
	_sail.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sail.mesh = _make_sail()
	_boom.add_child(_sail)
	add_child(_hull)
	# The other boat is only an outline with dots.
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var bar := Ui.block(Vector3(0.09, 0.05, a.distance_to(b) + 0.05), Ui.paint(Color(0.8, 0.8, 0.8)))
		var middle := (a + b) / 2.0
		bar.position = Vector3(middle.x, 0.1, -middle.y)
		bar.rotation.y = -(b - a).angle_to(Vector2.UP) + PI
		bar.rotation.y = atan2(b.x - a.x, -(b.y - a.y))
		_other.add_child(bar)
	add_child(_other)
	# The faint fan ahead: the sail does not work in there.
	var fan := SurfaceTool.new()
	fan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		for spot in [Vector3.ZERO, Vector3(sin(_fan(i)), 0, -cos(_fan(i))) * 3.6, Vector3(sin(_fan(i + 1)), 0, -cos(_fan(i + 1))) * 3.6]:
			fan.add_vertex(spot)
	_wedge.mesh = fan.commit()
	_wedge.material_override = Ui.paint(Color(0.24, 0.24, 0.24))
	_wedge.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(_wedge)
	for turn in [-0.6, 0.6]:
		var bar := Ui.block(Vector3(0.18, 0.05, 0.85), _bright)
		bar.rotation.y = turn
		bar.position = Vector3(sin(turn) * 0.42, 0.12, -2.4 + 0.35)
		_arrow.add_child(bar)
	add_child(_arrow)


func _fan(i: int) -> float:
	return lerpf(-Boat.DEAD, Boat.DEAD, i / 10.0)


## A three-cornered sail with a belly to one side.
func _make_sail() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 5
	for row in rows:
		for part in 5:
			var spots := []
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var up := float(row + corner.y) / rows
				var back := float(part + corner.x) / 5.0
				spots.append(Vector3(sin(back * PI) * 0.36 * (1.0 - up * 0.7), up * 1.95, back * 1.25 * (1.0 - up)))
			for i in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(spots[i])
	tool.generate_normals()
	return tool.commit()


func open_level(number: int) -> void:
	level = number
	score = level
	_lay()
	_ghost.clear()
	_mine = false
	var pilot := Boat.new()
	pace_time = _sail_ghost(pilot)
	restart()


func _lay() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 1013 + 7
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var far := minf(1.1 + level * 0.03, 1.5)
	goals = [
		Vector2(side * rng.randf_range(1.0, 4.0), rng.randf_range(20.0, 24.0) * far),
		Vector2(-side * rng.randf_range(5.0, 8.0), rng.randf_range(27.0, 32.0) * far),
		Vector2(side * rng.randf_range(4.0, 8.0), rng.randf_range(11.0, 15.0) * far)]
	goals.append(Vector2(0, 1.0))
	rocks.clear()
	for go in 60:
		if rocks.size() >= clampi(level - 2, 0, 7):
			break
		var rock := {"at": Vector2(rng.randf_range(-9.0, 9.0), rng.randf_range(6.0, goals[1].y)), "size": rng.randf_range(0.8, 1.5)}
		var free := true
		for goal in goals:
			free = free and goal.distance_to(rock.at) > REACH + 2.6
		for other in rocks:
			free = free and other.at.distance_to(rock.at) > 5.0
		if free:
			rocks.append(rock)
	# Floats lie in rows along the slanted lines that a zigzag follows.
	floats.clear()
	for go in 60:
		if floats.size() >= FLOATS:
			break
		var from := Vector2(rng.randf_range(-7.0, 7.0), 4.0 + (goals[1].y - 5.0) * floats.size() / FLOATS)
		var lean := 1.0 if rng.randf() < 0.5 else -1.0
		for i in 2:
			var spot := from + Vector2(sin(Boat.TACK) * lean, cos(Boat.TACK)) * i * 1.8
			var free := true
			for rock in rocks:
				free = free and rock.at.distance_to(spot) > rock.size + 1.4
			if free:
				floats.append({"at": spot, "taken": false})
	gusts.clear()
	for i in 0 if level < 2 else 5:
		gusts.append({"from": Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(0.0, 42.0)), "at": Vector2.ZERO, "size": rng.randf_range(2.6, 3.8)})
	for old in _stones.get_children():
		old.queue_free()
	for rock in rocks:
		var stone := _solid(rock.size * 0.55, rock.size, 1.1, Ui.lit(Color(0.7, 0.7, 0.7)))
		stone.position = Vector3(rock.at.x, 0.45, -rock.at.y)
		stone.rotation.y = rock.at.x
		_stones.add_child(stone)
	for i in 3:
		_buoys[i].position = Vector3(goals[i].x, 0, -goals[i].y)
	_finish.position = Vector3(0, 0, -goals[3].y)


## The first boat to beat: a good sailor held back a little, less each race.
func _sail_ghost(pilot: RefCounted) -> float:
	var skill := minf(0.5 + level * 0.03, 0.92)
	var time := 0.0
	var next := 0
	pilot.way = 0.9
	pilot.speed = 2.0
	while time < LONGEST:
		_blow(time)
		if int(time * 30.0 + 0.5) % 3 == 0:
			_ghost.append(Vector3(pilot.at.x, pilot.at.y, pilot.way))
		pilot.sail(1.0 / 30, pilot.helm(goals[next], rocks), _wind(pilot.at) * skill)
		pilot.knock(rocks)
		time += 1.0 / 30
		if _there(next, pilot.at):
			next += 1
			if next == goals.size():
				return time
	return LONGEST


func _there(number: int, place: Vector2) -> bool:
	if number == 3:
		return place.y < goals[3].y + 0.5 and absf(place.x) < 4.6
	return place.distance_to(goals[number]) < REACH


func _blow(time: float) -> void:
	for gust in gusts:
		gust.at = Vector2(gust.from.x, fposmod(gust.from.y - time * 1.1, 42.0) - 2.0)


func _wind(place: Vector2) -> float:
	for gust in gusts:
		if place.distance_to(gust.at) < gust.size:
			return GUST
	return 1.0


func restart() -> void:
	boat.at = Vector2.ZERO
	boat.way = 0.9
	boat.speed = 2.0
	boat.side = 1.0
	clock = 0.0
	rounded = 0
	over = false
	won = false
	bumps = 0
	in_gust = false
	_track.clear()
	for one in floats:
		one.taken = false
	_side = 1.0
	_kept = 0.0
	_flap = 0.0
	_told_dead = false
	_behind = false
	_smooth = 0.0
	_heel = 0.0
	_look = Vector2(0, 3)
	_blow(0.0)
	_tilt.calibrate()
	_seen.resize(STREAKS)
	for i in STREAKS:
		_seen[i] = Vector3(randf_range(-9, 9), randf_range(-8, 14), randf_range(0.6, 1.5))
	for i in 26 * 34:
		_wave.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3((i % 26 - 12.5) * 1.9 + (i / 26 % 2) * 0.95, -0.02, 14.0 - (i / 26) * 1.9)))
	for i in WAKE:
		_wake.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -50, 0)))
	hud.message.text = "Race %d" % level
	hud.show_hint("Steer in a zigzag against the wind" if level < 3 else ("Mind the rocks" if level == 3 else "Grey water has more wind"), 7.0 if level > 1 else 9999.0)
	if level == 2:
		hud.show_hint("Grey water has more wind", 7.0)
	refresh()


func advance(delta: float, steer := 0.0) -> void:
	if over:
		return
	if clock >= _track.size() * EVERY - 0.0001:
		_track.append(Vector3(boat.at.x, boat.at.y, boat.way))
	clock += delta
	_blow(clock)
	var wind := _wind(boat.at)
	if (wind > 1.0) != in_gust:
		in_gust = wind > 1.0
		if in_gust:
			hud.play("whoosh", 1.2)
	var old := boat.at
	boat.sail(delta, steer, wind)
	_heel = lerpf(_heel, Boat.filled(boat.way) * wind * signf(boat.way), minf(1.0, delta * 5.0))
	_turned()
	for one in floats:
		if not one.taken and one.at.distance_squared_to(boat.at) < 1.2:
			one.taken = true
			boat.speed = minf(boat.speed + PUSH, Boat.FAST * 1.5)
			hud.play("good", 1.2)
			hud.buzz(10)
			hud.burst(_spot(one.at), Color.WHITE, 10)
	if boat.knock(rocks) > 1.2:
		bumps += 1
		hud.play("hit")
		hud.shake(8.0)
		hud.buzz(30)
		hud.burst(_spot(boat.at), Color.WHITE, 14)
	# The sea ends in a soft edge that turns the boat back.
	if absf(boat.at.x) > 14.0:
		boat.at.x = clampf(boat.at.x, -14.0, 14.0)
	boat.at.y = clampf(boat.at.y, -7.0, goals[1].y + 11.0)
	if Boat.filled(boat.way) == 0.0:
		_flap += delta
		if _flap > 1.6 and not _told_dead:
			_told_dead = true
			hud.play("tap", 0.6)
			hud.show_hint("No wind in the sail: turn away", 4.0)
	else:
		_flap = 0.0
		_told_dead = false
	if _there(rounded, boat.at):
		_round()
	elif clock > LONGEST:
		_lose()


## A quick turn through the wind keeps the speed, and is told so.
func _turned() -> void:
	if Boat.filled(boat.way) == 0.0:
		if _kept == 0.0:
			_kept = maxf(boat.speed, 0.1)
		return
	if _kept > 0.0 and absf(boat.way) < PI / 2.0 and signf(boat.way) != _side and clock > 1.0:
		if boat.speed > _kept * 0.62:
			boat.speed += 0.5
			hud.play("tick", 1.3)
			hud.show_hint("Quick turn!", 1.5)
	_kept = 0.0
	_side = signf(boat.way)


func _round() -> void:
	rounded += 1
	if rounded < goals.size():
		var ahead := _ghost_done(rounded - 1) - clock
		hud.play("great" if ahead > 0.0 else "good", 0.9 + rounded * 0.08)
		hud.buzz(20)
		hud.burst(_spot(goals[rounded - 1]), Ui.ACCENT, 24)
		var words := ("%.1f s ahead" % ahead) if ahead >= 0.0 else ("%.1f s behind" % -ahead)
		hud.show_hint(words + (": now the finish" if rounded == 3 else ""), 3.5)
		return
	if clock > pace_time:
		_lose()
		return
	over = true
	won = true
	var before := pace_time
	hud.burst(_spot(boat.at), Ui.ACCENT, 40)
	hud.cleared(level, "New best" if _mine else "You won", "%.1f s, %.1f s ahead" % [clock, before - clock])
	# From now on this run is the boat to beat.
	_ghost = _track.duplicate()
	_ghost.append(Vector3(boat.at.x, boat.at.y, boat.way))
	pace_time = clock
	_mine = true


func _lose() -> void:
	over = true
	if clock > LONGEST:
		hud.finish_match("Too slow", "Steer beside the grey fan, not into it", true)
	else:
		hud.finish_match("Second", "%.1f s behind %s" % [clock - pace_time, "your best" if _mine else "the other boat"], true)


## When the ghost was at a buoy.
func _ghost_done(number: int) -> float:
	var next := 0
	for i in _ghost.size():
		if _there(next, Vector2(_ghost[i].x, _ghost[i].y)):
			if next == number:
				return i * EVERY
			next += 1
	return pace_time


func told() -> String:
	return "%s %ds of %d b%d" % ["won" if won else "lost", clock, pace_time, bumps]


func _spot(place: Vector2) -> Vector2:
	return _camera.unproject_position(Vector3(place.x, 0.6, -place.y))


func _process(delta: float) -> void:
	_smooth += (_tilt.value.x - _smooth) * minf(1.0, delta * 14.0)
	advance(minf(delta, 0.033), _smooth)
	# Streaks of wind run down the screen, faster in a gust.
	for i in STREAKS:
		var streak := _seen[i]
		streak.y -= delta * (7.0 + streak.z * 3.0)
		var from := _look + Vector2(streak.x, streak.y)
		if streak.y < -9.0:
			streak = Vector3(randf_range(-9, 9), 15.0, randf_range(0.6, 1.5))
		_seen[i] = streak
		_streaks.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1, 1, streak.z)), Vector3(from.x, 1.2, -from.y)))
	refresh(delta)


func refresh(delta := 1.0) -> void:
	_look = _look.lerp(boat.at + Vector2(0, 3.0), minf(1.0, delta * 4.0))
	_camera.position = Vector3(_look.x, 17.0, -_look.y + 9.6)
	_hull.position = Vector3(boat.at.x, 0, -boat.at.y)
	_hull.rotation = Vector3(0, -boat.way, 0)
	_hull.rotate_object_local(Vector3.FORWARD, _heel * 0.32)
	var full := Boat.filled(boat.way)
	var off := wrapf(boat.way, -PI, PI)
	# The boom swings out away from the wind, and flaps in the dead zone.
	var out := -signf(off) * lerpf(0.25, 1.35, clampf((absf(off) - 0.6) / 2.2, 0.0, 1.0))
	if full == 0.0:
		out = sin(clock * 24.0) * 0.35 + off
	_boom.rotation.y = lerp_angle(_boom.rotation.y, -out, minf(1.0, delta * 8.0))
	_sail.scale.x = (signf(off) if full > 0.0 else sin(clock * 30.0) * 0.4) * maxf(full, 0.15) * -1.0
	var beat := int(clock / EVERY)
	_other.visible = beat < _ghost.size()
	if _other.visible:
		var place := _ghost[beat]
		if beat + 1 < _ghost.size():
			var part := clock / EVERY - beat
			place = Vector3(lerpf(place.x, _ghost[beat + 1].x, part), lerpf(place.y, _ghost[beat + 1].y, part), lerp_angle(place.z, _ghost[beat + 1].z, part))
		_other.position = Vector3(place.x, 0, -place.y)
		_other.rotation.y = -place.z
	_wedge.position = _hull.position + Vector3(0, -0.01, 0)
	for i in 3:
		_rings[i].material_override = _bright if i == rounded else _dim
		_buoys[i].get_child(0).material_override = _bright if i == rounded else _white
	var goal := goals[mini(rounded, 3)]
	if rounded == 3:
		goal.x = clampf(boat.at.x, -3.5, 3.5)
	var to := goal - boat.at
	_arrow.visible = to.length() > 3.4 and not over
	_arrow.position = _hull.position
	_arrow.rotation.y = -atan2(to.x, to.y)
	for i in 6:
		var spot := Transform3D(Basis(), Vector3(0, -50, 0))
		if i < gusts.size():
			spot = Transform3D(Basis(Vector3.UP, 0.3).scaled(Vector3(gusts[i].size * 1.8, 1, gusts[i].size * 1.8)), Vector3(gusts[i].at.x, -0.03, -gusts[i].at.y))
		_patches.multimesh.set_instance_transform(i, spot)
	for i in _buoyant.multimesh.instance_count:
		var spot := Vector3(0, -50, 0)
		if i < floats.size() and not floats[i].taken:
			spot = Vector3(floats[i].at.x, 0.15 + sin(clock * 3.0 + i) * 0.06, -floats[i].at.y)
		_buoyant.multimesh.set_instance_transform(i, Transform3D(Basis(), spot))
	if clock - _marked > 0.09 or clock < _marked:
		_marked = clock
		var back := boat.at - boat.heading() * 0.9
		_wake.multimesh.set_instance_transform(_mark, Transform3D(Basis.from_scale(Vector3.ONE * (0.4 + boat.speed * 0.2)), Vector3(back.x, 0.0, -back.y)))
		_mark = (_mark + 1) % WAKE
	_bar.queue_redraw()


## Dark bands behind the words, the clock, and the sail as a gauge.
func _draw_bar() -> void:
	var wide := _bar.size.x
	_bar.draw_rect(Rect2(0, 0, wide, hud.area().position.y - 8.0), Color(0, 0, 0, 0.8))
	_bar.draw_rect(Rect2(0, hud.area().end.y + 8.0, wide, _bar.size.y), Color(0, 0, 0, 0.8))
	var text := "%.1f s" % clock
	var long := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	_bar.draw_string(_font, Vector2(wide - long - 28.0, 72.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
	var rest := "Beat %.1f" % pace_time
	long = _font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	_bar.draw_string(_font, Vector2(wide - long - 28.0, 116.0), rest, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.7, 0.7, 0.7))
