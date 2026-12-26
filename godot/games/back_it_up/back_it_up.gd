extends Node3D
## Back It Up: reverse a small truck and its trailer into the bay. The truck
## faces the player, so dragging up drives backwards, up the screen. Dots show
## where the trailer would go.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Tilt := preload("res://shared/tilt.gd")
const Rig := preload("res://games/back_it_up/rig.gd")
const Yard := preload("res://games/back_it_up/yard.gd")

const BACK := 1.6  # fastest, in reverse
const AHEAD := 2.2
const BODY := 0.47
const CLOSE := 0.3  # how exact the trailer has to stand
const STRAIGHT := 0.2
const DOTS := 14
const JOBS := 3  # trailers in one level

var hud := Hud.new()
var level := 1
var score := 0
var rig := Rig.new()
var yard := Yard.new()
var pace := 0.0
var bumps := 0
var pulled := 0.0  # driven forwards so far
var backed := 0.0
var parked := false
var stars := 3
var job := 1
var earned := 0  # stars of the trailers parked already
var done := false  # all of them

var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var _touching := false
var _clear := 0.0  # driven since the last touch
var _folded := 0.0
var _beep := 0.0
var _wait := 0.0
var _camera := Camera3D.new()
var _truck := Node3D.new()
var _trailer := Node3D.new()
var _front: Array[MeshInstance3D] = []
var _things := Node3D.new()
var _bay := Node3D.new()
var _dots := MultiMeshInstance3D.new()
var _stars: Array[MeshInstance3D] = []
var _white := Ui.lit(Color.WHITE)
var _grey := Ui.lit(Color(0.5, 0.5, 0.5))
var _dark := Ui.lit(Color(0.17, 0.17, 0.17))
var _accent := Ui.lit(Ui.ACCENT)
var _black := Ui.paint(Color.BLACK)
var _fill := Ui.paint(Ui.ACCENT.darkened(0.55))
var _bright := Ui.paint(Ui.ACCENT)
var _off := Ui.paint(Color(0.25, 0.25, 0.25))


func _ready() -> void:
	hud.setup(self, "back_it_up", "Back It Up", "Drag up to reverse, sideways to steer")
	Ui.light_scene(self)
	add_child(_tilt)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 36.0
	_camera.position = Vector3(0, 16.5, 7.0)
	add_child(_camera)
	_camera.look_at(Vector3(0, 0, 0.55))
	var size := Yard.HALF * 2.0
	_put(self, Vector3(size.x, 0.05, size.y), Vector3(0, -0.06, 0), Ui.paint(Color(0.09, 0.09, 0.09)))
	for side in [-1.0, 1.0]:
		_put(self, Vector3(0.14, 0.4, size.y), Vector3(side * Yard.HALF.x, 0.1, 0), _grey)
		_put(self, Vector3(size.x, 0.4, 0.14), Vector3(0, 0.1, side * Yard.HALF.y), _grey)
	add_child(_things)
	add_child(_bay)
	# Both point along x, with the hitch at zero.
	_put(_truck, Vector3(2.1, 0.22, 0.9), Vector3(0.7, 0.34, 0), _grey)
	_put(_truck, Vector3(1.0, 0.95, 1.0), Vector3(1.22, 0.9, 0), _accent)
	_put(_truck, Vector3(0.06, 0.4, 0.86), Vector3(1.73, 1.08, 0), _black)
	_put(_truck, Vector3(0.5, 0.06, 0.8), Vector3(1.3, 1.38, 0), _black)
	for side in [-1.0, 1.0]:
		_put(_truck, Vector3(0.5, 0.5, 0.2), Vector3(0, 0.25, side * 0.45), _dark)
		_front.append(_put(_truck, Vector3(0.5, 0.5, 0.2), Vector3(Rig.BASE, 0.25, side * 0.48), _dark))
	_put(_trailer, Vector3(2.6, 0.2, 0.96), Vector3(-1.75, 0.45, 0), _grey)
	_put(_trailer, Vector3(2.5, 0.75, 1.0), Vector3(-1.8, 0.95, 0), _white)
	_put(_trailer, Vector3(0.9, 0.1, 0.16), Vector3(-0.35, 0.42, 0), _grey)
	_put(_trailer, Vector3(0.12, 0.05, 0.9), Vector3(-2.75, 1.35, 0), _black)
	_put(_trailer, Vector3(1.4, 0.05, 0.12), Vector3(-1.9, 1.35, 0), _black)
	for side in [-1.0, 1.0]:
		_put(_trailer, Vector3(0.5, 0.5, 0.2), Vector3(-Rig.TAIL, 0.25, side * 0.46), _dark)
	add_child(_truck)
	add_child(_trailer)
	_dots.multimesh = MultiMesh.new()
	_dots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dots.multimesh.mesh = BoxMesh.new()
	_dots.multimesh.mesh.size = Vector3(0.16, 0.03, 0.16)
	_dots.multimesh.instance_count = DOTS
	_dots.material_override = _bright
	add_child(_dots)
	for i in 3:
		var star := MeshInstance3D.new()
		star.mesh = CylinderMesh.new()
		star.mesh.top_radius = 0.24
		star.mesh.bottom_radius = 0.24
		star.mesh.height = 0.05
		star.mesh.radial_segments = 5
		star.position = Vector3(3.2 + i * 0.6, 0.4, -Yard.HALF.y - 0.75)
		add_child(star)
		_stars.append(star)
	hud.next.connect(func() -> void: open_level(level + 1))
	open_level(Save.best("back_it_up") + 1)


