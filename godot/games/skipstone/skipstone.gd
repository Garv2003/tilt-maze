extends Node3D
## Skipstone: throw a stone over a lake and tap each time it meets the water.
## Good taps keep its speed. Three throws, each worth skips times metres. The
## open water is safe; the hoops add skips but have rocks beside them.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const THROWS := 3
const GRAVITY := 9.0
const PERFECT := 0.055  # seconds either side of the touch
const GOOD := 0.12
const ROUGH := 0.24
const LATE := 0.13  # the stone waits this long for a late tap
const SINK := 5.5  # slower than this and it goes under
const HOOP_SKIPS := 3
const TURN := 0.3  # how much of the pull's angle reaches the stone
const ROWS := 26
const ROW_GAP := 3.0

enum { AIM, FLY, TOUCH, DONE }


## The shared aim turns too fast for exact shots on a keyboard.
class FineAim extends "res://shared/aim.gd":
	func _process(delta: float) -> void:
		var turn := Input.get_axis("ui_left", "ui_right")
		var power := Input.get_axis("ui_down", "ui_up")
		if not enabled or _finger != -1 or (turn == 0.0 and power == 0.0):
			return
		var length := clampf(_keys.length() + power * delta * 0.7, 0.15, 1.0)
		var angle := clampf(_keys.angle() + turn * delta * 0.7, -PI / 2.0 - 0.9, -PI / 2.0 + 0.9)
		_keys = Vector2.from_angle(angle) * length
		pull = _keys


var rng := RandomNumberGenerator.new()
var score := 0
var throw_number := 0
var over := false
var state := AIM
var skips := 0
var hop := 0  # touches so far, tapped or not
var far := 0.0  # metres from the shore
var speed := 0.0
var bearing := 0.0
var streak := 0
## Each is {far, side, wide, passed}. All hoops lie on one line from the shore.
var hoops: Array[Dictionary] = []
var rocks: Array[Dictionary] = []
var hoop_bearing := 0.0

var hud := Hud.new()

var _aim := FineAim.new()
var _clock := 0.0
var _high := 0.0
var _rise := 0.0
var _touch_at := 0.0  # clock time of the coming touch
var _tapped := 9.0  # how far off the tap was, 9 for no tap yet
var _spent := false  # tapped much too early
var _power := 0.0
var _missed := 0  # touches without a tap in a row
var _pause := 0.0
var _since := 9.0  # since the last touch

var _camera := Camera3D.new()
var _stone := Node3D.new()
var _ring: MeshInstance3D
var _shade: MeshInstance3D
var _rows: Array[MeshInstance3D] = []
var _ripples: Array[MeshInstance3D] = []
var _ripple_age := PackedFloat32Array([9, 9, 9, 9, 9])
var _next_ripple := 0
var _hoop_nodes: Array[MeshInstance3D] = []
var _rock_nodes: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []
var _word := Ui.label("", 44)
var _word_age := 9.0


func _ready() -> void:
	hud.setup(self, "skipstone", "SKIPSTONE", "PULL BACK AND LET GO")
	hud.add_child(_word)
	_aim.released.connect(throw)
	add_child(_aim)
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 46.0
	add_child(_camera)
	_build()
	restart()


