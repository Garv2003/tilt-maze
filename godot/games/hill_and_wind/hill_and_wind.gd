extends Node2D
## Hill and Wind: two forts with a hill between them take turns to shoot. Pull
## back to set angle and power, and allow for the wind. Shells dig craters, so
## the hill can also be shot away. A fort takes three hits.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Sides := preload("res://shared/sides.gd")
const Shapes := preload("res://shared/shapes.gd")
const FineAim := preload("res://shared/fine_aim.gd")

enum Phase { AIM, THINK, FLY, REST, OVER }

const FIELD := Vector2(664, 980)
const COLUMN := 4.0
const COLUMNS := 167
const LEVEL := 850.0  # height of the flat ground
const DEEPEST := 950.0
const FAST := 850.0
const PULL := 660.0  # downwards
const SHELL := 9.0
const CRATER := 46.0
const FORT := 27.0  # half its side
const NEAR := 52.0  # a blast this close is a hit
const LIVES := 3
const STEP := 1.0 / 120
const REST := 0.9
const SHOW := 0.35

var rng := RandomNumberGenerator.new()
var phase := Phase.AIM
var turn := 0
var starter := 0
var heights := PackedFloat32Array()  # the top of the ground, column by column
var forts: Array[float] = [70.0, 594.0]
var lives: Array[int] = [LIVES, LIVES]
var wind := 0.0  # sideways pull; above 0 blows right
var shell := Vector2.ZERO
var way := Vector2.ZERO
var shots: Array[int] = [0, 0]

var hud := Hud.new()
var duel := Sides.new()
var _aim := FineAim.new()
var _land := Node2D.new()
var _wait := 0.0
var _spare := 0.0
var _plan := Vector2.ZERO
var _since_move := 0  # rival shots at the fort where it is now
var _last: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # the shot before
var _trail: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _boom := 0.0
var _boom_at := Vector2.ZERO
var _hurt := -1
var _shown: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # where forts are drawn
var _changed := true


func _ready() -> void:
	hud.setup(self, "hill_and_wind", "HILL AND WIND", "")
	duel.setup(self, hud, LIVES)
	duel.plain = true
	Shapes.prepare(self)
	Shapes.prepare(_land)
	_land.show_behind_parent = true
	_land.draw.connect(_draw_land)
	add_child(_land)
	_aim.released.connect(shoot)
	add_child(_aim)
	get_viewport().size_changed.connect(func() -> void:
		_changed = true
		_land.queue_redraw())
	starter = 1
	restart()


func restart() -> void:
	starter = 1 - starter if duel.two else 0
	lives = [LIVES, LIVES]
	shots = [0, 0]
	duel.begin("")
	hud.show_hint("PULL BACK AND LET GO", 99.0)
	_make_land()
	_last = [Vector2.ZERO, Vector2.ZERO]
	_trail = [PackedVector2Array(), PackedVector2Array()]
	_since_move = 0
	_boom = 0.0
	turn = starter
	_new_wind()
	_begin_turn()


func _make_land() -> void:
	heights.resize(COLUMNS)
	var high := rng.randf_range(170.0, 330.0)
	var middle := FIELD.x / 2.0 + rng.randf_range(-45, 45)
	var wide := rng.randf_range(85.0, 120.0)
	var lump := rng.randf_range(0.0, TAU)
	for i in COLUMNS:
		var x := i * COLUMN
		var off := (x - middle) / wide
		var bumps := sin(x * 0.021 + lump) * 14.0 + sin(x * 0.047 + lump * 2.0) * 7.0
		heights[i] = LEVEL + bumps - high * exp(-off * off)
	forts = [rng.randf_range(55, 110), FIELD.x - rng.randf_range(55, 110)]
	for side in 2:
		_flatten(side)
		_shown[side] = fort_at(side)
	_land.queue_redraw()


## A level place under a fort.
func _flatten(side: int) -> void:
	var y := ground(forts[side])
	for i in COLUMNS:
		if absf(i * COLUMN - forts[side]) < FORT + 6.0:
			heights[i] = y


func ground(x: float) -> float:
	return heights[clampi(roundi(x / COLUMN), 0, COLUMNS - 1)]


func fort_at(side: int) -> Vector2:
	return Vector2(forts[side], ground(forts[side]) - FORT)


func muzzle(side: int) -> Vector2:
	return fort_at(side) + Vector2(0, -FORT)


