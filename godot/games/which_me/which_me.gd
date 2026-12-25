extends Node2D
## Which One Is Me: a crowd of walkers that all look alike, and one of them is
## yours. Hold your button and it stands still and turns; let go and it walks the
## way it looks. Find out who you are, then walk out of the door.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

const CROWD := 22
const GOAL := 3
const MOST_ROUNDS := 9
const SPEED := 92.0
const TURN := 2.5  # radians a second, always clockwise
const BODY := 21.0
const DOOR := 74.0  # half its width
const LIGHT := 82.0
const CAUGHT := 0.4  # seconds one may stand in the light
const LONGEST := 28.0
const SHOW := 2.8  # seconds to see who was who

enum { WALK, SHOWN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var round_ := 0
var clock := 0.0  # in this phase
var winner := -1
var me := PackedInt32Array([0, 0, 0, 0])  # which walker belongs to each corner
var at := PackedVector2Array()
var look := PackedFloat32Array()  # angle
var still: Array[bool] = []
var door := 0  # side of the room: left, top, right, bottom
var spot := Vector2.ZERO  # middle of the light

var hud := Hud.new()
var seats := Seats.new()

var _next := PackedFloat32Array()  # until one of the crowd changes its mind
var _awake := PackedInt32Array([0, 0, 0, 0])  # presses this round
var _lit_for := PackedFloat32Array([0, 0, 0, 0])
var _skill := 0.0
var _knows: Array[bool] = [false, false, false, false]  # computers
var _wait := PackedFloat32Array([0, 0, 0, 0])
var _puffs: Array[Vector3] = []  # where someone was caught, and time left
var _steps := 0.0


func _ready() -> void:
	hud.setup(self, "which_me", "WHICH ME", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_on_press)
	restart()


func restart() -> void:
	phase = LOBBY
	round_ = 0
	_puffs.clear()
	seats.lobby()


func _begin() -> void:
	_skill = seats.skill()
	hud.show_hint("Hold: yours stops and turns. Reach the door", 9.0)
	_new_round()


func room() -> Rect2:
	return seats.field().grow(-BODY)


## The middle of the door, on the wall.
func door_at() -> Vector2:
	var here := room()
	var middle := here.get_center()
	return [Vector2(here.position.x, middle.y), Vector2(middle.x, here.position.y),
		Vector2(here.end.x, middle.y), Vector2(middle.x, here.end.y)][door]


## It opens wider when a round drags on.
func door_half() -> float:
	return DOOR * (1.0 + clampf((clock - 12.0) / 12.0, 0.0, 1.0))


func _new_round() -> void:
	round_ += 1
	phase = WALK
	clock = 0.0
	winner = -1
	door = rng.randi_range(0, 3)
	hud.message.text = "First to %d" % GOAL
	var here := room()
	at.resize(CROWD)
	look.resize(CROWD)
	still.resize(CROWD)
	_next.resize(CROWD)
	var inward := here.get_center() - door_at()
	for i in CROWD:
		at[i] = here.position + here.size * Vector2(rng.randf(), rng.randf())
		if i < 4:
			# Players all start equally far from the door, with room to look round.
			at[i] = door_at() + inward * rng.randf_range(1.45, 1.6) + inward.orthogonal() * rng.randf_range(-0.7, 0.7)
		look[i] = rng.randf() * TAU
		still[i] = false
		_next[i] = rng.randf_range(0.2, 3.0)
	for seat in Seats.COUNT:
		me[seat] = seat
		_awake[seat] = 0
		_lit_for[seat] = 0.0
		_forget(seat)
		_wait[seat] = rng.randf_range(0.5, 1.5)
		seats.light(seat, false)
		seats.badge(seat, "")
	_move_light()


func _on_press(seat: int) -> void:
	if phase == WALK:
		_awake[seat] += 1
		if seats.human[seat]:
			hud.play("tap", 0.8 + seat * 0.1)


func _forget(seat: int) -> void:
	_knows[seat] = false


func _move_light() -> void:
	var inward := (room().get_center() - door_at())
	var reach := inward.length()
	inward /= reach
	spot = door_at() + inward * (reach * 0.5 + sin(clock * 0.9) * reach * 0.12) \
		+ inward.orthogonal() * sin(clock * 0.75 + round_) * 190.0


func in_light(who: int) -> bool:
	return at[who].distance_squared_to(spot) < (LIGHT - 6.0) * (LIGHT - 6.0)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i].z -= delta
		if _puffs[i].z <= 0.0:
			_puffs.remove_at(i)
	if phase == SHOWN:
		if clock >= SHOW:
			if seats.points.max() >= GOAL or round_ >= MOST_ROUNDS:
				phase = LOBBY
				seats.finish()
			else:
				_new_round()
		return
	_steps += delta
	_move_light()
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			_think(seat, delta)
	_walk(delta)
	if phase == WALK and clock >= LONGEST:
		_show(-1)


