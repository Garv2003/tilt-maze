extends Node3D
## Last Brake: four sledges slide towards a cliff. Everybody taps once to brake.
## The nearest to the edge scores most, and over the edge scores nothing. The
## ground differs, and at first a skid mark shows how far a sledge slides on.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

const SLIDES := 6
const LOOK := 1.9  # seconds to look at the ground
const REST := 2.9
const LANE := 3.1
const HANG := 0.55  # this near the edge the sledge hangs over it
const PRIZES := [3, 2, 1, 0]
const GRAVITY := 16.0
const SPECKS := 150
enum Ground { ICE, SNOW, GRAVEL }
const GLIDE := [8.5, 5.0, 2.4]  # metres from the tap to standstill

enum { READY, RIDE, SHOWN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var slide := 0
var clock := 0.0
var ground := Ground.SNOW
var edge := 20.0
var speed := 6.0
var at := PackedFloat32Array([0, 0, 0, 0])
var fast := PackedFloat32Array([0, 0, 0, 0])
var braked := PackedFloat32Array([-1, -1, -1, -1])  # where the tap came
var drop := PackedFloat32Array([0, 0, 0, 0])
var fallen: Array[bool] = [false, false, false, false]
var shows_mark := true

var hud := Hud.new()
var seats := Seats.new()

var _order: Array[int] = []
var _fall_speed := PackedFloat32Array([0, 0, 0, 0])
var _aim := PackedFloat32Array([0, 0, 0, 0])  # where a computer means to tap
var _skill := 0.0
var _camera := Camera3D.new()
var _riders := Control.new()  # the marks, drawn flat so nobody mixes them up
var _sledges: Array[Node3D] = []
var _trails: Array[MeshInstance3D] = []
var _track: MeshInstance3D
var _rim: MeshInstance3D
var _lines: Array[MeshInstance3D] = []
var _mark := Node3D.new()
var _mark_bars: Array[MeshInstance3D] = []
var _mark_sledge: Node3D
var _specks := MultiMeshInstance3D.new()
var _view := Vector2.ZERO


func _ready() -> void:
	hud.setup(self, "last_brake", "LAST BRAKE", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_brake)
	Ui.light_scene(self)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.rotation_degrees = Vector3(-48, 24, 0)
	add_child(_camera)

