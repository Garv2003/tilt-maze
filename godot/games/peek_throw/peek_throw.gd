extends Node2D
## Peek and Throw: four snow forts. Hold your button to stand up; the longer you
## stand the truer your aim, but only those who stand can be hit. Let go to
## throw and duck. A short tap picks the next target. Every fort has three hats.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

enum { LOBBY, PLAY, REST }

const HATS := 3
const TAP := 0.18  # shorter than this only changes the target
const NARROW := 1.35  # seconds until the aim is as good as it gets
const WILD := 0.42  # radians either side at first
const TRUE := 0.045
const SPEED := 860.0
const HEAD := 36.0
const DIZZY := 1.1  # seconds down after a hit
const LONGEST := 70.0
const BONUS := 2  # for the last one with a hat

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var hats: Array[int] = [HATS, HATS, HATS, HATS]
var target: Array[int] = [1, 2, 3, 0]
var up := PackedFloat32Array([0, 0, 0, 0])  # seconds the button is down; 0 is ducked
var dizzy := PackedFloat32Array([0, 0, 0, 0])
var balls: Array = []  # {at, way, from, to, far}

var hud := Hud.new()
var seats := Seats.new()
var _skill := 0.0  # asked once a match, because it reads a file
var _wait := PackedFloat32Array([0, 0, 0, 0])
var _stay := PackedFloat32Array([0, 0, 0, 0])
var _seen: Array = [null, null, null, null]  # the ball each computer has judged
var _rise := PackedFloat32Array([0, 0, 0, 0])  # as drawn, 0 to 1
var _splats: Array = []
var _forts := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _middle := Vector2.ZERO
var _hats := Node2D.new()


func _ready() -> void:
	hud.setup(self, "peek_throw", "PEEK AND THROW", "")
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_on_press)
	seats.released.connect(_on_release)
	Shapes.prepare(self)
	_hats.show_behind_parent = true
	_hats.draw.connect(_draw_hats)
	add_child(_hats)
	get_viewport().size_changed.connect(_build, CONNECT_DEFERRED)
	restart()


func restart() -> void:
	phase = LOBBY
	_clear()
	seats.lobby()
	refresh()


func _clear() -> void:
	_build()
	clock = 0.0
	hats = [HATS, HATS, HATS, HATS]
	target = [1, 2, 3, 0]
	up.fill(0.0)
	dizzy.fill(0.0)
	_rise.fill(0.0)
	balls.clear()
	_splats.clear()
	for seat in Seats.COUNT:
		_wait[seat] = rng.randf_range(0.8, 2.2)


func _begin() -> void:
	_clear()
	_skill = seats.skill()
	phase = PLAY
	hud.score("3 hats each")
	hud.show_hint("Hold to stand and aim. Let go to throw", 9.0)


## Where a fort stands. Worked out again only when the screen changes.
func fort(seat: int) -> Vector2:
	return _forts[seat]


func _build() -> void:
	_hats.queue_redraw()
	var room := seats.field()
	_middle = room.get_center()
	for seat in Seats.COUNT:
		_forts[seat] = _middle + (seats.corner(seat) - _middle).sign() * Vector2(room.size.x * 0.36, room.size.y * 0.35)


func standing(seat: int) -> bool:
	return up[seat] >= TAP and dizzy[seat] <= 0.0


## Getting down takes a moment, so ducking at the last instant is too late.
func seen(seat: int) -> bool:
	return dizzy[seat] <= 0.0 and _rise[seat] > 0.25


## Radians a throw may be off to either side, for the time stood.
func spread(seat: int) -> float:
	return lerpf(WILD, TRUE, ease(clampf((up[seat] - TAP) / NARROW, 0.0, 1.0), 0.55))


func _on_press(seat: int) -> void:
	if phase == PLAY and dizzy[seat] <= 0.0:
		up[seat] = 0.0001


func _on_release(seat: int) -> void:
	if phase != PLAY or up[seat] <= 0.0:
		return
	if up[seat] < TAP:
		_turn(seat)
	else:
		_throw(seat)
	up[seat] = 0.0


## On to the next fort that still has a hat.
func _turn(seat: int) -> void:
	for i in Seats.COUNT:
		target[seat] = Seats.next_seat(target[seat])
		if target[seat] != seat and hats[target[seat]] > 0:
			break
	if seats.human[seat]:
		hud.play("tick", 1.2)