func _walk(delta: float) -> void:
	var here := room()
	var low := here.position
	var high := here.end
	for i in CROWD:
		var owner_ := me.find(i)
		if owner_ >= 0:
			still[i] = seats.held[owner_]
		else:
			_next[i] -= delta
			# The crowd never stands in the light.
			if still[i] and (_next[i] <= 0.0 or in_light(i)):
				still[i] = false
				_next[i] = rng.randf_range(1.2, 4.5)
			elif not still[i] and _next[i] <= 0.0 and not in_light(i):
				still[i] = true
				_next[i] = rng.randf_range(0.3, 1.9)
		if still[i]:
			look[i] = fposmod(look[i] + TURN * delta, TAU)
			continue
		var to := at[i] + Vector2.from_angle(look[i]) * SPEED * delta
		if to.x < low.x or to.x > high.x or to.y < low.y or to.y > high.y:
			var edge := to.clamp(low, high)
			if owner_ >= 0 and _awake[owner_] > 0 and _through(edge):
				at[i] = edge
				_show(owner_)
				return
			var way := Vector2.from_angle(look[i])
			if to.x < low.x or to.x > high.x:
				way.x = absf(way.x) if to.x < low.x else -absf(way.x)
			if to.y < low.y or to.y > high.y:
				way.y = absf(way.y) if to.y < low.y else -absf(way.y)
			look[i] = fposmod(way.angle(), TAU)
			to = edge
		at[i] = to
	for seat in Seats.COUNT:
		var who := me[seat]
		if still[who] and in_light(who):
			_lit_for[seat] += delta
			if _lit_for[seat] >= CAUGHT:
				_catch(seat)
		else:
			_lit_for[seat] = 0.0


func _through(edge: Vector2) -> bool:
	var gap := door_at()
	var along := absf(edge.y - gap.y) if door in [0, 2] else absf(edge.x - gap.x)
	var off := absf(edge.x - gap.x) if door in [0, 2] else absf(edge.y - gap.y)
	return off < 2.0 and along < door_half()


## Standing in the light: you wake up as somebody else.
func _catch(seat: int) -> void:
	_lit_for[seat] = 0.0
	_puffs.append(Vector3(at[me[seat]].x, at[me[seat]].y, 0.9))
	hud.play("bad", 1.3)
	hud.shake(6)
	var far := -1
	for tries in 40:
		var other := rng.randi_range(0, CROWD - 1)
		if me.has(other):
			continue
		if far < 0 or at[other].distance_to(door_at()) > at[far].distance_to(door_at()):
			far = other
		if tries > 5 and far >= 0:
			break
	still[me[seat]] = false
	_next[me[seat]] = 1.0
	me[seat] = far
	_forget(seat)
	seats.badge(seat, "?")


func _show(seat: int) -> void:
	phase = SHOWN
	clock = 0.0
	winner = seat
	for other in Seats.COUNT:
		seats.badge(other, "")
	if seat < 0:
		hud.play("bad")
		return
	seats.score(seat, 1)
	seats.light(seat)
	hud.play("great")
	hud.buzz(40)
	hud.shake(8)
	hud.burst(at[me[seat]], Ui.ACCENT, 34)


## Seconds a corner must keep holding to look at the middle of the door.
func turn_left(seat: int) -> float:
	var who := me[seat]
	return fposmod((door_at() - at[who]).angle() - look[who], TAU) / TURN


