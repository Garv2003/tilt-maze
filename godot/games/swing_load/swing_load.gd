extends Node3D
## Swing Load: a crane slides by itself with a crate swinging below. Tap to stop
## the crane, tap again to let go. The crate keeps its swing, so it can be thrown.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const DT := 1.0 / 120
const PULL := 15.0
const RAIL := 7.4  # height of the crane
const BED := 1.0  # height of the truck's floor
const CRATE := 1.0
const TRACK := 2.5  # the crane turns round here
const DAMP := 0.42
const LOAD := 3  # crates to fill a truck
const LIVES := 3
const EDGE := 0.12  # this little of a crate has to lie on something
const RIGHT_ON := 0.17
const SEEN := 5.0

enum { SLIDE, STOP, FALL, DRIVE, OVER }

var rng := RandomNumberGenerator.new()
var hud := Hud.new()
var score := 0
var state := SLIDE
var lives := LIVES
var trucks := 0
var truck := 0.0  # middle of the truck
var goal := 0.0
var half := 1.6
var roll := 0.0  # how far the truck creeps to and fro
var rolled := 0.0
var crane := 0.0
var way := 1.0
var pace := 0.0  # speed of the crane now
var angle := 0.0  # of the rope; 0 hangs straight down
var spin := 0.0
var rope := 3.0
var load_at := Vector2.ZERO
var load_speed := Vector2.ZERO
var placed := PackedVector2Array()  # crates on the truck, from its middle
var streak := 0

var _owed := 0.0
var _wait := 0.0
var _swing := 0.0
var _turn := 0.0
var _camera := Camera3D.new()
var _truck := Node3D.new()
var _trolley: MeshInstance3D
var _rope: MeshInstance3D
var _crate: Node3D
var _loaded: Array[Node3D] = []
var _dots := MultiMeshInstance3D.new()
var _bed: MeshInstance3D
var _cab := Node3D.new()
var _wheels: Array[MeshInstance3D] = []
var _hearts: Array[Node3D] = []
var _shadow: MeshInstance3D


func _ready() -> void:
	hud.setup(self, "swing_load", "Swing Load", "Tap to stop, tap again to let go")
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = 34.0
	_camera.position = Vector3(0, 5.4, 15.6)
	add_child(_camera)
	_camera.look_at(Vector3(0, 3.9, 0))
	var white := Ui.lit(Color.WHITE)
	var grey := Ui.lit(Color(0.45, 0.45, 0.45))
	var dark := Ui.lit(Color(0.2, 0.2, 0.2))
	var accent := Ui.lit(Ui.ACCENT)
	var road := Ui.block(Vector3(30, 0.1, 5), Ui.paint(Color(0.11, 0.11, 0.11)))
	road.position.y = -0.05
	add_child(road)
	var rail := Ui.block(Vector3(12, 0.22, 0.4), grey)
	rail.position.y = RAIL + 0.25
	add_child(rail)
	for side in [-1.0, 1.0]:
		var stop := Ui.block(Vector3(0.16, 0.7, 0.6), grey)
		stop.position = Vector3(side * (TRACK + 0.65), RAIL + 0.25, 0)
		add_child(stop)
	_trolley = Ui.block(Vector3(0.9, 0.4, 0.7), white)
	add_child(_trolley)
	_rope = Ui.block(Vector3(0.07, 1, 0.07), white)
	add_child(_rope)
	_bed = Ui.block(Vector3(1, 0.3, 1.7), white)
	_bed.position.y = BED - 0.15
	_truck.add_child(_bed)
	var box := Ui.block(Vector3(0.8, 1.25, 1.6), white)
	box.position = Vector3(0, 0.95, 0)
	_cab.add_child(box)
	var pane := Ui.block(Vector3(0.5, 0.45, 1.64), Ui.paint(Color.BLACK))
	pane.position = Vector3(0.12, 1.2, 0)
	_cab.add_child(pane)
	_truck.add_child(_cab)
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.36
	tyre.bottom_radius = 0.36
	tyre.height = 0.3
	tyre.radial_segments = 18
	tyre.rings = 1
	for i in 3:
		var wheel := MeshInstance3D.new()
		wheel.mesh = tyre
		wheel.material_override = grey
		wheel.rotation.x = PI / 2.0
		_truck.add_child(wheel)
		_wheels.append(wheel)
	add_child(_truck)
	_crate = _make_crate(accent, dark)
	for i in LOAD:
		_loaded.append(_make_crate(white, dark))
	for i in LIVES:
		var heart := _make_crate(white, dark)
		heart.position = Vector3(-3.6 + i * 0.55, RAIL + 1.25, 0)
		heart.scale = Vector3.ONE * 0.4
		_hearts.append(heart)
	_shadow = Ui.block(Vector3(CRATE, 0.02, CRATE), Ui.paint(Ui.ACCENT.darkened(0.45)))
	add_child(_shadow)
	_dots.multimesh = MultiMesh.new()
	_dots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dots.multimesh.mesh = BoxMesh.new()
	_dots.multimesh.mesh.size = Vector3.ONE * 0.13
	_dots.multimesh.instance_count = 14
	_dots.material_override = Ui.paint(Ui.ACCENT)
	add_child(_dots)
	restart()