func _put(parent: Node3D, size: Vector3, at: Vector3, paint: Material) -> MeshInstance3D:
	var node := Ui.block(size, paint)
	node.position = at
	parent.add_child(node)
	return node


func open_level(number: int) -> void:
	level = number
	score = level
	job = 1
	earned = 0
	done = false
	_open_yard()


func _open_yard() -> void:
	yard.make(level, job)
	for old in _things.get_children() + _bay.get_children():
		old.queue_free()
	for block in yard.blocks:
		var node := Node3D.new()
		node.position = Vector3(block.at.x, 0, block.at.y)
		node.rotation.y = -block.turn
		if block.kind == 0:
			_put(node, Vector3(block.size.x, 0.8, block.size.y), Vector3(0, 0.4, 0), _white)
			_put(node, Vector3(0.5, 0.02, 0.12), Vector3(0, 0.82, 0), _black)
			_put(node, Vector3(0.12, 0.02, 0.5), Vector3(0, 0.82, 0), _black)
		else:
			_put(node, Vector3(block.size.x, 0.9, block.size.y), Vector3(0, 0.75, 0), _grey)
			_put(node, Vector3(0.45, 0.3, 1.02), Vector3(-0.8, 0.15, 0), _dark)
			for i in 3:
				_put(node, Vector3(0.08, 0.02, 0.8), Vector3(i - 1.0, 1.21, 0), _dark)
		_things.add_child(node)
	_bay.position = Vector3(yard.bay.x, 0, yard.bay.y)
	_bay.rotation.y = -yard.turn
	var long := 3.5
	_put(_bay, Vector3(long, 0.02, yard.wide), Vector3(0.95, -0.02, 0), _fill)
	_put(_bay, Vector3(0.12, 0.1, yard.wide), Vector3(-0.82, 0.03, 0), _bright)
	for side in [-1.0, 1.0]:
		_put(_bay, Vector3(long, 0.03, 0.09), Vector3(0.95, 0.0, side * yard.wide / 2.0), _bright)
	_begin()


## Again: only this trailer, or the whole level once it is over.
func restart() -> void:
	if done:
		open_level(level)
	else:
		_begin()


func _begin() -> void:
	rig.set_to(yard.start)
	pace = 0.0
	bumps = 0
	pulled = 0.0
	backed = 0.0
	parked = false
	_wait = 0.0
	stars = 3
	_smooth = Vector2.ZERO
	_touching = false
	_folded = 0.0
	_beep = 0.0
	_tilt.calibrate()
	hud.message.text = "Day %d: %d of %d" % [level, job, JOBS]
	hud.show_hint("Drag up to reverse, sideways to steer" if level < 3 and job == 1 else "One sweep and no bumps: three stars", 9999.0)
	if level == 1 and job == 2 or level == 2 and job == 1:
		hud.show_hint("The trailer swings the other way", 9999.0)
	refresh()


## steer.x turns the front wheels towards that side of the screen; steer.y
## below zero is reverse.
func advance(delta: float, steer := Vector2.ZERO) -> void:
	if parked:
		_wait -= delta
		if _wait <= 0.0 and not done:
			job += 1
			_open_yard()
		return
	# The truck faces down, so its left is the right of the screen.
	rig.wheels = move_toward(rig.wheels, -clampf(steer.x, -1.0, 1.0) * Rig.TURN, 2.6 * delta)
	var push := 0.0 if absf(steer.y) < 0.12 else clampf(steer.y, -1.0, 1.0)
	pace = move_toward(pace, push * (BACK if push < 0.0 else AHEAD), 5.0 * delta)
	_folded -= delta
	if pace < -0.3:
		_beep -= delta
		if _beep <= 0.0:
			_beep = 0.8
			hud.play("tick", 1.5)
	if absf(pace) < 0.001:
		return
	var before := rig.copy()
	if not rig.roll(pace * delta):
		pace = 0.0
		if _folded <= 0.0:
			hud.play("tap", 0.6)
			hud.show_hint("Folded up! Pull forward to straighten", 4.0)
		_folded = 1.0
		return
	if _hits(before):
		return
	if pace > 0.0:
		var was := pulled
		pulled += pace * delta
		if was < 0.5 and pulled >= 0.5:
			hud.show_hint("Pulling forward costs one star", 3.0)
			_rate()
	else:
		backed -= pace * delta
	_arrive()


