extends Node3D
## Spot Kick: one kicks, one keeps, and then they change over. During the run-up
## the kicker drags to a corner and leans that way for all to see. Change your
## mind late and the keeper is fooled, but the shot is wilder.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Figure := preload("res://games/spot_kick/figure.gd")

enum Phase { READY, RUN, FLY, REST, OVER }

const KICKS := 5
const MOST := 10  # kicks each, sudden death included; then it is a draw
const READY_TIME := 0.7
const RUN_TIME := 1.6
const FLY_TIME := 0.56
const REST_TIME := 1.15
const HALF := 3.0  # of the goal
const HIGH := 2.35
const SPOT := 8.0
const BALL := 0.17
const WIDEST := 3.25  # where a full drag aims: just past the post
const TALLEST := 2.6
const REACH := 2.55  # how far hands get to a side
const DIVE_TIME := 0.42
const ARMS := 0.6  # a ball this near the body or hands is stopped
const SWIPE := 46.0
const PULL := 190.0  # finger travel to the very corner

var rng := RandomNumberGenerator.new()
var phase := Phase.READY
var kicker := 0
var first := 0  # who kicks first
var kicks: Array[int] = [0, 0]
var clock := 0.0
var aim := Vector2.ZERO  # x from -1 to 1, y from 0 to 1
var lean := 0.0  # what the keeper sees
var dive := Vector2.ZERO  # where the hands go, in units of the goal
var dived := -1.0  # seconds since; below 0 not yet
var target := Vector2.ZERO  # where the ball crosses the line
var result := ""  # goal, saved or missed

var hud := Hud.new()
var duel := Duel.new()
var _since := 9.0  # since the aim last changed its mind
var _held_x := 0.0
var _fingers := {}  # finger -> {side, from}
var _plan := {}  # what the computer means to do
var _pressed: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _camera := Camera3D.new()
var _runner := Figure.new()
var _keeper := Figure.new()
var _ball: MeshInstance3D
var _skins: Array[StandardMaterial3D] = []  # of the ball: edge and white
var _patches: Array[MeshInstance3D] = []
var _mark: MeshInstance3D
var _net: Array[MeshInstance3D] = []
var _tints: Array[StandardMaterial3D] = []


func _ready() -> void:
	hud.setup(self, "spot_kick", "SPOT KICK", "")
	duel.setup(self, hud, KICKS)
	_build()
	first = 1
	restart()


func _build() -> void:
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(_camera)
	var white := Ui.paint(Color.WHITE)
	var grey := Ui.paint(Color(0.4, 0.4, 0.4))
	var grass := Ui.block(Vector3(16, 0.1, 21), Ui.paint(Color(0.1, 0.1, 0.1)))
	grass.position = Vector3(0, -0.06, 5)
	add_child(grass)
	for x: float in [-HALF - 0.07, HALF + 0.07]:
		_block(Vector3(0.14, HIGH + 0.14, 0.14), Vector3(x, HIGH / 2.0 + 0.07, 0), white)
	_block(Vector3(HALF * 2.0 + 0.28, 0.14, 0.14), Vector3(0, HIGH + 0.07, 0), white)
	# The net: a few lines at the back.
	for i in 9:
		_net.append(_block(Vector3(0.025, HIGH, 0.025), Vector3((i - 4) * 0.74, HIGH / 2.0, -1.3), grey))
	for i in 4:
		_net.append(_block(Vector3(HALF * 2.0, 0.025, 0.025), Vector3(0, 0.3 + i * 0.66, -1.3), grey))
	# Lines on the grass.
	_block(Vector3(16, 0.01, 0.08), Vector3(0, 0, 0), grey)
	_block(Vector3(11, 0.01, 0.08), Vector3(0, 0, 4), grey)
	for x: float in [-5.5, 5.5]:
		_block(Vector3(0.08, 0.01, 4), Vector3(x, 0, 2), grey)
	_block(Vector3(0.24, 0.012, 0.24), Vector3(0, 0, SPOT), white)
	_tints = [Ui.lit(Ui.ACCENT), Ui.lit(Color.WHITE)]
	add_child(_runner)
	add_child(_keeper)
	_skins = [Ui.paint(Color.BLACK), Ui.paint(Color.WHITE)]
	_skins[1].render_priority = 1
	_ball = Ui.ball(BALL, _skins[1])
	var rim := _skins[0]
	rim.cull_mode = BaseMaterial3D.CULL_FRONT
	_ball.add_child(Ui.ball(BALL * 1.25, rim))
	for way: Vector3 in [Vector3.UP, Vector3.LEFT, Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD]:
		var patch := Ui.ball(0.07, Ui.paint(Color.BLACK))
		patch.position = way * BALL * 0.75
		_ball.add_child(patch)
		_patches.append(patch)
	add_child(_ball)
	_mark = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.24
	torus.outer_radius = 0.32
	torus.rings = 24
	torus.ring_segments = 4
	_mark.mesh = torus
	_mark.material_override = Ui.paint(Ui.ACCENT)
	_mark.rotation.x = PI / 2.0
	add_child(_mark)


