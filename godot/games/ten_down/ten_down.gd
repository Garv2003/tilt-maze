extends Node3D
## Ten Down: ten frames of bowling. The ball follows the line you swipe, bend
## included. Later frames bring strange pin layouts, a narrow lane and a moving
## post. Pins are flat circles with a simple falling rule, so a throw always
## plays out the same way.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const HALF := 1.0  # half the width of the lane
const NARROW := 0.68
const HEAD := -7.2  # where the front pin stands
const BALL := 0.2
const PIN := 0.09
const TALL := 0.66
const GAP := 0.42  # between pins in a row
const ROW := 0.37
const DRAG := 4.5  # how quickly a sliding pin slows
const FALL := 0.22  # seconds for a pin to go down
const POST_AT := -4.1
const POST_HALF := 0.24
const END := -9.4
const DT := 1.0 / 120
const FRAMES := 10
const MOST_BEND := 0.7

enum { READY, ROLLING, PAUSE }

## Offsets from the front pin, in pin gaps and rows. Always ten pins.
const LAYOUTS := {
	"rack": [[0, 0], [-0.5, 1], [0.5, 1], [-1, 2], [0, 2], [1, 2], [-1.5, 3], [-0.5, 3], [0.5, 3], [1.5, 3]],
	"funnel": [[-1.2, 0], [-0.4, 0], [0.4, 0], [1.2, 0], [-0.8, 0.8], [0, 0.8], [0.8, 0.8], [-0.4, 1.6], [0.4, 1.6], [0, 2.4]],
	"wall": [[-1.3, 1], [-0.65, 1], [0, 1], [0.65, 1], [1.3, 1], [-1.3, 1.8], [-0.65, 1.8], [0, 1.8], [0.65, 1.8], [1.3, 1.8]],
	"train": [[-0.4, 0], [0.4, 0], [-0.4, 1], [0.4, 1], [-0.4, 2], [0.4, 2], [-0.4, 3], [0.4, 3], [-0.4, 4], [0.4, 4]],
	"split": [[-1.4, 0], [-1.8, 1], [-1, 1], [-1.8, 2], [-1, 2], [1.4, 0], [1.8, 1], [1, 1], [1.8, 2], [1, 2]],
	"arrow": [[0, 0], [-0.5, 1], [0.5, 1], [-1, 2], [1, 2], [-1.5, 3], [1.5, 3], [0, 1.4], [0, 2.4], [0, 3.4]],
	"ring": [[0, 0], [-0.8, 0.5], [0.8, 0.5], [-1.3, 1.5], [1.3, 1.5], [-1.3, 2.6], [1.3, 2.6], [-0.8, 3.6], [0.8, 3.6], [0, 4]],
}

var rng := RandomNumberGenerator.new()
var score := 0
var over := false
var frame := 0
var rolls: Array[int] = []
var state := READY
var plan: Array[Dictionary] = []  # {layout, narrow, post} for each frame

var ball := Vector2.ZERO  # x across, y is depth (negative is away)
var ball_way := Vector2.ZERO
var pins := PackedVector2Array()
var pin_way := PackedVector2Array()
var pin_lean := PackedVector2Array()  # which way each pin falls
var pin_time := PackedFloat32Array()  # since it was hit; -1 stands, -2 taken away

var hud := Hud.new()

var _bend := 0.0  # sideways pull on the ball
var _gutter := false
var _blocked := 0.0
var _clock := 0.0
var _spare := 0.0
var _pause := 0.0
var _hits := 0  # pins hit in this step, for the sound
var _knocked := 0
var _in_frame := 0  # balls rolled in this frame
var _stood := 0  # pins standing before this ball

## The throw being set up: where it starts, where it crosses the front pin, and
## how far it bows out on the way.
var from_x := 0.0
var to_x := 0.0
var bend := 0.0
var _finger := -1
var _line := PackedVector2Array()
var _times := PackedFloat32Array()
var _keys := -1  # -1 unused, 0 moving the ball, 1 aiming
var _show_line := false