func _rate() -> void:
	stars = maxi(1, 3 - bumps - (1 if pulled >= 0.5 else 0))


## Stops at whatever is in the way. Sliding along it costs only one bump.
func _hits(before: RefCounted) -> bool:
	var inside := Yard.HALF - Vector2(BODY, BODY)
	var spots := rig.spots()
	var old: PackedVector2Array = before.spots()
	var hit := false
	var wall := false
	var place := Vector2.ZERO
	for i in spots.size():
		var spot := spots[i]
		if absf(spot.x) > inside.x and absf(spot.x) > absf(old[i].x) or absf(spot.y) > inside.y and absf(spot.y) > absf(old[i].y):
			wall = true
		for block in yard.blocks:
			var gap := Yard.gap(block, spot)
			if gap < BODY and gap < Yard.gap(block, old[i]):
				hit = true
				place = spot
	if not hit and not wall:
		_clear += absf(before.hitch.distance_to(rig.hitch))
		if _clear > 0.3:
			_touching = false
		return false
	rig.set_to(before)
	pace = 0.0
	_clear = 0.0
	if not _touching:
		_touching = true
		if hit:
			bumps += 1
			_rate()
			hud.play("hit")
			hud.shake(8.0)
			hud.buzz(35)
			hud.burst(_camera.unproject_position(Vector3(place.x, 0.5, place.y)), Color.WHITE, 16)
			hud.show_hint("Bump! That costs a star", 3.0)
		else:
			hud.play("tap", 0.7)
	return true


## How the trailer stands in the bay: x to its side, y still to go, z turned.
func off() -> Vector3:
	var from := (rig.axle() - yard.bay).rotated(-yard.turn)
	return Vector3(from.y, from.x, wrapf(rig.trailer - yard.turn, -PI, PI))


func _arrive() -> void:
	var now := off()
	if now.y > 0.06 or now.y < -0.9:
		return
	if absf(now.x) < CLOSE + (yard.wide - 1.6) * 0.4 and absf(now.z) < STRAIGHT:
		parked = true
		pace = 0.0
		var words := ["", "Parked", "Well parked", "Perfect"]
		hud.burst(_camera.unproject_position(Vector3(yard.bay.x, 0.5, yard.bay.y)), Ui.ACCENT, 14 * stars)
		earned += stars
		_wait = 1.1
		if job < JOBS:
			hud.play("great" if stars == 3 else "good")
			hud.buzz(25)
			hud.show_hint("%s: %d of 3 stars" % [words[stars], stars], 3.0)
			return
		done = true
		hud.cleared(level, "Perfect day" if earned == JOBS * 3 else "All parked", "%d of %d stars" % [earned, JOBS * 3])
	elif now.y < -0.25:
		# Against the kerb at the end of the bay.
		if pace < 0.0:
			pace = 0.0
			rig.roll(0.02)
			hud.show_hint("Not straight yet: pull forward", 3.0)


func _process(delta: float) -> void:
	_smooth += (_tilt.value - _smooth) * minf(1.0, delta * 14.0)
	advance(minf(delta, 0.033), _smooth)
	refresh()


func refresh() -> void:
	_truck.position = Vector3(rig.hitch.x, 0, rig.hitch.y)
	_truck.rotation.y = -rig.truck
	_trailer.position = _truck.position
	_trailer.rotation.y = -rig.trailer
	for wheel in _front:
		wheel.rotation.y = -rig.wheels
	for i in 3:
		_stars[i].material_override = _bright if i < stars else _off
	# Where the back of the trailer goes with the wheels as they are.
	var twin := rig.copy()
	var stuck := parked
	for i in DOTS:
		if not stuck:
			for part in 3:
				stuck = stuck or not twin.roll(-0.1)
		var place: Vector2 = twin.tail()
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -twin.trailer), Vector3(place.x, -50.0 if stuck else 0.02, place.y)))
