extends Node3D
## Last Stone: slide four stones each up the ice. Only stones nearer the middle
## than the other side's best one count. A stone thrown aside bends back, so it
## can go round a guard, and rubbing the ice carries it farther.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Discs := preload("res://shared/discs.gd")
const FineAim := preload("res://shared/fine_aim.gd")

enum Phase { AIM, THINK, SHOW, SLIDE, REST, OVER }

const SIZE := Vector2(4.8, 15.0)  # y runs towards the thrower
const MIDDLE := Vector2(2.4, 3.2)
const HOUSE := 1.6
const RINGS := [1.6, 1.1, 0.62, 0.2]
const STONE := 0.3
const START := Vector2(2.4, 14.0)
const NEAREST := 8.4  # a stone that stops before this line is taken off
const BACK := 1.0  # and one that goes past this
const EACH := 4
const ENDS := 3
const FAST := 9.6
const ICE := 2.3  # speed lost a second
const RUBBED := 1.55
const BEND := 14.0  # a stone thrown aside would be back in line after this far
const WIDEST := 0.42  # radians either side
const LEAST := 0.1
const TALL := 0.2
const BY_ME := 1.7  # the computer's stones slide this much quicker

var rng := RandomNumberGenerator.new()
var phase := Phase.AIM
var turn := 0
var leads := 0  # throws first in this end
var end := 1
var thrown := 0
var score: Array[int] = [0, 0]
var discs := Discs.new()
var sides: Array[int] = []  # whose each stone is
var rub := 0.0  # 0 to 1
var shot := Vector2.ZERO  # x is the angle, y the power

var hud := Hud.new()
var duel := Duel.new()
var _aim := FineAim.new()
var _bend := 0.0  # radians a unit of way
var _spare := 0.0
var _wait := 0.0
var _plans: Array = []
var _best: Array = []
var _trial: Discs
var _trial_bend := 0.0
var _camera := Camera3D.new()
var _stones: Array[Node3D] = []
var _dots: Array[MeshInstance3D] = []
var _marks: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _accent: StandardMaterial3D


func _ready() -> void:
	hud.setup(self, "last_stone", "LAST STONE", "")
	duel.setup(self, hud, EACH)
	_aim.released.connect(func(pull: Vector2) -> void: throw(_shot_of(pull)))
	add_child(_aim)
	_build()
	restart()


func _build() -> void:
	Ui.light_scene(self)
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(_camera)
	var ice := Ui.block(Vector3(SIZE.x, 0.1, SIZE.y - 0.4), Ui.paint(Color(0.1, 0.1, 0.1)))
	ice.position = Vector3(0, -0.06, SIZE.y / 2.0 + 0.2)
	add_child(ice)
	for x: float in [-SIZE.x / 2.0, SIZE.x / 2.0]:
		_bar(Vector3(x, 0, SIZE.y / 2.0 + 0.2), Vector3(0.07, 0.02, SIZE.y - 0.4), Color.WHITE)
	_bar(Vector3(0, 0, NEAREST), Vector3(SIZE.x, 0.012, 0.07), Color(0.5, 0.5, 0.5))
	_bar(Vector3(0, 0, BACK), Vector3(SIZE.x, 0.012, 0.07), Color(0.5, 0.5, 0.5))
	_bar(Vector3(0, 0, (START.y + BACK) / 2.0), Vector3(0.03, 0.006, START.y - BACK), Color(0.3, 0.3, 0.3))
	var greys := [0.62, 0.14, 0.42, 0.95]
	for i in RINGS.size():
		var ring := _disc(RINGS[i], 0.012, Ui.paint(Color(greys[i], greys[i], greys[i])), 40)
		ring.position = Vector3(0, 0.004 + i * 0.006, MIDDLE.y)
		add_child(ring)
	_accent = Ui.lit(Ui.ACCENT)
	var white := Ui.lit(Color.WHITE)
	var black := Ui.paint(Color.BLACK)
	for i in EACH * 2:
		var mine := i < EACH
		var stone := Node3D.new()
		# A black foot keeps the stone apart from the rings.
		for part in [[STONE * 1.13, 0.05, 0.02, black], [STONE, TALL, 0.13, _accent if mine else white],
				[STONE * 0.62, 0.02, 0.235, black], [STONE * 0.36, 0.02, 0.25, _accent if mine else white]]:
			var mesh := _disc(part[0], part[1], part[3], 20)
			mesh.position.y = part[2]
			stone.add_child(mesh)
		if mine:
			var grip := Ui.block(Vector3(0.09, 0.09, STONE * 1.3), _accent)
			grip.position.y = 0.29
			stone.add_child(grip)
		add_child(stone)
		_stones.append(stone)
	var dot := Ui.paint(Color.WHITE)
	for i in 22:
		var node := Ui.block(Vector3(0.07, 0.012, 0.13), dot)
		add_child(node)
		_dots.append(node)
	for i in 2:
		_marks.append(_bar(Vector3.ZERO, Vector3(0.95, 0.02, 0.08), Color.WHITE))
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.93
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 4
	_ring.mesh = torus
	_ring.material_override = dot
	add_child(_ring)