func _throw(seat: int) -> void:
	var from := fort(seat)
	var to := fort(target[seat])
	var way := (to - from).normalized().rotated(rng.randf_range(-1.0, 1.0) * spread(seat))
	balls.append({"at": from + way * 40.0, "way": way, "from": seat, "to": target[seat],
		"far": from.distance_to(to) - 40.0, "gone": 0.0})
	hud.play("whoosh", 1.1 + rng.randf() * 0.2)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	for seat in Seats.COUNT:
		dizzy[seat] = maxf(0.0, dizzy[seat] - delta)
		if up[seat] > 0.0:
			up[seat] += delta
		_rise[seat] = move_toward(_rise[seat], 1.0 if standing(seat) else 0.0, delta * (9.0 if standing(seat) else 4.5))
	for splat: Dictionary in _splats:
		splat.age += delta
	_splats = _splats.filter(func(splat: Dictionary) -> bool: return splat.age < 0.5)
	if phase == REST:
		if clock >= 1.8:
			phase = LOBBY
			seats.finish()
		return
	if clock >= 9.0 and clock - delta < 9.0:
		hud.show_hint("A short tap picks the next target", 7.0)
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			_think(seat, delta)
	_fly(delta)
	if hats.filter(func(many: int) -> bool: return many > 0).size() <= 1 or clock >= LONGEST:
		_end()


func _fly(delta: float) -> void:
	for ball: Dictionary in balls.duplicate():
		ball.at += ball.way * SPEED * delta
		ball.gone += SPEED * delta
		# It comes down at the fort it was meant for.
		if ball.gone < ball.far:
			continue
		balls.erase(ball)
		var other: int = ball.to
		var near: bool = ball.at.distance_to(fort(other)) < HEAD + 10.0
		_splats.append({"at": ball.at, "age": 0.0})
		if near and seen(other):
			_hit(ball.from, other)
		elif near:
			hud.play("tick", 0.6)


func _hit(from: int, other: int) -> void:
	up[other] = 0.0
	var soft := hats[from] == 0
	dizzy[other] = DIZZY * (0.5 if soft else 1.0)
	hud.play("hit", 1.3 if soft else 1.0)
	if soft or hats[other] == 0:
		return
	hats[other] -= 1
	_hats.queue_redraw()
	seats.score(from, 1)
	hud.shake(6)
	hud.buzz(35)
	hud.burst(fort(other), Color.WHITE, 18)
	if hats[other] == 0:
		hud.play("bad")
		hud.show_hint("No hats left: %s throws soft snow" % Seats.NAMES[other], 3.0)
		for seat in Seats.COUNT:
			if target[seat] == other:
				_turn(seat)


func _end() -> void:
	phase = REST
	clock = 0.0
	up.fill(0.0)
	var most: int = hats.max()
	for seat in Seats.COUNT:
		if hats[seat] == most:
			seats.score(seat, BONUS)
			seats.light(seat)
	var left := hats.count(most)
	hud.show_hint("%s has the last hat: +%d" % [Seats.NAMES[hats.find(most)], BONUS] if left == 1 else "Most hats: +%d" % BONUS, 3.0)
	hud.play("great")


## Seconds until a ball that may hit reaches this fort, or 99.
func danger(seat: int) -> float:
	var least := 99.0
	for ball: Dictionary in balls:
		if ball.to == seat:
			least = minf(least, (ball.far - ball.gone) / SPEED)
	return least


# --- The computer -----------------------------------------------------------

## Stands up now and then, longer when it is good, and ducks from a ball if it
## sees it in time.
func _think(seat: int, delta: float) -> void:
	var skill := _skill
	if dizzy[seat] > 0.0:
		seats.act(seat, false)
		_wait[seat] = rng.randf_range(0.3, 1.2)
		return
	if up[seat] > 0.0:
		_stay[seat] -= delta
		for ball: Dictionary in balls:
			if ball.to == seat and not is_same(ball, _seen[seat]) and ball.far - ball.gone < SPEED * lerpf(0.25, 0.4, skill):
				_seen[seat] = ball
				if rng.randf() < lerpf(0.25, 0.75, skill):
					_stay[seat] = 0.0
		if _stay[seat] <= 0.0:
			seats.act(seat, false)
			_wait[seat] = lerpf(1.7, 0.45, skill) * rng.randf_range(0.5, 1.4)
		return
	seats.act(seat, false)
	_wait[seat] -= delta
	if _wait[seat] <= 0.0 and danger(seat) > 0.9:
		# Somebody who is standing, if there is one; the kit's tap would do the same.
		var others := range(4).filter(func(other: int) -> bool: return other != seat and hats[other] > 0)
		var easy := others.filter(standing)
		if not easy.is_empty() and rng.randf() < 0.3 + skill * 0.6:
			others = easy
		if others.is_empty():
			return
		target[seat] = others[rng.randi_range(0, others.size() - 1)]
		_stay[seat] = TAP + lerpf(0.7, 1.1, skill) * rng.randf_range(0.7, 1.3)
		seats.act(seat, true)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