func _make_crate(paint: Material, dark: Material) -> Node3D:
	var crate := Node3D.new()
	crate.add_child(Ui.block(Vector3.ONE * CRATE, paint))
	for side in [-1.0, 1.0]:
		var slat := Ui.block(Vector3(CRATE * 0.78, 0.1, 0.04), dark)
		slat.position = Vector3(0, side * 0.2, CRATE / 2.0)
		crate.add_child(slat)
	add_child(crate)
	return crate


func restart() -> void:
	score = 0
	lives = LIVES
	trucks = 0
	streak = 0
	placed.clear()
	crane = -TRACK
	way = 1.0
	angle = 0.0
	spin = 0.0
	_owed = 0.0
	_swing = 0.0
	_new_truck()
	truck = goal
	state = SLIDE
	_hang()
	hud.score(0)
	hud.show_hint("Tap to stop, tap again to let go", 9999.0)
	refresh()


func _new_truck() -> void:
	placed.clear()
	half = maxf(1.75 - trucks * 0.11, 0.85)
	var far := minf(1.0 + trucks * 0.3, 2.5)
	goal = rng.randf_range(far * 0.4, far) * (1.0 if rng.randf() < 0.5 else -1.0)
	roll = 0.0 if trucks < 2 else minf(0.5 + (trucks - 2) * 0.24, 1.9)
	rolled = 0.0
	truck = -8.5


func _hang() -> void:
	rope = minf(2.7 + trucks * 0.12, 3.6)
	pace = 0.0


func slide_speed() -> float:
	return minf(2.3 + trucks * 0.2, 4.3)


func advance(delta: float) -> void:
	if state == OVER:
		return
	_owed += delta
	var steps := mini(int(_owed / DT + 0.001), 5)
	_owed = maxf(0.0, _owed - steps * DT)
	for i in steps:
		_step()
		if state == OVER:
			return


## Where the truck will be after some seconds.
func truck_in(time: float) -> float:
	return truck if state == DRIVE else goal + roll * sin((rolled + time) * 0.9)


func _step() -> void:
	if state != DRIVE and roll > 0.0:
		rolled += DT
		truck = goal + roll * sin(rolled * 0.9)
	match state:
		SLIDE, STOP:
			_carry()
		FALL:
			load_speed.y -= PULL * DT
			load_at += load_speed * DT
			_turn += load_speed.x * 0.25 * DT
			_land()
		DRIVE:
			_wait -= DT
			if _wait > 0.0:
				return
			if placed.size() == LOAD:
				truck += (4.0 + absf(truck - goal) * 4.0) * DT
				if truck > 8.5:
					_new_truck()
			else:
				truck = move_toward(truck, goal, (1.0 + absf(goal - truck) * 4.0) * DT)
				if truck == goal:
					state = SLIDE
					_hang()
					if trucks == 1:
						hud.show_hint("Let go mid swing to throw for more", 7.0)
					elif trucks == 2:
						hud.show_hint("This truck rolls to and fro", 5.0)