func _build() -> void:
	# Three patterns of broken lines make the water.
	var pattern := RandomNumberGenerator.new()
	pattern.seed = 4
	var sheets: Array[ArrayMesh] = []
	for each in 3:
		var points := PackedVector3Array()
		var x := -42.0
		while x < 42.0:
			var length := pattern.randf_range(1.2, 5.0)
			for corner in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				points.append(Vector3(x + corner[0] * length, 0, corner[1] * 0.16))
			x += length + pattern.randf_range(1.5, 5.0)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		var sheet := ArrayMesh.new()
		sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		sheets.append(sheet)
	for i in ROWS:
		var row := MeshInstance3D.new()
		row.mesh = sheets[i % 3]
		var paint := Ui.paint(Color.WHITE)
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		row.material_override = paint
		add_child(row)
		_rows.append(row)

	var body := Ui.ball(0.34, Ui.lit(Ui.ACCENT))
	body.scale.y = 0.4
	_stone.add_child(body)
	body.add_child(Ui.ball(0.39, _rim()))
	var mark := Ui.block(Vector3(0.36, 0.02, 0.08), Ui.paint(Color.BLACK))
	mark.position = Vector3(0.1, 0.135, 0)
	_stone.add_child(mark)
	add_child(_stone)

	_shade = _torus(0.0, 0.3, Color(0.4, 0.4, 0.4))
	_ring = _torus(0.86, 1.0, Color.WHITE)
	for i in 5:
		_ripples.append(_torus(0.93, 1.0, Color(0.6, 0.6, 0.6)))
	var black := _rim()
	for i in 5:
		var hoop := _torus(0.84, 1.0, Ui.ACCENT)
		hoop.rotation.x = PI / 2.0
		_hoop_nodes.append(hoop)
		var edge := MeshInstance3D.new()
		edge.mesh = TorusMesh.new()
		edge.mesh.inner_radius = 0.79
		edge.mesh.outer_radius = 1.05
		edge.mesh.rings = 28
		edge.mesh.ring_segments = 6
		edge.material_override = black
		hoop.add_child(edge)
	var stone_paint := Ui.lit(Color.WHITE)
	for i in 8:
		var rock := MeshInstance3D.new()
		var shape := SphereMesh.new()
		shape.radial_segments = 6
		shape.rings = 3
		shape.radius = 0.9
		shape.height = 2.0
		rock.mesh = shape
		rock.material_override = stone_paint
		add_child(rock)
		_rock_nodes.append(rock)
	var white := Ui.paint(Color.WHITE)
	for i in 14:
		var dot := Ui.block(Vector3(0.14, 0.02, 0.5), white)
		add_child(dot)
		_dots.append(dot)