# --- Drawing ----------------------------------------------------------------

func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if phase == LOBBY:
		return
	for seat in Seats.COUNT:
		if phase == PLAY and seats.human[seat] and not standing(seat):
			_draw_choice(seat)
	for seat in Seats.COUNT:
		if phase == PLAY and standing(seat):
			_draw_aim(seat)
	for seat in Seats.COUNT:
		_draw_fort(seat)
	for ball: Dictionary in balls:
		# Up and down again, so it grows in the middle of its way.
		var high := sin(clampf(ball.gone / ball.far, 0.0, 1.0) * PI)
		var wide := 13.0 + high * 8.0
		Shapes.disc(self, ball.at, wide + 5.0, Color.BLACK)
		if hats[ball.from] > 0:
			Shapes.disc(self, ball.at, wide, Color.WHITE)
		else:
			Shapes.ring(self, ball.at, wide, 0.3, Color.WHITE)
	for splat: Dictionary in _splats:
		for i in 7:
			var out: Vector2 = Vector2.from_angle(i * TAU / 7.0) * (14.0 + splat.age * 90.0)
			Shapes.disc(self, splat.at + out, 7.0 * (1.0 - splat.age * 2.0), Color.WHITE)


## Ducked people see a small arrow to whom they would throw at.
func _draw_choice(seat: int) -> void:
	var way := (fort(target[seat]) - fort(seat)).normalized()
	var at := fort(seat) + way * 100.0
	var side := way.orthogonal() * 13.0
	draw_colored_polygon(PackedVector2Array([at + way * 20.0, at + side, at - side]), Color(0.7, 0.7, 0.7))


## The wedge a throw can go to. Everybody sees who is being aimed at.
func _draw_aim(seat: int) -> void:
	var from := fort(seat)
	var to := fort(target[seat])
	var off := spread(seat)
	var far := from.distance_to(to)
	var way := (to - from) / far
	var tone := Ui.ACCENT if seats.human[seat] and seats.human.count(true) == 1 else Color(0.55, 0.55, 0.55)
	for side: float in [-1.0, 1.0]:
		draw_line(from + way.rotated(off * side) * 78.0, from + way.rotated(off * side) * (far - 60.0), tone, 5.0)


func _draw_fort(seat: int) -> void:
	var here := fort(seat)
	var middle := _middle
	var way := (middle - here).normalized()
	var lift := _rise[seat]
	var dead := hats[seat] == 0
	# The one inside: small and dim behind the wall, or up and white.
	var wide := lerpf(24.0, HEAD, lift)
	var at := here + way * lerpf(-6.0, 14.0, lift)
	if dizzy[seat] > 0.0:
		at += Vector2(sin(clock * 30.0) * 4.0, 0)
	var tone := Ui.DIM.lerp(Color.WHITE, lift)
	Shapes.disc(self, at, wide + 8.0, Color.BLACK)
	Shapes.ring(self, at, wide + 3.0, 0.14, tone)
	Seats.mark(self, seat, at, wide * 0.6, tone)
	# Snow blocks, in front of whoever ducks.
	var angle := way.angle()
	for i in 5:
		var block := here + Vector2.from_angle(angle + (i - 2) * 0.42) * lerpf(46.0, 62.0, lift)
		Shapes.disc(self, block, 20.0, Color.BLACK)
		Shapes.disc(self, block, 16.0, Color(0.6, 0.6, 0.6) if dead else Color.WHITE)


## Hats lie behind the forts. Drawn again only when one is lost.
func _draw_hats() -> void:
	if phase == LOBBY:
		return
	for seat in Seats.COUNT:
		for i in HATS:
			var spot := fort(seat) + Vector2((i - 1) * 40.0, 78.0 * signf(fort(seat).y - _middle.y))
			if i < hats[seat]:
				_hats.draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -19), spot + Vector2(15, 9), spot + Vector2(-15, 9)]), Color.WHITE)
				_hats.draw_rect(Rect2(spot + Vector2(-19, 11), Vector2(38, 6)), Color.WHITE)
			else:
				_hats.draw_rect(Rect2(spot + Vector2(-15, 11), Vector2(30, 5)), Ui.DIM)