## The crane pulls the rope along, and the load swings after it.
func _carry() -> void:
	var before := pace
	if state == SLIDE:
		pace = move_toward(pace, way * slide_speed(), 9.0 * DT)
		if crane * way > TRACK - 0.25:
			way = -way
	else:
		pace = move_toward(pace, 0.0, 30.0 * DT)
		_swing += DT
	crane += pace * DT
	var push := (pace - before) / DT
	spin += (-PULL * sin(angle) - push * cos(angle)) / rope * DT
	spin *= 1.0 - DAMP * DT
	angle += spin * DT
	load_at = Vector2(crane + sin(angle) * rope, RAIL - cos(angle) * rope - CRATE / 2.0)
	load_speed = Vector2(pace + cos(angle) * spin * rope, sin(angle) * spin * rope)


func tap() -> void:
	if state == SLIDE:
		state = STOP
		_swing = 0.0
		hud.play("tick", 0.8)
		hud.buzz(8)
	elif state == STOP and _swing > 0.08:
		state = FALL
		_turn = -angle * 0.5
		hud.play("whoosh", 1.1)


## Top of what lies under a crate at `x`, measured on the truck. -1 for the road.
func _floor_under(x: float) -> float:
	var top := -1.0
	if absf(x) < half + CRATE / 2.0 - EDGE:
		top = BED
	for one in placed:
		if absf(one.x - x) < CRATE - EDGE:
			top = maxf(top, one.y + CRATE / 2.0)
	return top


## Its middle has to be over the truck or a crate, or it tips off.
func _steady(x: float, top: float) -> bool:
	if top == BED:
		return absf(x) < half + 0.02
	for one in placed:
		if is_equal_approx(one.y + CRATE / 2.0, top) and absf(one.x - x) < CRATE * 0.56:
			return true
	# Two crates side by side can carry a third between them.
	var left := false
	var right := false
	for one in placed:
		if is_equal_approx(one.y + CRATE / 2.0, top) and absf(one.x - x) < CRATE - EDGE:
			left = left or one.x < x
			right = right or one.x > x
	return left and right


func _land() -> void:
	var x := load_at.x - truck
	var top := _floor_under(x)
	if top > 0.0 and load_at.y - CRATE / 2.0 <= top and load_at.y - CRATE / 2.0 > top - 0.45:
		if _steady(x, top):
			_keep(x, top)
		else:
			load_speed = Vector2(3.0 if x > 0.0 else -3.0, 2.5)
			load_at.y = top + CRATE / 2.0 + 0.05
			load_at.x += 0.4 * signf(x)
			hud.play("hit", 0.8)
	elif load_at.y < CRATE / 2.0 or absf(load_at.x) > 9.0:
		_miss()


func _miss() -> void:
	lives -= 1
	streak = 0
	hud.play("hit", 0.7)
	hud.shake(10.0)
	hud.buzz(35)
	hud.burst(_spot(load_at), Color.WHITE, 22)
	if lives == 0:
		state = OVER
		hud.finish(score)
		return
	hud.show_hint("Missed! %s left" % ("Two crates" if lives == 2 else "One crate"), 3.0)
	_next_crate()


func _next_crate() -> void:
	state = SLIDE
	way = 1.0 if crane < 0.0 else -1.0
	_hang()
	angle = 0.0
	spin = 0.0