## The same wind for one shot each. Early rivals live where it is calmer.
func _new_wind() -> void:
	var most := 110.0 if duel.two else lerpf(55.0, 170.0, duel.skill())
	wind = roundf(rng.randf_range(-1.0, 1.0) * most / 10.0) * 10.0


func _begin_turn() -> void:
	phase = Phase.AIM if turn == 0 or duel.two else Phase.THINK
	var before := _last[turn]
	_aim.begin(before if before != Vector2.ZERO else Vector2(0.4 if turn == 0 else -0.4, -0.5))
	_wait = 0.25
	_plan = Vector2.ZERO
	if duel.two and shots[0] + shots[1] > 0:
		hud.show_hint("%s side" % ("Left" if turn == 0 else "Right"), 99.0)
	_changed = true


func can_shoot() -> bool:
	return phase == Phase.AIM


func shoot(shot: Vector2) -> void:
	if phase in [Phase.FLY, Phase.REST, Phase.OVER]:
		return
	_last[turn] = shot
	shots[turn] += 1
	shell = muzzle(turn)
	way = shot * FAST
	_trail[turn] = PackedVector2Array([shell])
	_spare = 0.0
	phase = Phase.FLY
	duel.hide_switch()
	hud.show_hint("", 0.0)
	hud.play("hit", 0.8)
	hud.buzz(15)


func advance(delta: float) -> void:
	_boom = maxf(0.0, _boom - delta * 2.4)
	for side in 2:
		_shown[side] = _shown[side].move_toward(fort_at(side), 320.0 * delta)
		_changed = _changed or _shown[side] != fort_at(side)
	match phase:
		Phase.THINK:
			_changed = true
			_wait -= delta
			if _wait <= 0.0:
				if _plan == Vector2.ZERO:
					_plan = _rival_shot()
					_wait = SHOW
				else:
					shoot(_plan)
		Phase.FLY:
			_changed = true
			# No waiting about for the computer's shells.
			_spare += delta * (1.0 if turn == 0 or duel.two else 1.6)
			while _spare >= STEP and phase == Phase.FLY:
				_spare -= STEP
				_fly()
		Phase.REST:
			_changed = true
			_wait -= delta
			if _wait <= 0.0:
				_next()


func _fly() -> void:
	way += Vector2(wind, PULL) * STEP
	shell += way * STEP
	var path := _trail[turn]
	if path[-1].distance_to(shell) > 20.0:
		path.append(shell)
		_trail[turn] = path
	if shell.distance_to(fort_at(1 - turn)) < FORT + SHELL + 6.0 or _in_ground(shell):
		_explode()
	elif shell.x < -30.0 or shell.x > FIELD.x + 30.0:
		phase = Phase.REST
		_wait = 0.4
		hud.play("tick", 0.6)
		hud.show_hint("Too far", 2.0)


func _in_ground(at: Vector2) -> bool:
	return at.x >= 0.0 and at.x <= FIELD.x and at.y >= ground(at.x)


func _explode() -> void:
	_boom = 1.0
	_boom_at = shell
	phase = Phase.REST
	_wait = REST
	var other := 1 - turn
	# The fort is asked before the ground falls away under it.
	var hit := shell.distance_to(fort_at(other)) < NEAR
	for i in COLUMNS:
		var off := i * COLUMN - shell.x
		if absf(off) < CRATER:
			var low := shell.y + sqrt(CRATER * CRATER - off * off)
			heights[i] = clampf(maxf(heights[i], low), 0.0, DEEPEST)
	for side in 2:
		_flatten(side)
	_land.queue_redraw()
	hud.play("hit", 0.6)
	hud.shake(6 if not hit else 11)
	hud.buzz(30)
	hud.burst(to_screen(shell), Ui.ACCENT if hit and turn == 0 else Color.WHITE, 30 if hit else 14)
	_hurt = -1
	if turn == 1:
		_since_move += 1
	if hit:
		_hurt = other
		lives[other] -= 1
		duel.point(turn)
		hud.play("great" if turn == 0 or duel.two else "bad")
		hud.show_hint("Hit!" if turn == 0 or duel.two else "They hit you", 2.0)
	else:
		var gap := shell.x - forts[other]
		var toward := gap * (1.0 if turn == 0 else -1.0)
		hud.show_hint("A little too far" if toward > 0.0 and toward < 130.0 else "A little short" if toward < 0.0 and toward > -130.0
			else "Into the hill" if absf(shell.x - FIELD.x / 2.0) < 130.0 else "Missed", 2.0)