func _block(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var node := Ui.block(size, material)
	node.position = at
	add_child(node)
	return node


func restart() -> void:
	first = 1 - first if duel.two else 0
	kicks = [0, 0]
	duel.begin("")
	_new_kick(first)


func _new_kick(side: int) -> void:
	kicker = side
	phase = Phase.READY
	clock = 0.0
	aim = Vector2.ZERO
	lean = 0.0
	dive = Vector2.ZERO
	dived = -1.0
	result = ""
	_since = 9.0
	_held_x = 0.0
	_fingers.clear()
	_plan = {}
	if not duel.two:
		_plan = _kick_plan() if side == 1 else _keep_plan()
	var number := kicks[side] + 1
	hud.title.text = "KICK %d OF %d" % [number, KICKS] if number <= KICKS else "SUDDEN DEATH"
	if duel.two:
		hud.show_hint("%s kicks: drag to aim. The other dives" % ["Below", "Above"][side], 99.0)
	else:
		hud.show_hint("DRAG TO A CORNER AS YOU RUN" if side == 0 else "SEE THE LEAN, THEN SWIPE TO DIVE", 99.0)
	for figure: Figure in [_runner, _keeper]:
		var who := side if figure == _runner else 1 - side
		figure.wear(_tints[who], who == 1)
	refresh()


## How the screen maps to the goal: which way right and up are.
func facing() -> Vector2:
	if duel.two:
		return Vector2.ONE if kicker == 0 else -Vector2.ONE
	return Vector2.ONE if kicker == 0 else Vector2(-1, 1)


## The kicker may move the aim until the foot meets the ball.
func set_aim(to: Vector2) -> void:
	if phase != Phase.READY and phase != Phase.RUN:
		return
	aim = Vector2(clampf(to.x, -1.0, 1.0), clampf(to.y, 0.0, 1.0))
	if absf(aim.x - _held_x) > 0.45:
		_since = 0.0
		_held_x = aim.x


## One dive only. `to` runs like the aim.
func set_dive(to: Vector2) -> void:
	if dived >= 0.0 or phase not in [Phase.READY, Phase.RUN, Phase.FLY]:
		return
	dive = Vector2(clampf(to.x, -1.0, 1.0) * REACH, clampf(0.35 + to.y * 1.8, 0.3, 2.2))
	dived = 0.0
	hud.play("whoosh", 1.1)


## Seconds until the foot meets the ball; below 0 it is on its way.
func until_kick() -> float:
	if phase == Phase.READY:
		return READY_TIME - clock + RUN_TIME
	return RUN_TIME - clock if phase == Phase.RUN else -clock


func advance(delta: float) -> void:
	if phase == Phase.OVER:
		return
	clock += delta
	_since += delta
	if dived >= 0.0:
		dived += delta
	if not duel.two and phase != Phase.REST:
		_computer()
	lean = lerpf(lean, aim.x, 1.0 - exp(-9.0 * delta))
	match phase:
		Phase.READY:
			if clock >= READY_TIME:
				clock -= READY_TIME
				phase = Phase.RUN
				hud.play("tick", 0.8)
		Phase.RUN:
			if clock >= RUN_TIME:
				clock -= RUN_TIME
				_kick()
		Phase.FLY:
			if clock >= FLY_TIME:
				_arrive()
		Phase.REST:
			if clock >= REST_TIME:
				_next()


## A change of mind in the last half second makes the shot wilder.
func _kick() -> void:
	phase = Phase.FLY
	duel.hide_switch()
	var late := clampf(1.0 - _since / 0.5, 0.0, 1.0)
	var wild := 0.1 + late * 0.42
	target = Vector2(aim.x * WIDEST, 0.25 + aim.y * (TALLEST - 0.25))
	target += Vector2(rng.randfn() * wild, rng.randfn() * wild * 0.6)
	target.y = maxf(target.y, BALL)
	hud.play("hit", 1.1)
	hud.buzz(20)


## Hands and middle of the keeper, on the goal line.
func keeper_at() -> Array[Vector2]:
	var share := ease(clampf(dived / DIVE_TIME, 0.0, 1.0), 0.6) if dived >= 0.0 else 0.0
	var hands := Vector2(0, 1.35).lerp(dive, share) if dived >= 0.0 else Vector2(0, 1.35)
	return [hands, Vector2(hands.x * 0.55, lerpf(0.95, clampf(hands.y * 0.75 + 0.1, 0.35, 1.6), share))]


func _arrive() -> void:
	var body := keeper_at()
	# From the hands to the feet: legs stop a low ball too.
	var feet := body[1] - (body[0] - body[1]).normalized() * 0.7
	var near := Geometry2D.get_closest_point_to_segment(target, body[0], feet)
	phase = Phase.REST
	clock = 0.0
	kicks[kicker] += 1
	var kicked := kicker == 0 or duel.two
	if absf(target.x) > HALF - BALL * 0.5 or target.y > HIGH - BALL * 0.5:
		result = "missed"
		hud.play("bad" if kicked else "good", 1.1)
		hud.show_hint("Over the bar" if target.y > HIGH - BALL * 0.5 else "Wide", 2.0)
	elif target.distance_to(near) < ARMS:
		result = "saved"
		hud.play("bad" if kicker == 0 and not duel.two else "great", 1.2)
		hud.show_hint("Saved", 2.0)
		hud.shake(6)
		hud.burst(_on_screen(), Color.WHITE, 14)
	else:
		result = "goal"
		duel.point(kicker)
		hud.play("great" if kicked else "bad")
		hud.show_hint("Goal", 2.0)
		hud.shake(8)
		hud.burst(_on_screen(), Ui.ACCENT if kicker == 0 else Color.WHITE, 26)
	hud.buzz(35)


func _on_screen() -> Vector2:
	return _camera.unproject_position(Vector3(target.x, target.y, 0))


## Nobody can catch up any more, or sudden death has been decided.
func decided() -> bool:
	var ahead := duel.points[0] - duel.points[1]
	if kicks.max() <= KICKS:
		return ahead > KICKS - kicks[1] or -ahead > KICKS - kicks[0]
	return kicks[0] == kicks[1] and ahead != 0


func _next() -> void:
	if decided():
		phase = Phase.OVER
		duel.finish()
	elif kicks[0] == MOST and kicks[1] == MOST:
		phase = Phase.OVER
		hud.finish_match("It is a draw", "%d - %d" % duel.points)
	else:
		_new_kick(1 - kicker)


# --- The computer -----------------------------------------------------------

## A beginner leans where it kicks from the start; a good one shows the other
## side first, now and then.
func _kick_plan() -> Dictionary:
	var skill := duel.skill()
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var goal := Vector2(side * rng.randf_range(0.45, lerpf(0.7, 0.86, skill)), rng.randf_range(0.0, 0.8))
	if rng.randf() < 0.1:
		goal.x *= 0.15
	return {"goal": goal, "fake": rng.randf() < skill * 0.9, "at": rng.randf_range(0.22, 0.42) - skill * 0.12, "from": rng.randf_range(0.7, 1.3)}


## Looks at the lean just before the kick, and goes that way if it noticed.
func _keep_plan() -> Dictionary:
	var skill := duel.skill()
	return {"reads": rng.randf() < lerpf(0.3, 1.0, skill), "guess": [-1.0, 1.0, 0.0][rng.randi_range(0, 2)],
		"high": rng.randf_range(0.0, 0.9), "at": lerpf(0.34, 0.08, skill) + rng.randf_range(-0.05, 0.1)}


func _computer() -> void:
	var left := until_kick()
	if kicker == 1:
		if left > 0.0 and left < _plan.from:
			var faking: bool = _plan.fake and left > _plan.at
			set_aim(_plan.goal * Vector2(-1.0 if faking else 1.0, 1.0))
	elif dived < 0.0 and left <= _plan.at:
		var way: float = _plan.guess
		if _plan.reads:
			way = 0.0 if absf(lean) < 0.2 else signf(lean) * clampf(absf(lean) + 0.2, 0.0, 1.0)
		if way != 0.0:
			set_dive(Vector2(way, _plan.high))
		else:
			_plan.at = -9.0


# --- Input ------------------------------------------------------------------

func _process(delta: float) -> void:
	for side in 2 if duel.two else 1:
		_keys(side, delta)
	advance(minf(delta, 0.033))
	refresh()


## Held keys move the aim, or dive the way they point.
func _keys(side: int, delta: float) -> void:
	var now := duel.keys(side)
	var fresh := now != Vector2.ZERO and _pressed[side] == Vector2.ZERO
	_pressed[side] = now
	if now == Vector2.ZERO:
		return
	var way := Vector2(now.x, -now.y) * facing()
	if side == kicker:
		set_aim(aim + way * delta * 1.7)
	elif fresh:
		set_dive(Vector2(way.x, 0.45 + way.y * 0.5))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			var side := duel.side_at(event.position)
			_fingers[event.index] = {"side": side, "from": event.position}
		else:
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var finger: Dictionary = _fingers[event.index]
		var by: Vector2 = (event.position - finger.from) * Vector2(1, -1) * facing()
		if finger.side == kicker:
			set_aim(by / PULL)
		elif by.length() > SWIPE:
			# The way of the swipe counts, not its length.
			by = by.normalized()
			set_dive(Vector2(by.x if absf(by.x) > 0.35 else 0.0, clampf(0.35 + by.y * 0.9, 0.0, 1.0)))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_fingers.clear()


# --- Drawing ----------------------------------------------------------------

func refresh() -> void:
	_look()
	# The runner: from the left, leaning where the aim is.
	var run := clampf(clock / RUN_TIME, 0.0, 1.0) if phase == Phase.RUN else 0.0 if phase == Phase.READY else 1.0
	var pace := sin(clock * 15.0) * 0.7 if phase == Phase.RUN else 0.0
	if phase == Phase.FLY:
		pace = -1.1 * (1.0 - clock / FLY_TIME)
	_runner.position = Vector3(lerpf(-1.3, -0.32, run), 0.98 + absf(pace) * 0.05, lerpf(SPOT + 3.6, SPOT + 0.4, run))
	_runner.rotation = Vector3(-0.12 * run, 0, -lean * 0.5)
	_runner.move(pace, 0.1 if phase != Phase.REST or result != "goal" else 1.0)
	var body := keeper_at()
	var up := (body[0] - body[1]).normalized()
	_keeper.position = Vector3(body[1].x, body[1].y, 0.3)
	_keeper.rotation.z = Vector2.UP.angle_to(Vector2(up.x, -up.y)) * -1.0
	_keeper.move(0.12 if dived < 0.0 else 0.3, 0.35 if dived < 0.0 else 1.0)
	_ball.position = _ball_at()
	_ball.rotation.x = -clock * 14.0 if phase == Phase.FLY else 0.0
	# Only shown when no person is keeping: it would give the kick away.
	_mark.visible = kicker == 0 and not duel.two and phase in [Phase.READY, Phase.RUN] and aim != Vector2.ZERO
	if _mark.visible:
		_mark.position = Vector3(aim.x * WIDEST, 0.25 + aim.y * (TALLEST - 0.25), 0.05)


func _ball_at() -> Vector3:
	var spot := Vector3(0, BALL, SPOT)
	var end := Vector3(target.x, target.y, 0)
	match phase:
		Phase.READY, Phase.RUN:
			return spot
		Phase.FLY:
			return spot.lerp(end, clock / FLY_TIME) + Vector3(0, sin(clock / FLY_TIME * PI) * 0.25, 0)
	if result == "saved":
		var away := minf(clock, 0.7)
		return Vector3(end.x * (1.0 + away * 0.4), maxf(BALL, end.y + away * 1.5 - away * away * 7.0), 0.5 + away * 4.0)
	if result == "goal":
		return Vector3(end.x, maxf(BALL, end.y - clock * clock * 6.0), -minf(clock * 8.0, 1.1))
	return end + Vector3(end.x * clock * 0.4, clock * 0.5, -clock * 14.0)


## Alone you see the goal when you kick, and the kicker when you keep. Two people
## share one view, turned towards whoever kicks.
func _look() -> void:
	var screen := get_viewport().get_visible_rect().size
	var tall := maxf(1.0, screen.x / screen.y / 0.5625)
	var behind := kicker == 1 and not duel.two
	for line in _net:
		line.visible = not behind
	# From behind the goal the ball would pass behind the bar: draw it on top.
	if _skins[0].no_depth_test != behind:
		for skin in _skins:
			skin.no_depth_test = behind
		for patch in _patches:
			patch.visible = not behind
	if behind:
		# From far and high, so the kicker shows above the bar and is not tiny.
		_camera.position = Vector3(0, 8.7, -15.6)
		_camera.fov = rad_to_deg(2.0 * atan(0.216 * tall))
		_camera.v_offset = -0.4
		_camera.look_at(Vector3(0, 0.9, 3.0))
	else:
		_camera.position = Vector3(0, 5.6, 17.5)
		_camera.fov = rad_to_deg(2.0 * atan(0.222 * tall))
		_camera.v_offset = 1.9 if kicker == 1 else -1.35
		_camera.look_at(Vector3(0, 1.0, 3.2), Vector3.DOWN if kicker == 1 else Vector3.UP)