var _camera := Camera3D.new()
var _ball: MeshInstance3D
var _spin := 0.0
var _pin_nodes: Array[Node3D] = []
var _post: MeshInstance3D
var _lane: MeshInstance3D
var _rails: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []
var _card := Ui.label("", 28, 0.8)


func _ready() -> void:
	hud.setup(self, "ten_down", "TEN DOWN", "SWIPE UP THE LANE TO ROLL")
	hud.add_child(_card)
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(_camera)
	_build()
	restart()


func _build() -> void:
	_lane = Ui.block(Vector3(1, 0.1, 11.2), Ui.lit(Color(0.3, 0.3, 0.3)))
	_lane.position = Vector3(0, -0.05, -4.2)
	add_child(_lane)
	for side in 2:
		var rail := Ui.block(Vector3(0.05, 0.12, 11.2), Ui.paint(Color.WHITE))
		add_child(rail)
		_rails.append(rail)
	var mark := Ui.paint(Color(0.45, 0.45, 0.45))
	for i in 5:
		var arrow := Ui.block(Vector3(0.05, 0.012, 0.3), mark)
		arrow.position = Vector3((i - 2) * 0.3, 0.0, -2.8 - (2 - absi(i - 2)) * 0.3)
		add_child(arrow)
	_ball = Ui.ball(BALL, Ui.lit(Ui.ACCENT))
	add_child(_ball)
	_ball.add_child(Ui.ball(BALL * 1.1, _rim()))
	for spot in [Vector3(0, 1, 0.25), Vector3(0.3, 0.95, -0.1), Vector3(-0.3, 0.95, -0.1)]:
		var hole := Ui.ball(0.04, Ui.paint(Color.BLACK))
		hole.position = spot.normalized() * BALL * 0.97
		_ball.add_child(hole)
	var body := CylinderMesh.new()
	body.bottom_radius = PIN * 0.8
	body.top_radius = PIN * 0.45
	body.height = TALL * 0.75
	body.radial_segments = 12
	body.rings = 1
	var head := SphereMesh.new()
	head.radius = PIN * 0.72
	head.height = PIN * 1.6
	head.radial_segments = 12
	head.rings = 6
	var white := Ui.lit(Color.WHITE)
	white.emission_enabled = true
	white.emission = Color(0.35, 0.35, 0.35)
	var band := CylinderMesh.new()
	band.bottom_radius = PIN * 0.6
	band.top_radius = PIN * 0.56
	band.height = 0.05
	band.radial_segments = 12
	band.rings = 1
	var black := Ui.paint(Color.BLACK)
	for i in 10:
		var pin := Node3D.new()
		for part in [[body, TALL * 0.375, white], [head, TALL * 0.84, white], [band, TALL * 0.64, black]]:
			var mesh := MeshInstance3D.new()
			mesh.mesh = part[0]
			mesh.position.y = part[1]
			mesh.material_override = part[2]
			pin.add_child(mesh)
		add_child(pin)
		_pin_nodes.append(pin)
	_post = Ui.block(Vector3(POST_HALF * 2.0, 0.7, 0.2), Ui.lit(Color.WHITE))
	add_child(_post)
	var stripe := Ui.block(Vector3(POST_HALF * 2.02, 0.16, 0.21), Ui.paint(Color.BLACK))
	stripe.position.y = 0.08
	_post.add_child(stripe)
	var white_dot := Ui.paint(Color.WHITE)
	for i in 14:
		var dot := Ui.block(Vector3(0.06, 0.012, 0.16), white_dot)
		add_child(dot)
		_dots.append(dot)


## A slightly larger black shell seen from inside, so the accent keeps an edge.
static func _rim() -> StandardMaterial3D:
	var black := Ui.paint(Color.BLACK)
	black.cull_mode = BaseMaterial3D.CULL_FRONT
	return black