func _keep(x: float, top: float) -> void:
	placed.append(Vector2(x, top + CRATE / 2.0))
	var thrown := absf(load_speed.x)
	var got := 1
	var word := ""
	if thrown > 0.8:
		got += clampi(int(thrown * 1.6), 1, 6)
		word = "Thrown"
	if absf(x) < RIGHT_ON and top == BED:
		got += 2
		word = "Right on" if word == "" else "Perfect throw"
	if top > BED:
		got += 2
		word = "Stacked" if word == "" else "Thrown on top"
	streak = streak + 1 if got > 1 else 0
	if placed.size() == LOAD:
		got += 3
		hud.play("great", 1.0 + 0.04 * minf(trucks, 8))
		if lives < LIVES and trucks % 5 == 4:
			lives += 1
			word = "Spare crate back"
	elif got > 1:
		hud.play("good", 0.9 + 0.07 * minf(streak, 8))
	else:
		hud.play("tap", 0.8)
	score += got
	hud.score(score)
	hud.buzz(15)
	hud.burst(_spot(Vector2(load_at.x, top)), Ui.ACCENT if got > 1 else Color.WHITE, 6 + got * 3)
	if word != "":
		hud.show_hint("%s +%d" % [word, got], 2.5)
	if placed.size() == LOAD:
		trucks += 1
		goal = truck
		state = DRIVE
		_wait = 0.35
	else:
		_next_crate()


func _spot(place: Vector2) -> Vector2:
	return _camera.unproject_position(Vector3(place.x, place.y, 0.5))


## Seconds until a crate let go now is down at `height`, and where that is.
func fall_to(height: float) -> Vector2:
	var drop := maxf(0.0, load_at.y - CRATE / 2.0 - height)
	var time := (load_speed.y + sqrt(load_speed.y * load_speed.y + 2.0 * PULL * drop)) / PULL
	return Vector2(time, load_at.x + load_speed.x * time)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	_trolley.position = Vector3(crane, RAIL, 0)
	var hung := state == SLIDE or state == STOP
	_crate.visible = hung or state == FALL
	_crate.position = Vector3(load_at.x, load_at.y, 0)
	_crate.rotation.z = angle if hung else -_turn
	var tip := Vector2(crane + sin(angle) * rope, RAIL - cos(angle) * rope) if hung else Vector2(crane, RAIL - 0.7)
	var top := Vector2(crane, RAIL)
	_rope.position = Vector3((tip.x + top.x) / 2.0, (tip.y + top.y) / 2.0, 0)
	_rope.scale.y = tip.distance_to(top)
	_rope.rotation.z = angle if hung else 0.0
	_truck.position.x = truck
	_bed.scale.x = half * 2.0
	_cab.position.x = half + 0.45
	for i in 3:
		_wheels[i].position = Vector3([-half * 0.7, half * 0.35, half + 0.4][i], 0.36, 0.75)
	for i in LOAD:
		_loaded[i].visible = i < placed.size()
		if i < placed.size():
			_loaded[i].position = Vector3(truck + placed[i].x, placed[i].y, 0)
	for i in LIVES:
		_hearts[i].visible = i < lives
	_shadow.visible = hung
	if hung:
		var under := _floor_under(load_at.x - truck)
		_shadow.position = Vector3(load_at.x, maxf(under, 0.0) + 0.02, 0.0)
	# The path of the crate is shown whole at first, and less and less later on.
	var shown := 0
	if state == STOP:
		shown = clampi(14 - trucks * 2, 5, 14)
	for i in 14:
		var place := Vector3(0, -50, 0)
		if i < shown:
			var time := 0.07 * (i + 1)
			var spot := load_at + load_speed * time - Vector2(0, PULL * time * time / 2.0)
			if spot.y - CRATE / 2.0 > maxf(_floor_under(spot.x - truck), 0.0) - 0.3:
				place = Vector3(spot.x, spot.y, 0.55)
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis(), place))


func _unhandled_input(event: InputEvent) -> void:
	if Ui.is_tap(event):
		tap()