	var white := Ui.lit(Color.WHITE)
	var grey := Ui.lit(Color(0.62, 0.62, 0.62))
	var flat := Ui.paint(Color.WHITE)
	_track = Ui.block(Vector3(1, 6, LANE * 5.0), Ui.lit(Color(0.27, 0.27, 0.27)))
	add_child(_track)
	_rim = Ui.block(Vector3(0.4, 0.08, LANE * 5.0), Ui.paint(Ui.ACCENT))
	add_child(_rim)
	for i in 6:
		var line := Ui.block(Vector3(1, 0.04, 0.07), Ui.paint(Color(0.5, 0.5, 0.5)))
		add_child(line)
		_lines.append(line)
	for seat in Seats.COUNT:
		var trail := Ui.block(Vector3(1, 0.05, 0.9), flat)
		add_child(trail)
		_trails.append(trail)
		var sledge := _make_sledge(white)
		add_child(sledge)
		_sledges.append(sledge)
	for z: float in [-0.45, 0.45]:
		var bar := Ui.block(Vector3(1, 0.06, 0.22), flat)
		_mark.add_child(bar)
		_mark_bars.append(bar)
	_mark_sledge = _make_sledge(grey)
	_mark.add_child(_mark_sledge)
	add_child(_mark)
	_specks.multimesh = MultiMesh.new()
	_specks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_specks.multimesh.mesh = BoxMesh.new()
	_specks.multimesh.instance_count = SPECKS
	_specks.material_override = Ui.paint(Color(0.6, 0.6, 0.6))
	add_child(_specks)
	Shapes.prepare(_riders)
	_riders.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_riders.draw.connect(_draw_riders)
	hud.add_child(_riders)
	hud.move_child(_riders, 0)
	restart()


func _make_sledge(paint: Material) -> Node3D:
	var sledge := Node3D.new()
	var deck := Ui.block(Vector3(2.5, 0.3, 1.9), paint)
	deck.position.y = 0.4
	sledge.add_child(deck)
	var nose := Ui.block(Vector3(0.3, 0.8, 1.9), paint)
	nose.position = Vector3(1.25, 0.7, 0)
	nose.rotation.z = -0.35
	sledge.add_child(nose)
	return sledge


func restart() -> void:
	phase = LOBBY
	slide = 0
	seats.lobby()
	ground = Ground.SNOW
	_lay()
	refresh()


func _begin() -> void:
	_skill = seats.skill()
	hud.show_hint("Tap once to brake. Stop at the edge", 9.0)
	_order.clear()
	# Every ground is seen once with its skid mark, then once from memory.
	for half in 2:
		var three := [Ground.ICE, Ground.SNOW, Ground.GRAVEL]
		for i in [2, 1]:
			var j := rng.randi_range(0, i)
			var keep: int = three[i]
			three[i] = three[j]
			three[j] = keep
		_order.append_array(three)
	_new_slide()


func _new_slide() -> void:
	ground = _order[slide] as Ground
	slide += 1
	phase = READY
	clock = 0.0
	edge = rng.randf_range(17.5, 21.5)
	speed = rng.randf_range(5.6, 6.8)
	shows_mark = slide <= SLIDES / 2
	hud.message.text = "%d of %d" % [slide, SLIDES]
	if slide == SLIDES / 2 + 1:
		hud.show_hint("No more skid marks. Remember the ground", 5.0)
	_lay()


## Puts the track, the marks and everybody at the start.
func _lay() -> void:
	for seat in Seats.COUNT:
		at[seat] = 0.0
		fast[seat] = speed
		braked[seat] = -1.0
		drop[seat] = 0.0
		_fall_speed[seat] = 0.0
		fallen[seat] = false
		seats.out[seat] = false
		seats.light(seat, false)
		seats.badge(seat, "")
		# Computers misjudge the distance, and play a little safe.
		_aim[seat] = edge - GLIDE[ground] - lerpf(1.3, 0.6, _skill) \
			+ rng.randfn(0.0, lerpf(1.2, 0.45, _skill)) * (1.0 if shows_mark else 1.15)
		_trails[seat].visible = false
		_sledges[seat].rotation = Vector3.ZERO
	seats.queue_redraw()
	var back := -2.5
	_track.scale.x = edge - back
	_track.position = Vector3((edge + back) / 2.0, -3.0, 0)
	_rim.position = Vector3(edge - 0.2, 0.04, 0)
	for i in _lines.size():
		_lines[i].scale.x = edge - back
		_lines[i].position = Vector3((edge + back) / 2.0, 0.02, (i - 2.5) * LANE)
	_mark.visible = shows_mark and phase != LOBBY
	var glide: float = GLIDE[ground]
	for bar in _mark_bars:
		bar.scale.x = glide
		bar.position = Vector3(glide / 2.0, 0.05, bar.position.z if bar.position.z != 0.0 else (-0.45 if bar == _mark_bars[0] else 0.45))
	_mark_sledge.position.x = glide
	_mark.position = Vector3(0.0, 0.0, 2.0 * LANE)
	# Ice gleams in long streaks, snow lies in soft lumps, gravel in small stones.
	for i in SPECKS:
		var size := Vector3.ZERO
		match ground:
			Ground.ICE:
				size = Vector3(rng.randf_range(1.5, 4.0), 0.03, 0.06) if i < 34 else Vector3.ZERO
			Ground.SNOW:
				size = Vector3(0.4, 0.05, 0.28) * rng.randf_range(0.7, 1.3) if i < 80 else Vector3.ZERO
			Ground.GRAVEL:
				size = Vector3(0.24, 0.24, 0.24) * rng.randf_range(0.6, 1.3)
		var spot := Vector3(rng.randf_range(back + 2.0, edge - 2.4), 0.02, rng.randf_range(-2.4, 2.4) * LANE)
		_specks.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(size), spot))


func _brake(seat: int) -> void:
	if phase != RIDE or braked[seat] >= 0.0 or at[seat] > edge:
		return
	braked[seat] = at[seat]
	hud.play("whoosh", 0.8 + seat * 0.1)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	match phase:
		READY:
			if clock >= LOOK:
				phase = RIDE
				clock = 0.0
				hud.play("open")
		RIDE:
			_ride(delta)
		SHOWN:
			if clock >= REST:
				if slide >= SLIDES:
					phase = LOBBY
					for seat in Seats.COUNT:
						seats.badge(seat, "")
						seats.light(seat, false)
					seats.finish()
				else:
					_new_slide()