func _torus(inner: float, outer: float, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(inner, 0.01)
	mesh.outer_radius = outer
	mesh.rings = 28
	mesh.ring_segments = 6
	node.mesh = mesh
	node.material_override = Ui.paint(color)
	add_child(node)
	return node


## A slightly larger black shell seen from inside, so the accent keeps an edge.
static func _rim() -> StandardMaterial3D:
	var black := Ui.paint(Color.BLACK)
	black.cull_mode = BaseMaterial3D.CULL_FRONT
	return black


func restart() -> void:
	score = 0
	throw_number = 0
	over = false
	hud.score(0)
	_ready_stone()
	refresh()


func _ready_stone() -> void:
	throw_number += 1
	state = AIM
	skips = 0
	hop = 0
	far = 0.0
	speed = 0.0
	bearing = 0.0
	streak = 0
	_missed = 0
	_high = 0.7
	_since = 9.0
	_word_age = 9.0
	_ripple_age.fill(9.0)
	_lay_hoops()
	_title()
	if throw_number > 1:
		hud.show_hint("PULL BACK AND LET GO", 4.0)


func _title() -> void:
	hud.title.text = "Throw %d of %d   %d skips   %d m" % [throw_number, THROWS, skips, int(far)]
	hud.message.text = str(score + worth())


func _lay_hoops() -> void:
	hoops.clear()
	rocks.clear()
	hoop_bearing = deg_to_rad(rng.randf_range(5.0, 11.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
	var at := 24.0
	for i in 5:
		at += rng.randf_range(20.0, 30.0)
		hoops.append({"far": at, "side": tan(hoop_bearing) * at, "wide": 1.5 + at * 0.012, "passed": false})
	for i in 4:
		for side in [-1.0, 1.0]:
			var mid: float = (hoops[i].far + hoops[i + 1].far) / 2.0 + side * 3.0
			rocks.append({"far": mid, "side": tan(hoop_bearing) * mid + side * (3.0 + mid * 0.012), "passed": false})


## Height of the water. It gets rougher further out.
func water(at: float, time: float) -> float:
	var rough := clampf((at - 25.0) * 0.004, 0.0, 0.42)
	return rough * sin(at * 0.42 + time * 1.7)


## `pull` points where the stone goes; its length 0..1 is the power.
func throw(pull: Vector2) -> void:
	if state != AIM or over:
		return
	bearing = clampf(wrapf(pull.angle() + PI / 2.0, -PI, PI), -0.9, 0.9) * TURN
	_power = pull.length()
	speed = lerpf(13.0, 23.0, _power)
	state = FLY
	_rise = 2.0
	_plan_touch()
	hud.play("whoosh", 0.8 + _power * 0.5)
	hud.buzz()
	hud.show_hint("TAP WHEN IT TOUCHES THE WATER", 5.0)


## Seconds a hop lasts. Later hops, and hard throws, are quicker.
func hop_time() -> float:
	return maxf(0.94 - hop * 0.018 - _power * 0.12, 0.44)


## Finds when this hop comes down on the moving water.
func _plan_touch() -> void:
	var time := 0.05
	while time < 2.5:
		var high := _high + _rise * time - GRAVITY * time * time / 2.0
		if high <= water(far + speed * time, _clock + time):
			break
		time += 0.004
	_touch_at = _clock + time
	_tapped = 9.0
	_spent = false


func touch_in() -> float:
	return _touch_at - _clock


func tap() -> void:
	if over or (state != FLY and state != TOUCH) or _tapped < 9.0 or _spent:
		return
	# A second press straight after a touch belongs to that touch.
	if state == FLY and _since < 0.14:
		return
	var off := touch_in()
	if off > ROUGH:
		_spent = true
		streak = 0
		_say("TOO EARLY")
		hud.play("bad", 1.5)
		return
	_tapped = off
	hud.play("tick")
	if state == TOUCH:
		_skip()


func advance(delta: float) -> void:
	_clock += delta
	_since += delta
	_word_age += delta
	for i in _ripple_age.size():
		_ripple_age[i] += delta
	if over or state == AIM:
		return
	if state == DONE:
		_high -= delta * 1.2
		_pause -= delta
		if _pause <= 0.0:
			if throw_number >= THROWS:
				over = true
				hud.finish(score)
			else:
				_ready_stone()
		return
	var before := far
	far += speed * delta * (0.6 if state == TOUCH else 1.0)
	_pass(before)
	if state == FLY:
		_rise -= GRAVITY * delta
		_high += _rise * delta
		if _clock >= _touch_at:
			_high = water(far, _clock)
			_ripple()
			if _tapped < 9.0 or _spent:
				_skip()
			else:
				state = TOUCH
	else:
		_high = water(far, _clock)
		if touch_in() < -LATE:
			_skip()


## The stone leaves the water again, as fast as the tap was good.
func _skip() -> void:
	var off := absf(_tapped)
	var kept := 0.5
	hop += 1
	_since = 0.0
	if _spent or off > ROUGH:
		streak = 0
		_missed += 1
		hud.play("hit", 0.8)
		_say("MISSED")
	else:
		_missed = 0
		skips += 1
		if off <= PERFECT:
			kept = 0.985
			streak += 1
			_say("PERFECT" if streak < 3 else "PERFECT x%d" % streak)
			hud.play("good", 1.0 + minf(streak, 14) * 0.07)
			hud.burst(_screen(), Color.WHITE, 8 + mini(streak, 8))
			hud.buzz(16)
		elif off <= GOOD:
			kept = 0.91
			streak = 0
			_say("GOOD")
			hud.play("tap", 1.1)
			hud.buzz()
		else:
			kept = 0.8
			streak = 0
			_say("EARLY" if _tapped > 0.0 else "LATE")
			hud.play("tap", 0.8)
	speed *= kept - hop * 0.0022
	if speed < SINK or _missed >= 2:
		_go_under()
		return
	state = FLY
	_high = water(far, _clock)
	_rise = GRAVITY * hop_time() / 2.0
	_plan_touch()
	_title()


func _pass(before: float) -> void:
	for hoop in hoops:
		if not hoop.passed and before < hoop.far and far >= hoop.far:
			hoop.passed = true
			if absf(side_at(hoop.far) - hoop.side) < hoop.wide:
				skips += HOOP_SKIPS
				_say("HOOP  +%d SKIPS" % HOOP_SKIPS)
				hud.play("great")
				hud.burst(_screen(), Ui.ACCENT, 22)
				hud.buzz(25)
				_title()
	for rock in rocks:
		if not rock.passed and before < rock.far and far >= rock.far:
			rock.passed = true
			if absf(side_at(rock.far) - rock.side) < 1.0:
				speed = maxf(speed * 0.6, SINK)
				streak = 0
				_say("ROCK")
				hud.play("hit", 0.6)
				hud.shake(12)
				hud.buzz(40)
				if state == FLY:
					_plan_touch()


func side_at(distance: float) -> float:
	return tan(bearing) * distance


func worth() -> int:
	return skips * int(far)


func _go_under() -> void:
	state = DONE
	_pause = 2.2
	_title()
	score += worth()
	hud.score(score)
	hud.play("whoosh", 0.6)
	hud.burst(_screen(), Color.WHITE, 26)
	_ripple()
	_say("%d x %d M = %d" % [skips, int(far), worth()])
	_word_age = -1.4


func _say(text: String) -> void:
	_word.text = Ui.sentence(text)
	_word_age = 0.0


func _ripple() -> void:
	_ripple_age[_next_ripple] = 0.0
	_ripples[_next_ripple].position = Vector3(side_at(far), water(far, _clock), -far)
	_next_ripple = (_next_ripple + 1) % _ripples.size()


func _screen() -> Vector2:
	return _camera.unproject_position(Vector3(side_at(far), _high, -far))


func _process(delta: float) -> void:
	_aim.enabled = state == AIM and not over
	advance(minf(delta, 0.033))
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if Ui.is_tap(event) and state != AIM:
		tap()


func refresh() -> void:
	var x := side_at(far)
	var facing := bearing
	if state == AIM:
		facing = clampf(wrapf(_aim.pull.angle() + PI / 2.0, -PI, PI), -0.9, 0.9) * TURN if _aim.pull != Vector2.ZERO else 0.0
	_camera.position = Vector3(x - sin(bearing) * 6.0, 3.3, -far + 6.6)
	_camera.look_at(Vector3(x + sin(bearing) * 6.0, 0.9, -far - 5.0))
	_stone.position = Vector3(x, _high + 0.12, -far)
	_stone.rotation.y = _clock * 14.0 if state != AIM else 0.0
	_stone.visible = _high > -1.0

	# The ring closes in on the stone and meets it at the touch.
	var left := clampf(touch_in(), 0.0, 1.0)
	_ring.visible = state == FLY or state == TOUCH
	var level := water(far, _clock)
	_ring.position = Vector3(x, level + 0.03, -far)
	var size := 0.5 + left * 3.2
	_ring.scale = Vector3(size, 0.4, size)
	_ring.material_override.albedo_color = Ui.DIM if _spent else Color.WHITE
	_shade.visible = _ring.visible
	_shade.position = Vector3(x, level, -far)
	_shade.scale = Vector3(1, 0.1, 1)

	var first := floorf((far - 6.0) / ROW_GAP)
	for i in ROWS:
		var number := first + posmod(i - int(first), ROWS)
		var at := number * ROW_GAP
		_rows[i].position = Vector3(snappedf(x, 1.0) + fmod(number * 7.3, 9.0), water(at, _clock), -at)
		var near := clampf(1.0 - (at - far) / (ROWS * ROW_GAP), 0.0, 1.0)
		var light := 0.62 * near * near + 0.03
		_rows[i].material_override.albedo_color = Color(light, light, light)

	for i in _ripples.size():
		var age := _ripple_age[i]
		_ripples[i].visible = age < 0.5
		var wide := 0.4 + age * 3.4
		_ripples[i].scale = Vector3(wide, 0.3, wide)
	for i in hoops.size():
		var hoop := hoops[i]
		var node := _hoop_nodes[i]
		node.visible = not hoop.passed and hoop.far - far < 95.0
		node.scale = Vector3.ONE * (hoop.wide + 0.1)
		node.position = Vector3(hoop.side, 0.5 + water(hoop.far, _clock), -hoop.far)
	for i in rocks.size():
		var rock := rocks[i]
		_rock_nodes[i].visible = far < rock.far + 5.0 and rock.far - far < 80.0
		_rock_nodes[i].position = Vector3(rock.side, 0.1, -rock.far)
	var pull := _aim.pull.length() if state == AIM else 0.0
	for i in _dots.size():
		_dots[i].visible = pull >= _aim.LEAST and i < 3 + int(pull * 11.0)
		var out := 1.6 + i * 1.7
		_dots[i].position = Vector3(sin(facing) * out, 0.06, -cos(facing) * out)
		_dots[i].rotation.y = -facing

	var room := hud.area()
	_word.position = Vector2(0, room.position.y + room.size.y * 0.16)
	_word.size = Vector2(room.end.x + 28.0, 60)
	_word.modulate.a = clampf((0.75 - _word_age) * 4.0, 0.0, 1.0)