func _next() -> void:
	if lives[1 - turn] <= 0:
		phase = Phase.OVER
		duel.finish()
		return
	if _hurt >= 0:
		_move_fort(_hurt)
		_hurt = -1
	turn = 1 - turn
	if turn == starter:
		_new_wind()
	_begin_turn()


## A fort that was hit moves, so the same shot does not work again.
func _move_fort(side: int) -> void:
	var before := forts[side]
	var low := 45.0 if side == 0 else FIELD.x - 165.0
	while absf(forts[side] - before) < 45.0:
		forts[side] = rng.randf_range(low, low + 120.0)
	_flatten(side)
	_land.queue_redraw()
	_trail[1 - side] = PackedVector2Array()
	if side == 0:
		_since_move = 0
	hud.play("whoosh", 0.8)


## Where a shot comes down: the ground or fort it meets first.
func foresee(side: int, shot: Vector2) -> Vector2:
	var at := muzzle(side)
	var by := shot * FAST
	var goal := fort_at(1 - side)
	var time := 1.0 / 40
	for i in 260:
		by += Vector2(wind, PULL) * time
		at += by * time
		if at.distance_to(goal) < FORT + SHELL + 6.0 or _in_ground(at) or at.x < -30.0 or at.x > FIELD.x + 30.0:
			break
	return at


## The shot that comes nearest to the other fort.
func best_shot(side: int) -> Vector2:
	var out := 1.0 if side == 0 else -1.0
	var goal := fort_at(1 - side)
	var best := Vector2(out * 0.5, -0.6)
	var least := INF
	for steep: float in [0.6, 0.8, 0.95, 1.1, 1.25, 1.4]:
		var low := 0.5
		var high := 1.0
		# Farther with more power, so halve the way to it.
		for i in 9:
			var power := (low + high) / 2.0
			var shot := Vector2(cos(steep) * out, -sin(steep)) * power
			var end := foresee(side, shot)
			var far := end.distance_to(goal)
			if far < least:
				least = far
				best = shot
			if (end.x - goal.x) * out < 0.0:
				low = power
			else:
				high = power
	return best


## Wrong at first, and nearer with every shell at the same place.
func _rival_shot() -> Vector2:
	var wrong := lerpf(0.18, 0.04, duel.skill()) * pow(0.8, _since_move)
	return (best_shot(1) * (1.0 + rng.randfn() * wrong)).rotated(rng.randfn() * wrong * 0.4).limit_length(1.0)


func _process(delta: float) -> void:
	_aim.enabled = phase == Phase.AIM
	if _aim.pull != Vector2.ZERO and phase == Phase.AIM:
		_changed = true
	advance(minf(delta, 0.033))
	if _changed or _boom > 0.0:
		_changed = false
		refresh()


func refresh() -> void:
	queue_redraw()


func _by() -> float:
	return hud.fit(FIELD).size.x / FIELD.x


func to_screen(at: Vector2) -> Vector2:
	return hud.fit(FIELD).position + at * _by()


## Drawn again only when a shell has dug into it.
func _draw_land() -> void:
	_land.draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	var top := PackedVector2Array()
	for i in COLUMNS:
		_land.draw_rect(Rect2(i * COLUMN - COLUMN / 2.0, heights[i], COLUMN, FIELD.y - 12.0 - heights[i]), Color(0.17, 0.17, 0.17))
		top.append(Vector2(i * COLUMN, heights[i]))
	_land.draw_polyline(top, Color.WHITE, 6.0)