func _bar(at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := Ui.block(size, Ui.paint(color))
	node.position = at
	add_child(node)
	return node


static func _disc(radius: float, high: float, material: Material, sides_of: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = high
	mesh.radial_segments = sides_of
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = material
	return node


func restart() -> void:
	score = [0, 0]
	end = 1
	duel.begin("")
	# The last stone is worth having. It is yours at first; from the eighth rival
	# on, theirs.
	leads = 1 - leads if duel.two else int(duel.rival < 8)
	_new_end()
	hud.show_hint("PULL BACK AND LET GO", 99.0)


func _new_end() -> void:
	discs = _board()
	sides.clear()
	thrown = 0
	hud.title.text = "END %d OF %d" % [end, ENDS] if end <= ENDS else "ONE MORE END"
	hud.score("%d - %d" % score)
	_next_stone(leads)


func _board() -> Discs:
	var board := Discs.new()
	board.size = Vector2(1000, 1000)  # stones that leave the ice are taken off
	board.mouth = 0.0
	board.drag = ICE
	board.lively = 0.86
	return board


func _next_stone(side: int) -> void:
	turn = side
	discs.add(START, STONE)
	sides.append(side)
	rub = 0.0
	shot = Vector2.ZERO
	phase = Phase.AIM if side == 0 or duel.two else Phase.THINK
	_aim.begin(Vector2(0, -0.7) if side == 0 else Vector2(0, 0.7))
	_count_left()
	if phase == Phase.THINK:
		_plans = ideas()
		_best = []
		_trial = null
		_wait = 0.25
	elif thrown > 0:
		var who := "Your stone" if not duel.two else "Below" if side == 0 else "Above"
		var number := sides.count(side)
		hud.show_hint("%s: %s" % [who, "last one" if number == EACH else "%d of %d" % [number, EACH]], 4.0)
	refresh()


## The rows of marks show the stones each side still has.
func _count_left() -> void:
	for side in 2:
		duel.points[side] = EACH - sides.count(side) + int(side == turn and phase != Phase.SLIDE)
	duel.queue_redraw()


## A pull on the screen as angle and power. Half the angle, for a finer aim;
## the other side of the table pulls the other way.
func _shot_of(pull: Vector2) -> Vector2:
	if turn == 1:
		pull = -pull
	if pull.length() < LEAST or pull.y > -0.02:
		return Vector2.ZERO
	return Vector2(clampf(Vector2.UP.angle_to(pull) * 0.5, -WIDEST, WIDEST), pull.length())


func can_throw() -> bool:
	return phase == Phase.AIM


func throw(aim: Vector2) -> void:
	if phase in [Phase.SLIDE, Phase.REST, Phase.OVER] or aim.y < LEAST:
		return
	# Ice is never quite the same.
	var power := minf(aim.y, 1.0) * (1.0 + rng.randfn() * 0.012)
	discs.clear()
	discs.velocity[-1] = Vector2.UP.rotated(aim.x) * power * FAST
	_bend = -aim.x * 2.0 / BEND
	phase = Phase.SLIDE
	thrown += 1
	shot = Vector2.ZERO
	rub = 0.0
	_spare = 0.0
	_count_left()
	duel.hide_switch()
	hud.play("whoosh", 0.7)
	hud.buzz(12)
	if turn == 0 or duel.two:
		hud.show_hint("RUB THE ICE TO GO FARTHER", 3.0)
	else:
		hud.show_hint("", 0.0)


## Rubbing works on your own stone, and on theirs once it is past the middle.
func can_rub() -> bool:
	return phase == Phase.SLIDE and (turn == 0 or duel.two or discs.at[-1].y < MIDDLE.y)


## One step of a board on which the last stone was thrown. Returns the bend
## that is left: a knock ends it.
static func slide(board: Discs, bend: float) -> float:
	var last := board.at.size() - 1
	var way := board.velocity[last]
	if bend != 0.0 and way != Vector2.ZERO:
		board.velocity[last] = way.rotated(bend * way.length() * Discs.DT)
	var before := board.knock
	board.knock = 0.0
	if not board.step():
		return INF
	if board.knock > 0.0:
		bend = 0.0
	board.knock = maxf(board.knock, before)
	for i in board.at.size():
		var at := board.at[i]
		if board.in_play(i) and (at.x < STONE * 0.6 or at.x > SIZE.x - STONE * 0.6 or at.y < BACK - STONE):
			board.take(i)
	return bend


func advance(delta: float) -> void:
	rub = maxf(0.0, rub - delta * 1.8)
	match phase:
		Phase.THINK:
			_wait -= delta
			_ponder()
		Phase.SHOW:
			_wait -= delta
			if _wait <= 0.0:
				throw(shot)
		Phase.SLIDE:
			_slide(delta * (1.0 if turn == 0 or duel.two else BY_ME))
		Phase.REST:
			_wait -= delta
			if _wait <= 0.0:
				_after_end()


func _slide(delta: float) -> void:
	discs.drag = lerpf(ICE, RUBBED, rub if can_rub() else 0.0)
	_spare += delta
	while _spare >= Discs.DT * 0.999:
		_spare -= Discs.DT
		_bend = slide(discs, _bend)
		if _bend == INF:
			_stop()
			return
	if discs.knock > 0.2:
		hud.play("hit", 0.9 + discs.knock / FAST * 0.5)
		hud.buzz(int(10 + discs.knock * 4.0))
		if discs.knock > 3.0:
			hud.shake(4)
	discs.knock = 0.0


func _stop() -> void:
	discs.drag = ICE
	if discs.in_play(-1 + discs.at.size()) and discs.at[-1].y > NEAREST:
		discs.take(discs.at.size() - 1)
		hud.show_hint("Too short: taken off", 2.0)
		hud.play("bad", 1.2)
	else:
		hud.play("tick", 0.8)
	if thrown < EACH * 2:
		_next_stone(1 - turn)
		return
	var count := counting(discs)
	phase = Phase.REST
	_wait = 1.9
	if count[1] > 0:
		score[count[0]] += count[1]
		leads = count[0]
		var mine: bool = count[0] == 0 or duel.two
		var who: String = ["Below scores", "Above scores"][count[0]] if duel.two else ["You score", "They score"][count[0]]
		hud.show_hint("%s %d" % [who, count[1]], 3.0)
		hud.play("great" if mine else "bad")
		hud.shake(5)
	else:
		hud.show_hint("Nobody scores", 3.0)
	hud.score("%d - %d" % score)


func _after_end() -> void:
	if end >= ENDS and score[0] != score[1]:
		phase = Phase.OVER
		duel.points = score.duplicate()
		duel.finish()
		return
	end += 1
	_new_end()


## [the side that counts, how many of its stones do].
func counting(board: Discs) -> Array:
	var near: Array[float] = [INF, INF]
	for i in board.at.size():
		if i < sides.size():
			near[sides[i]] = minf(near[sides[i]], board.at[i].distance_to(MIDDLE))
	var side := 0 if near[0] < near[1] else 1
	var many := 0
	for i in board.at.size():
		var far := board.at[i].distance_to(MIDDLE)
		if sides[i] == side and far < near[1 - side] and far < HOUSE + STONE:
			many += 1
	return [side, many]


## The angle and power that stop a stone here if nothing is in the way.
func to_reach(spot: Vector2) -> Vector2:
	var far := START.y - spot.y
	return Vector2(clampf((spot.x - START.x) / (far * (1.0 - far / BEND)), -WIDEST, WIDEST), sqrt(2.0 * ICE * far) / FAST)


## Throws worth trying: to the middle, round a guard, at each stone, a guard.
func ideas() -> Array:
	var found: Array = []
	for x: float in [0.0, 0.35, -0.35, 0.7, -0.7]:
		found.append(to_reach(MIDDLE + Vector2(x, 0.15)))
	found.append(to_reach(Vector2(MIDDLE.x, 6.2)))
	for i in discs.at.size() - 1:
		if sides[i] != turn and discs.in_play(i):
			found.append(Vector2(to_reach(discs.at[i]).x, 0.95))
			found.append(Vector2(to_reach(discs.at[i]).x, 0.8))
	return found


## How the ice looks for the thrower after a throw: stones that count, and how
## near the best ones are.
func worth(board: Discs) -> float:
	var count := counting(board)
	var value := float(count[1]) * (3.0 if count[0] == turn else -3.0)
	for i in board.at.size():
		var near := maxf(0.0, 2.2 - board.at[i].distance_to(MIDDLE))
		value += near * (0.7 if sides[i] == turn else -0.7)
	return value


## A throw on a second board, to the end.
func foresee(aim: Vector2) -> float:
	var board := _start_trial(aim)
	var bend := _trial_bend
	for i in 900:
		bend = slide(board, bend)
		if bend == INF:
			break
	return worth(board)


func _start_trial(aim: Vector2) -> Discs:
	var board: Discs = discs.copy()
	board.velocity[-1] = Vector2.UP.rotated(aim.x) * aim.y * FAST
	_trial_bend = -aim.x * 2.0 / BEND
	return board


## Tries its ideas a part at a time, so no frame is long.
func _ponder() -> void:
	for i in 260:
		if _trial == null:
			if _plans.is_empty():
				break
			_trial = _start_trial(_plans[-1])
		_trial_bend = slide(_trial, _trial_bend)
		if _trial_bend == INF:
			var aim: Vector2 = _plans.pop_back()
			var value := worth(_trial) + rng.randfn() * lerpf(2.5, 0.1, duel.skill())
			if _best.is_empty() or value > _best[1]:
				_best = [aim, value]
			_trial = null
	if _plans.is_empty() and _wait <= 0.0:
		var skill := duel.skill()
		shot = _best[0] + Vector2(rng.randfn() * lerpf(0.05, 0.008, skill), rng.randfn() * lerpf(0.055, 0.01, skill))
		phase = Phase.SHOW
		_wait = 0.4


func _process(delta: float) -> void:
	_aim.enabled = phase == Phase.AIM
	if phase == Phase.AIM:
		shot = _shot_of(_aim.pull)
	elif can_rub() and Input.is_action_pressed("ui_accept"):
		rub = minf(rub + delta * 4.0, 0.8)
	advance(minf(delta, 0.033))
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and can_rub():
		if rub == 0.0:
			hud.play("tick", 1.5)
		rub = minf(1.0, rub + event.relative.length() / 420.0)


func refresh() -> void:
	# The far side of the table sees the ice from its own end. The camera is far
	# away and narrow, so the rings are not small, and the sheet stays clear of
	# the score and the hint on every screen.
	var turned := turn == 1 and duel.two and phase != Phase.OVER
	var screen := get_viewport().get_visible_rect().size
	_camera.fov = rad_to_deg(2.0 * atan(maxf(0.121, 0.216 * screen.x / screen.y)))
	_camera.v_offset = 1.24 if turned else -0.44
	_camera.position = Vector3(0, 18, 31.8)
	_camera.look_at(Vector3(0, 0, 7.9), Vector3.DOWN if turned else Vector3.UP)
	var used: Array[int] = [0, 0]
	for i in sides.size():
		var node := _stones[sides[i] * EACH + used[sides[i]]]
		used[sides[i]] += 1
		node.visible = discs.in_play(i)
		if node.visible:
			node.position = _world(discs.at[i])
	for side in 2:
		for i in range(used[side], EACH):
			_stones[side * EACH + i].visible = false
	_show_aim()
	# While it slides, a ring shows how hard the ice is rubbed; between throws it
	# marks the stone that counts.
	_ring.visible = false
	if phase == Phase.SLIDE and rub > 0.02 and can_rub() and discs.in_play(discs.at.size() - 1):
		_ring.visible = true
		_ring.position = _world(discs.at[-1]) + Vector3(0, 0.05, 0)
		_ring.scale = Vector3.ONE * (0.42 + rub * 0.4)
	elif phase == Phase.REST:
		var count := counting(discs)
		var near := INF
		for i in discs.at.size():
			if sides[i] == count[0] and count[1] > 0 and discs.at[i].distance_to(MIDDLE) < near:
				near = discs.at[i].distance_to(MIDDLE)
				_ring.visible = true
				_ring.position = _world(discs.at[i]) + Vector3(0, 0.05, 0)
				_ring.scale = Vector3.ONE * 0.5


func _world(at: Vector2) -> Vector3:
	return Vector3(at.x - SIZE.x / 2.0, 0, at.y)


## Dots along the bent way, and two bars: where the stone stops by itself, and
## how far rubbing can carry it.
func _show_aim() -> void:
	var on := shot.y >= LEAST and phase in [Phase.AIM, Phase.SHOW]
	var speed := shot.y * FAST
	var short := minf(speed * speed / (2.0 * ICE), START.y)
	var long := minf(speed * speed / (2.0 * RUBBED), START.y)
	for i in _dots.size():
		var far := 0.6 + i * 0.6
		_dots[i].visible = on and far < short
		if _dots[i].visible:
			_dots[i].position = _world(_along(far)) + Vector3(0, 0.03, 0)
	for i in 2:
		_marks[i].visible = on and (i == 0 or phase == Phase.AIM) and _along([short, long][i]).y > BACK
		if _marks[i].visible:
			_marks[i].position = _world(_along([short, long][i])) + Vector3(0, 0.05, 0)
			_marks[i].scale.x = 1.0 if i == 0 else 0.55


func _along(far: float) -> Vector2:
	return START + Vector2(shot.x * far * (1.0 - far / BEND), -far)