## Three plain frames, then something new nearly every frame.
func restart() -> void:
	score = 0
	frame = 0
	over = false
	rolls.clear()
	plan.clear()
	var odd := ["funnel", "wall", "train", "arrow", "ring", "split"]
	for i in range(odd.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: String = odd[i]
		odd[i] = odd[j]
		odd[j] = kept
	for i in FRAMES:
		plan.append({"layout": "rack", "narrow": false, "post": false})
	plan[3].layout = odd[0]
	plan[4].narrow = true
	plan[5].layout = odd[1]
	plan[6].post = true
	plan[7].layout = odd[2]
	plan[7].narrow = rng.randf() < 0.5
	plan[8].layout = odd[3]
	plan[8].post = true
	hud.score(0)
	_new_frame()
	refresh()


func half() -> float:
	return NARROW if plan[frame].narrow else HALF


func _new_frame() -> void:
	_in_frame = 0
	hud.title.text = "FRAME %d OF %d" % [frame + 1, FRAMES]
	var now := plan[frame]
	if now.post:
		hud.show_hint("WAIT FOR THE POST TO MOVE", 4.0)
	elif now.narrow:
		hud.show_hint("NARROW LANE", 3.0)
	elif now.layout != "rack":
		hud.show_hint("NEW LAYOUT", 3.0)
	set_pins(now.layout)
	_new_ball()


func set_pins(layout: String) -> void:
	pins.clear()
	pin_way.clear()
	pin_lean.clear()
	pin_time.clear()
	for spot in LAYOUTS[layout]:
		pins.append(Vector2(spot[0] * GAP, HEAD - spot[1] * ROW))
		pin_way.append(Vector2.ZERO)
		pin_lean.append(Vector2.ZERO)
		pin_time.append(-1.0)


func _new_ball() -> void:
	state = READY
	_stood = standing()
	_gutter = false
	_blocked = 0.0
	ball = Vector2.ZERO
	ball_way = Vector2.ZERO
	from_x = 0.0
	to_x = 0.0
	bend = 0.0
	_keys = mini(_keys, 0)
	_finger = -1
	_show_line = false


func standing() -> int:
	return pin_time.count(-1.0)


func post_x(time: float) -> float:
	return sin(time * 1.7) * 0.7


## Rolls from `from` towards `to` at the front pin, bowing out by `bow` halfway.
## Power 0..1 is the speed.
func throw(from: float, to: float, bow := 0.0, power := 0.6) -> void:
	if state != READY or over:
		return
	_launch(from, to, bow, power)
	state = ROLLING
	_spare = 0.0
	_show_line = false
	hud.play("whoosh", 0.8 + power * 0.4)
	hud.buzz()


func _launch(from: float, to: float, bow: float, power: float) -> void:
	var speed := lerpf(6.0, 10.0, clampf(power, 0.0, 1.0))
	var time := -HEAD / speed
	var wide := half() - 0.05
	ball = Vector2(clampf(from, -wide, wide), 0.0)
	bow = clampf(bow, -MOST_BEND, MOST_BEND)
	_bend = -8.0 * bow / (time * time)
	ball_way = Vector2((clampf(to, -1.6, 1.6) - ball.x) / time - _bend * time / 2.0, -speed)
	_gutter = false
	_blocked = 0.0
	_knocked = 0


## One small step. Returns true while anything still moves.
func _step() -> bool:
	_clock += DT
	var busy := false
	if _blocked > 0.0:
		_blocked += DT
		ball += ball_way * DT
		ball_way *= 0.985
		busy = _blocked < 0.9
	elif ball.y > END:
		busy = true
		if _gutter:
			ball.y += ball_way.y * DT
			ball.x = move_toward(ball.x, signf(ball.x) * (half() + 0.2), DT * 2.0)
		else:
			if ball.y > HEAD:
				ball_way.x += _bend * DT
			ball += ball_way * DT
			_gutter = absf(ball.x) > half() + 0.03 and ball.y > HEAD - 1.8
			if plan[frame].post and absf(ball.y - POST_AT) < 0.1 + BALL and ball_way.y < 0.0 \
					and absf(ball.x - post_x(_clock)) < POST_HALF + BALL * 0.6:
				_blocked = DT
				ball_way = Vector2((ball.x - post_x(_clock)) * 3.0, 2.5)
	var ball_near := not _gutter and _blocked == 0.0 and ball.y < HEAD + 0.4 and ball.y > END
	for i in pins.size():
		var time := pin_time[i]
		if time == -1.0:
			if ball_near:
				var by := pins[i] - ball
				if by.length_squared() < (BALL + PIN) * (BALL + PIN):
					var normal := by.normalized()
					var push := ball_way.dot(normal)
					if push > 0.0:
						_topple(i, normal * push * 1.15 + ball_way * 0.12)
						ball_way -= normal * push * 0.24
						ball_way.y = minf(ball_way.y, -2.5)
			continue
		if time < 0.0:
			continue
		var speed := pin_way[i].length()
		if speed == 0.0 and time > FALL:
			continue
		busy = true
		pin_time[i] = time + DT
		pins[i] += pin_way[i] * DT
		pin_way[i] *= maxf(0.0, speed - DRAG * DT) / maxf(speed, 0.0001)
		if pins[i].y < END or speed < 0.25 and time > FALL:
			pin_way[i] = Vector2.ZERO
			continue
		# A falling pin sweeps the length of its body.
		var reach := pin_lean[i] * TALL * 0.85 * minf(1.0, time / FALL)
		for j in pins.size():
			if pin_time[j] != -1.0:
				continue
			var by := pins[j] - pins[i]
			if absf(by.x) > 0.8 or absf(by.y) > 0.8:
				continue
			var along := clampf(by.dot(pin_lean[i]), 0.0, reach.length())
			by -= pin_lean[i] * along
			if by.length_squared() < PIN * PIN * 2.2:
				_topple(j, (by.normalized() * 0.5 + pin_lean[i] * 0.6) * maxf(speed, 1.2) * 0.75)
				pin_way[i] *= 0.7
	return busy


func _topple(pin: int, way: Vector2) -> void:
	pin_time[pin] = 0.0
	pin_way[pin] = way.limit_length(6.0)
	pin_lean[pin] = way.normalized()
	_hits += 1
	_knocked += 1


## Pins a throw would leave if rolled now. With `keep`, the pins stay that way.
func foresee(from: float, to: float, bow := 0.0, power := 0.6, keep := false) -> int:
	var before := [ball, ball_way, _bend, _gutter, _blocked, _clock, _knocked]
	var kept := [pins.duplicate(), pin_way.duplicate(), pin_lean.duplicate(), pin_time.duplicate()]
	_launch(from, to, bow, power)
	var steps := 0
	while _step() and steps < 700:
		steps += 1
	var left := standing()
	ball = before[0]
	ball_way = before[1]
	_bend = before[2]
	_gutter = before[3]
	_blocked = before[4]
	_clock = before[5]
	_knocked = before[6]
	_hits = 0
	if keep:
		take_away()
	else:
		pins = kept[0]
		pin_way = kept[1]
		pin_lean = kept[2]
		pin_time = kept[3]
	return left


func take_away() -> void:
	for i in pin_time.size():
		if pin_time[i] >= 0.0:
			pin_time[i] = -2.0


func advance(delta: float) -> void:
	if over:
		return
	if state == READY:
		_clock += delta
		return
	if state == PAUSE:
		_clock += delta
		_pause -= delta
		if _pause <= 0.0:
			_go_on()
		return
	_spare += delta
	var gutter := _gutter
	var blocked := _blocked > 0.0
	var busy := true
	while _spare >= DT * 0.999 and busy:
		_spare -= DT
		busy = _step()
	if _hits > 0:
		hud.play("hit" if _hits > 1 else "tap", 1.2 + _knocked * 0.07)
		hud.buzz(14)
		_hits = 0
	if _gutter and not gutter:
		hud.play("bad", 1.3)
	if _blocked > 0.0 and not blocked:
		hud.play("hit", 0.7)
		hud.shake(5)
	if not busy:
		_count()


## Bowling score so far, with bonuses counted as soon as they are known.
static func total(all: Array[int]) -> int:
	var sum := 0
	var i := 0
	for each in FRAMES:
		if i >= all.size():
			break
		var first := all[i]
		var second := all[i + 1] if i + 1 < all.size() else 0
		var third := all[i + 2] if i + 2 < all.size() else 0
		sum += first + second
		if first == 10:
			sum += third
			i += 1
		else:
			if first + second == 10:
				sum += third
			i += 2
	return sum


func _count() -> void:
	var down := _stood - standing()
	rolls.append(down)
	_in_frame += 1
	score = total(rolls)
	hud.score(score)
	state = PAUSE
	_pause = 0.9
	var word := "%d DOWN" % down
	if down == 10:
		word = "STRIKE"
		_pause = 1.5
		hud.play("win")
		hud.shake(9)
		hud.burst(_pin_point(), Ui.ACCENT, 40)
		hud.buzz(50)
	elif standing() == 0:
		word = "SPARE"
		_pause = 1.2
		hud.play("great")
		hud.shake(5)
		hud.burst(_pin_point(), Color.WHITE, 24)
		hud.buzz(30)
	elif _blocked > 0.0:
		word = "BLOCKED"
	elif _gutter:
		word = "OFF THE LANE"
	elif down > 0:
		hud.play("good", 0.8 + down * 0.05)
	hud.show_hint(word, 2.0)


func _pin_point() -> Vector2:
	return _camera.unproject_position(Vector3(0, 0.3, HEAD - 0.5))


func _go_on() -> void:
	take_away()
	var clear := standing() == 0
	if frame < FRAMES - 1:
		if clear or _in_frame == 2:
			frame += 1
			_new_frame()
		else:
			_new_ball()
		return
	# The last frame gives a third ball after a strike or a spare.
	var first := rolls[rolls.size() - _in_frame]
	var bonus := first == 10 or (_in_frame >= 2 and first + rolls[rolls.size() - _in_frame + 1] >= 10)
	if _in_frame == 3 or (_in_frame == 2 and not bonus):
		over = true
		hud.finish(score)
		return
	if clear:
		set_pins(plan[frame].layout)
	_new_ball()


## The card, as bowlers write it: X strike, / spare, - nothing.
func card() -> String:
	var text := ""
	var i := 0
	for each in FRAMES:
		if i >= rolls.size():
			break
		var last := each == FRAMES - 1
		var count := (rolls.size() - i) if last else 1 if rolls[i] == 10 else 2
		var left := 10
		for j in count:
			if i + j >= rolls.size():
				break
			var down := rolls[i + j]
			text += "X" if down == 10 and left == 10 else "/" if down == left else "-" if down == 0 else str(down)
			left -= down
			if left == 0:
				left = 10
		i += count
		text += "  "
	return text.strip_edges()


func _process(delta: float) -> void:
	_read_keys(delta)
	advance(minf(delta, 0.033))
	refresh()


func _read_keys(delta: float) -> void:
	if state != READY or over or _finger != -1:
		return
	var by := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if by == Vector2.ZERO:
		return
	_keys = maxi(_keys, 0)
	_show_line = true
	if _keys == 0:
		from_x = clampf(from_x + by.x * delta * 0.7, -half() + 0.05, half() - 0.05)
		to_x = from_x
	else:
		to_x = clampf(to_x + by.x * delta * 0.5, -1.4, 1.4)
		bend = clampf(bend + by.y * delta * 0.5, -MOST_BEND, MOST_BEND)


func _unhandled_input(event: InputEvent) -> void:
	if state != READY or over:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_keys = -1
			var spot := _floor(event.position)
			from_x = clampf(spot.x, -half() + 0.05, half() - 0.05)
			to_x = from_x
			bend = 0.0
			_line = PackedVector2Array([Vector2(from_x, minf(spot.y, 0.0))])
			_times = PackedFloat32Array([_now()])
			_show_line = false
			hud.play("tick")
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if _show_line:
				throw(from_x, to_x, bend, _swipe_power())
	elif event is InputEventScreenDrag and event.index == _finger:
		_line.append(_floor(event.position))
		_times.append(_now())
		_read_swipe()
	elif event.is_action_pressed("ui_accept"):
		if _keys < 1:
			_keys = 1
			_show_line = true
			hud.play("tick")
			hud.show_hint("Left, right aim.  Up, down bend", 5.0)
		else:
			throw(from_x, to_x, bend, 0.7)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The point of the lane under the finger.
func _floor(at: Vector2) -> Vector2:
	var from := _camera.project_ray_origin(at)
	var way := _camera.project_ray_normal(at)
	if way.y > -0.05:
		way.y = -0.05
	var hit := from - way * from.y / way.y
	return Vector2(hit.x, maxf(hit.z, HEAD - 2.0))


## Carries the drawn line on to the front pin and measures its bow.
func _read_swipe() -> void:
	var from := _line[0]
	var to := _line[-1]
	var length := from.y - to.y
	_show_line = length > 0.9
	if not _show_line:
		return
	to_x = clampf(from.x + (to.x - from.x) * -HEAD / length, -1.6, 1.6)
	var most := 0.0
	for point in _line:
		var straight := lerpf(from.x, to.x, clampf((from.y - point.y) / length, 0.0, 1.0))
		if absf(point.x - straight) > absf(most):
			most = point.x - straight
	most *= pow(-HEAD / length, 1.5)
	# A shaky finger still rolls straight.
	bend = clampf(signf(most) * maxf(0.0, absf(most) - 0.14), -MOST_BEND, MOST_BEND)


func _swipe_power() -> float:
	var time := maxf(0.05, _now() - _times[0])
	return clampf((_line[0].y - _line[-1].y) / time / 14.0, 0.15, 1.0)


func refresh() -> void:
	var view := get_viewport().get_visible_rect().size
	# Wide screens need a wider lens to keep both ball and pins in view.
	_camera.fov = maxf(23.0, rad_to_deg(2.0 * atan(tan(deg_to_rad(19.5)) * view.x / view.y)))
	var near := 0.0
	if state != READY and not _gutter and _blocked == 0.0:
		near = clampf(ball.y / HEAD, 0.0, 1.0)
	elif state != READY and _knocked > 0:
		near = 1.0
	near = near * near * (3.0 - 2.0 * near)
	_camera.position = Vector3(0, lerpf(4.6, 3.6, near), lerpf(4.7, 1.4, near))
	_camera.look_at(Vector3(0, 0, lerpf(-3.35, -6.6, near)))

	var wide := half()
	_lane.scale.x = wide * 2.0
	for side in 2:
		_rails[side].position = Vector3((side * 2 - 1) * (wide + 0.4), 0.0, -4.2)
	if state == READY:
		ball = Vector2(from_x, 0)
		_spin = 0.0
	_ball.visible = ball.y > END
	_ball.position = Vector3(ball.x, BALL - (0.22 if _gutter else 0.0), ball.y)
	_ball.rotation.x = ball.y / BALL * 0.6 + 0.35
	_ball.rotation.z = -_bend * 0.02 * ball.y if state == ROLLING else 0.0
	_post.visible = plan[frame].post
	_post.position = Vector3(post_x(_clock), 0.35, POST_AT)
	for i in 10:
		var node := _pin_nodes[i]
		node.visible = pin_time[i] != -2.0 and pins[i].y > END
		node.position = Vector3(pins[i].x, 0, pins[i].y)
		if pin_time[i] >= 0.0:
			var lean := minf(1.0, pin_time[i] / FALL)
			var axis := Vector3(pin_lean[i].y, 0, -pin_lean[i].x).normalized()
			node.basis = Basis(axis, lean * lean * PI * 0.48) if axis != Vector3.ZERO else Basis()
			node.position.y = PIN * 0.7 * lean
		else:
			node.basis = Basis()
	_draw_line()
	_card.text = card()
	_card.position = Vector2(0, hud.area().position.y - 30.0)
	_card.size = Vector2(view.x, 40)


## Dashes along the coming throw, the first part only.
func _draw_line() -> void:
	var shown := _show_line and state == READY
	for i in _dots.size():
		_dots[i].visible = shown
		if shown:
			var part := (i + 1.0) / (_dots.size() + 3.0)
			var x := lerpf(from_x, to_x, part) + bend * 4.0 * part * (1.0 - part)
			_dots[i].position = Vector3(x, 0.01, part * HEAD)