func _draw() -> void:
	draw_set_transform(hud.fit(FIELD).position, 0.0, Vector2(_by(), _by()))
	_draw_wind()
	for side in 2:
		_draw_fort(side)
	if phase == Phase.AIM:
		for at in _trail[turn]:
			Shapes.disc(self, at, 4.0, Color(0.5, 0.5, 0.5))
	var pull := _aim.pull if phase == Phase.AIM else _plan if phase == Phase.THINK else Vector2.ZERO
	if pull != Vector2.ZERO:
		_draw_aim(pull)
	if phase == Phase.FLY:
		for at in _trail[turn]:
			Shapes.disc(self, at, 4.5, Color(0.6, 0.6, 0.6))
		if shell.y < 0.0:
			draw_colored_polygon(PackedVector2Array([Vector2(shell.x, 86), Vector2(shell.x - 16, 112), Vector2(shell.x + 16, 112)]), Color.WHITE)
		else:
			Shapes.disc(self, shell, SHELL + 4.0, Color.BLACK)
			Shapes.disc(self, shell, SHELL, Ui.ACCENT if turn == 0 else Color.WHITE)
	if _boom > 0.0:
		# Not Shapes.ring: it paints a new picture for every new thickness.
		var wide := CRATER * (1.4 - _boom * 0.6)
		draw_arc(_boom_at, wide * (1.0 - _boom * 0.25), 0.0, TAU, 40, Color.WHITE, wide * maxf(0.1, _boom * 0.5))
	draw_set_transform(Vector2.ZERO)


func _draw_wind() -> void:
	var font := ThemeDB.fallback_font
	var names := ["Left", "Right"] if duel.two else ["You", "Rival %d" % duel._facing]
	draw_string(font, Vector2(0, 34), names[0], HORIZONTAL_ALIGNMENT_LEFT, 220, 32, Ui.ACCENT if turn == 0 else Color(1, 1, 1, 0.6))
	draw_string(font, Vector2(FIELD.x - 220, 34), names[1], HORIZONTAL_ALIGNMENT_RIGHT, 220, 32, Color.WHITE if turn == 1 else Color(1, 1, 1, 0.6))
	var middle := Vector2(FIELD.x / 2.0, 58)
	draw_string(font, Vector2(middle.x - 150, 24), "Wind %d" % roundi(absf(wind) / 10.0) if wind != 0.0 else "No wind",
		HORIZONTAL_ALIGNMENT_CENTER, 300, 28)
	if wind != 0.0:
		var tip := middle + Vector2(signf(wind) * (18.0 + absf(wind) * 0.55), 0)
		var tail := middle - (tip - middle)
		draw_line(tail, tip, Color.WHITE, 8.0)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(signf(wind) * 20.0, 0), tip + Vector2(0, -15), tip + Vector2(0, 15)]), Color.WHITE)


## A square block with a round roof below, a pointed one above; a barrel, and
## a window for each hit it can still take.
func _draw_fort(side: int) -> void:
	var at := _shown[side]
	var tone := Ui.ACCENT if side == 0 else Color.WHITE
	var pull := _aim.pull if phase == Phase.AIM and turn == side else _plan if phase == Phase.THINK and turn == side else _last[side]
	if pull == Vector2.ZERO:
		pull = Vector2(0.5 if side == 0 else -0.5, -0.6)
	var top := at + Vector2(0, -FORT)
	draw_line(top, top + pull.normalized() * 36.0, Color.BLACK, 24.0)
	draw_line(top, top + pull.normalized() * 32.0, tone, 13.0)
	var box := Rect2(at - Vector2(FORT, FORT), Vector2(FORT, FORT) * 2.0)
	draw_rect(box.grow(5), Color.BLACK)
	if side == 0:
		Shapes.disc(self, top, 19.0, tone)
	else:
		draw_colored_polygon(PackedVector2Array([top + Vector2(-22, 1), top + Vector2(0, -20), top + Vector2(22, 1)]), tone)
	draw_rect(box, tone)
	for i in lives[side]:
		var spot := at + Vector2((i - (lives[side] - 1) / 2.0) * 16.0, 4)
		draw_rect(Rect2(spot - Vector2(5, 9), Vector2(10, 18)), Color.BLACK)


## The first part of the way, and how hard.
func _draw_aim(pull: Vector2) -> void:
	var tone := Ui.ACCENT if turn == 0 else Color.WHITE
	var from := muzzle(turn)
	draw_line(from - pull.normalized() * 34.0, from - pull.normalized() * (34.0 + pull.length() * 70.0), tone, 10.0)
	var at := from
	var by := pull * FAST
	for i in 30:
		by += Vector2(wind, PULL) / 60.0
		at += by / 60.0
		if i % 3 == 2:
			Shapes.disc(self, at, 5.5, tone)
	draw_string(ThemeDB.fallback_font, Vector2(FIELD.x / 2.0 - 200, 126), "Power %d" % roundi(pull.length() * 100.0),
		HORIZONTAL_ALIGNMENT_CENTER, 400, 32)