func _ride(delta: float) -> void:
	var busy := false
	var slow: float = speed * speed / (2.0 * GLIDE[ground])
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			seats.act(seat, at[seat] >= _aim[seat] and braked[seat] < 0.0)
		if fallen[seat]:
			_fall_speed[seat] += GRAVITY * delta
			drop[seat] += _fall_speed[seat] * delta
			at[seat] += fast[seat] * delta
			busy = busy or drop[seat] < 12.0
			continue
		if braked[seat] >= 0.0:
			# Worked out from the tap, so the frame rate changes nothing.
			var rest: float = braked[seat] + GLIDE[ground]
			fast[seat] = maxf(0.0, fast[seat] - slow * delta)
			at[seat] = rest - fast[seat] * fast[seat] / (2.0 * slow)
		else:
			at[seat] += fast[seat] * delta
		busy = busy or fast[seat] > 0.0
		if at[seat] > edge:
			fallen[seat] = true
			seats.out[seat] = true
			seats.badge(seat, "Off")
			seats.queue_redraw()
			hud.play("bad", 1.2)
			hud.buzz(40)
			hud.shake(9)
	if not busy:
		_judge()


func gap(seat: int) -> float:
	return edge - at[seat]


## Equal distances share the better prize.
func _judge() -> void:
	phase = SHOWN
	clock = 0.0
	var best := INF
	for seat in Seats.COUNT:
		if not fallen[seat]:
			best = minf(best, gap(seat))
	for seat in Seats.COUNT:
		if fallen[seat]:
			continue
		var nearer := 0
		for other in Seats.COUNT:
			if not fallen[other] and gap(other) < gap(seat) - 0.001:
				nearer += 1
		var prize: int = PRIZES[nearer]
		if gap(seat) < HANG:
			prize += 1
		seats.score(seat, prize)
		seats.badge(seat, "+%d" % prize)
		if nearer == 0:
			seats.light(seat)
			hud.burst(_camera.unproject_position(_place(seat)), Ui.ACCENT, 26)
	hud.play("great" if best < HANG else "good" if best < INF else "bad")
	if best < HANG:
		hud.buzz(40)


func _place(seat: int) -> Vector3:
	# The people at the top of the phone ride the far lanes.
	var lane: float = [1.0, -2.0, -1.0, 0.0][seat]
	return Vector3(at[seat], -drop[seat], lane * LANE)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	_aim_camera()
	_riders.queue_redraw()
	for seat in Seats.COUNT:
		var sledge := _sledges[seat]
		var spot := _place(seat)
		if not sledge.position.is_equal_approx(spot):
			sledge.position = spot
		if fallen[seat]:
			sledge.rotation = Vector3(drop[seat] * 0.12 * (1 if seat % 2 else -1), 0, -minf(drop[seat] * 0.55, 9.0))
		elif phase != LOBBY and fast[seat] <= 0.0 and gap(seat) < HANG:
			# Hanging over the edge and thinking about it.
			sledge.rotation.z = -0.16 - 0.13 * sin(clock * 7.0)
		if braked[seat] >= 0.0 and not fallen[seat]:
			var trail := _trails[seat]
			var long := maxf(0.05, at[seat] - braked[seat])
			trail.visible = true
			trail.scale.x = long
			trail.position = Vector3(braked[seat] + long / 2.0, 0.05, spot.z)


func _draw_riders() -> void:
	if phase == LOBBY:
		return
	for seat: int in [1, 2, 3, 0]:
		var here := _camera.unproject_position(_sledges[seat].to_global(Vector3(-0.1, 1.5, 0)))
		var size := 31.0
		if phase == SHOWN and seats.lit[seat]:
			size += 9.0 + 3.0 * sin(clock * 9.0)
		_riders.draw_set_transform(here, _sledges[seat].rotation.z * -1.0)
		Shapes.disc(_riders, Vector2.ZERO, size + 5.0, Color.BLACK)
		Shapes.disc(_riders, Vector2.ZERO, size, Ui.ACCENT if phase == SHOWN and seats.lit[seat] else Color.WHITE)
		Shapes.disc(_riders, Vector2.ZERO, size - 5.0, Color.BLACK)
		Seats.mark(_riders, seat, Vector2.ZERO, size * 0.58)


## Fits the whole slide between the corners on any screen.
func _aim_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	if view == _view:
		return
	_view = view
	var field := seats.field()
	_camera.size = maxf(27.5 * view.x / field.size.x, 23.0 * view.x / field.size.y)
	var middle := Vector3(9.8, 0, 0)
	_camera.position = middle + _camera.basis.z * 40.0
	# The field is not in the middle of the screen: move the picture onto it.
	var off := field.get_center().y - view.y / 2.0
	_camera.position += _camera.basis.y * off * _camera.size / view.x