## A computer does not know who it is either. Each time it holds it may spot
## itself; then it turns towards the door, not very exactly.
func _think(seat: int, delta: float) -> void:
	_wait[seat] -= delta
	if _wait[seat] > 0.0:
		return
	if seats.held[seat]:
		seats.act(seat, false)
		_wait[seat] = rng.randf_range(0.7, 1.7)
		if _knows[seat]:
			_wait[seat] = at[me[seat]].distance_to(door_at()) / SPEED * rng.randf_range(0.8, 1.3) + 0.3
			if rng.randf() < lerpf(0.14, 0.04, _skill):
				_forget(seat)
	elif _knows[seat] and in_light(me[seat]) and rng.randf() < 0.7:
		_wait[seat] = 0.3
	else:
		seats.act(seat, true)
		if not _knows[seat]:
			_knows[seat] = rng.randf() < lerpf(0.2, 0.4, _skill)
		_wait[seat] = rng.randf_range(0.5, 1.4)
		if _knows[seat]:
			_wait[seat] = maxf(0.05, turn_left(seat) + rng.randfn(0.0, lerpf(0.15, 0.06, _skill)))


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if phase == LOBBY:
		return
	var here := seats.field()
	if phase == WALK:
		Shapes.disc(self, spot, LIGHT, Color(0.24, 0.24, 0.24))
		Shapes.ring(self, spot, LIGHT, 0.05, Color.WHITE)
	draw_rect(here, Color.WHITE if phase == WALK else Ui.DIM, false, 5.0)
	_draw_door()
	for i in CROWD:
		if phase == WALK or not me.has(i):
			_draw_walker(i, Color.WHITE if phase == WALK else Ui.DIM)
	for puff in _puffs:
		var grow := 1.0 - puff.z / 0.9
		Shapes.ring(self, Vector2(puff.x, puff.y), 30.0 + 50.0 * grow, 0.15, Color.WHITE)
	if phase == SHOWN:
		# The big moment: everybody sees who they were.
		var pop := minf(1.0, clock * 5.0)
		for seat in Seats.COUNT:
			var spot_ := at[me[seat]].clamp(here.position + Vector2(56, 56), here.end - Vector2(56, 56))
			var ink := Ui.ACCENT if seat == winner else Color.WHITE
			draw_line(seats.corner(seat).lerp(spot_, 0.12), spot_, ink, 5.0)
		for seat in Seats.COUNT:
			var spot_ := at[me[seat]].clamp(here.position + Vector2(56, 56), here.end - Vector2(56, 56))
			var ink := Ui.ACCENT if seat == winner else Color.WHITE
			var size := (54.0 + (sin(clock * 9.0) * 5.0 if seat == winner else 0.0)) * pop
			Shapes.disc(self, spot_, size, ink)
			Shapes.disc(self, spot_, size - 7.0, Color.BLACK)
			Seats.mark(self, seat, spot_, size * 0.55)


func _draw_door() -> void:
	var middle := door_at()
	var out := (middle - room().get_center()).normalized()
	middle += out * BODY
	var along := out.orthogonal() * door_half()
	draw_line(middle - along, middle + along, Color.BLACK, 12.0)
	for side in [-1.0, 1.0]:
		draw_line(middle + along * side + out * 14.0, middle + along * side - out * 26.0, Ui.ACCENT, 12.0)
	# An arrow, so the way out reads from every side of the phone.
	var beat := 6.0 * sin(clock * 5.0)
	var tip := middle + out * (6.0 + beat)
	var wing := out.orthogonal() * 30.0
	draw_colored_polygon(PackedVector2Array([tip, tip - out * 34.0 + wing, tip - out * 34.0 - wing]), Ui.ACCENT)


## A round body with two feet and two eyes on the side it walks towards.
func _draw_walker(i: int, ink: Color) -> void:
	var way := Vector2.from_angle(look[i])
	var side := way.orthogonal()
	var swing := 0.0 if still[i] or phase != WALK else sin(_steps * 13.0 + i * 1.7) * 9.0
	var here := at[i]
	Shapes.disc(self, here + side * 14.0 + way * (swing * 1.3 + 4.0), 10.0, ink)
	Shapes.disc(self, here - side * 14.0 + way * (4.0 - swing * 1.3), 10.0, ink)
	Shapes.disc(self, here, BODY + 2.0, Color.BLACK)
	Shapes.disc(self, here, BODY - 2.0, ink)
	Shapes.disc(self, here + way * 11.0 + side * 7.0, 4.5, Color.BLACK)
	Shapes.disc(self, here + way * 11.0 - side * 7.0, 4.5, Color.BLACK)
