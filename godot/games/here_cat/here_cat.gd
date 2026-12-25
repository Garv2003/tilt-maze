extends Node2D
## Here, Cat: hold your button to call. A cat strolls towards a lone voice, but
## when two people call at once it sulks and runs back. Breath is short, and
## everybody sees how much you have left.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

const GOAL := 3
const SPEED := 0.62  # the middle is 0, a lap is at (1, 1)
const HUNGER := 11.0  # seconds until it walks twice as fast
const FLEE := 1.5
const STROLL := 0.22
const LAP := 0.16
const BREATH := 2.0  # seconds
const REFILL := 0.42  # seconds of breath a second
const START_COST := 0.2  # so tapping fast only makes you hoarse
const CLASH_COST := 0.35
const CLASH := 0.12  # an overlap shorter than this is forgiven
const SULK := 1.1
const REST := 1.9
const LONGEST := 270.0
const HOMES := [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)]

enum { PLAY, CAUGHT, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var time := 0.0
var cats: Array[Dictionary] = []  # {at, way, sulk, goal, home, pace, walks, lap}
var breath := PackedFloat32Array([BREATH, BREATH, BREATH, BREATH])
var hoarse: Array[bool] = [false, false, false, false]
var winner := -1

var hud := Hud.new()
var seats := Seats.new()

var _overlap := 0.0
var _silence := 0.0
var _skill := 0.0
var _wait := PackedFloat32Array([0, 0, 0, 0])


func _ready() -> void:
	hud.setup(self, "here_cat", "HERE, CAT", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_on_press)
	restart()


func restart() -> void:
	phase = LOBBY
	cats.clear()
	seats.lobby()


func _begin() -> void:
	_skill = seats.skill()
	time = 0.0
	hud.message.text = "First to %d" % GOAL
	hud.show_hint("Hold to call the cat, but call alone", 8.0)
	for seat in Seats.COUNT:
		breath[seat] = BREATH
		hoarse[seat] = false
	cats.clear()
	_deal()


func _deal() -> void:
	phase = PLAY
	clock = 0.0
	winner = -1
	_overlap = 0.0
	_silence = 0.0
	# A second cat joins once somebody is one short of winning.
	var many := 2 if seats.points.max() >= GOAL - 1 else 1
	for cat in cats:
		if cat.lap:
			cat.at = cat.home
			cat.lap = false
		cat.sulk = 0.0
	if cats.size() < many:
		var way := rng.randf() * TAU
		var from := Vector2.from_angle(way) * (0.45 * cats.size())
		cats.append({"at": from, "way": way, "sulk": 0.0, "goal": from, "home": from,
			"pace": 1.0 - 0.2 * cats.size(), "walks": false, "lap": false})
		if cats.size() == 2:
			hud.play("open")
	for seat in Seats.COUNT:
		_wait[seat] = rng.randf_range(0.5, 1.6)


func _on_press(seat: int) -> void:
	if phase != PLAY:
		return
	if hoarse[seat]:
		hud.play("bad", 1.6)
		return
	hud.play("tap", 1.0 + seat * 0.15)
	_spend(seat, START_COST)


func _spend(seat: int, much: float) -> void:
	breath[seat] -= much
	if breath[seat] <= 0.0:
		breath[seat] = 0.0
		hoarse[seat] = true


func calls(seat: int) -> bool:
	return phase == PLAY and seats.held[seat] and not hoarse[seat]


func callers() -> Array[int]:
	var found: Array[int] = []
	for seat in Seats.COUNT:
		if calls(seat):
			found.append(seat)
	return found


## The longer a cat has waited the hungrier it is, so no round drags on.
func speed() -> float:
	return SPEED * (1.0 + clock / HUNGER)


## Seconds the nearest cat needs to a corner.
func needs(seat: int) -> float:
	var least := 9.0
	for cat in cats:
		least = minf(least, maxf(0.0, cat.at.distance_to(HOMES[seat]) - LAP) / (speed() * cat.pace))
	return least


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	if phase == CAUGHT:
		if clock >= REST:
			seats.light(winner, false)
			if seats.points.max() >= GOAL:
				phase = LOBBY
				seats.finish()
			else:
				_deal()
		return
	time += delta
	if time > LONGEST:
		phase = LOBBY
		seats.finish()
		return
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			_think(seat, delta)
		if calls(seat):
			_spend(seat, delta)
		elif not seats.held[seat]:
			breath[seat] = minf(BREATH, breath[seat] + REFILL * delta)
			if breath[seat] > 0.6:
				hoarse[seat] = false
	var voices := callers()
	_overlap = _overlap + delta if voices.size() > 1 else 0.0
	_silence = _silence + delta if voices.is_empty() else 0.0
	if _overlap >= CLASH:
		_clash(voices)
	for cat in cats:
		_move(cat, voices, delta)
	if phase == CAUGHT:
		_caught()


func _clash(voices: Array[int]) -> void:
	_overlap = 0.0
	var cross := false
	for cat in cats:
		if cat.sulk <= 0.0:
			cat.sulk = SULK
			cross = true
	if cross:
		hud.play("hit", 1.4)
		hud.shake(7)
		hud.buzz(25)
		for seat in voices:
			_spend(seat, CLASH_COST)


func _move(cat: Dictionary, voices: Array[int], delta: float) -> void:
	cat.walks = false
	if cat.sulk > 0.0:
		cat.sulk -= delta
		_go(cat, cat.home, FLEE * delta * minf(1.0, cat.sulk * 1.4))
		return
	if voices.size() == 1:
		_go(cat, HOMES[voices[0]], speed() * cat.pace * delta)
		if cat.at.distance_to(HOMES[voices[0]]) <= LAP:
			cat.lap = true
			phase = CAUGHT
			winner = voices[0]
	elif voices.is_empty() and _silence > 1.6:
		# Nobody dares: it wanders about and tempts somebody.
		if cat.at.distance_to(cat.goal) < 0.05:
			cat.goal = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.2, 0.7)
		_go(cat, cat.goal, STROLL * delta)


func _go(cat: Dictionary, to: Vector2, far: float) -> void:
	var way: Vector2 = to - cat.at
	if way.length() < 0.02:
		return
	cat.way = lerp_angle(cat.way, way.angle(), minf(1.0, far * 14.0))
	cat.at = cat.at.move_toward(to, far)
	cat.walks = true


func _caught() -> void:
	clock = 0.0
	var many := 0
	for cat in cats:
		many += int(cat.lap)
	seats.score(winner, many)
	seats.light(winner)
	hud.play("great", 1.0 if many == 1 else 1.3)
	hud.buzz(50)
	hud.burst(place(HOMES[winner]), Ui.ACCENT, 26)


## Computers look up now and then. They call when it is quiet, spoil a rival who
## is nearly there, and mostly hope that somebody else will do it.
func _think(seat: int, delta: float) -> void:
	_wait[seat] -= delta
	if _wait[seat] > 0.0:
		return
	_wait[seat] = rng.randf_range(0.25, 0.5)
	var others := callers()
	others.erase(seat)
	if seats.held[seat]:
		if hoarse[seat] or not others.is_empty():
			seats.act(seat, false)
			_wait[seat] = rng.randf_range(0.6, 1.8)
		return
	if hoarse[seat]:
		return
	if others.size() == 1:
		var rival := others[0]
		var danger := needs(rival) < minf(breath[rival], lerpf(1.0, 1.5, _skill))
		if danger and rng.randf() < lerpf(0.36, 0.62, _skill):
			seats.act(seat, true)
			_wait[seat] = rng.randf_range(0.25, 0.45)
	elif others.is_empty():
		var eager := 0.12
		if needs(seat) < breath[seat] - 0.2:
			eager = 0.4
		var rested := 0
		for other in Seats.COUNT:
			rested += int(other != seat and breath[other] > 0.7)
		eager *= lerpf(1.0, 1.6 - rested * 0.45, _skill)
		if breath[seat] > 1.0 and rng.randf() < eager:
			seats.act(seat, true)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func place(at: Vector2) -> Vector2:
	var here := seats.field().grow(-78.0)
	return here.get_center() + at * here.size / 2.0


func _draw() -> void:
	if phase == LOBBY:
		return
	var voices := callers()
	var clash := voices.size() > 1
	for seat in Seats.COUNT:
		var lap := place(HOMES[seat])
		# A round cushion, and round it the breath that is left.
		Shapes.disc(self, lap, 62.0, Color(0.2, 0.2, 0.2))
		var part := breath[seat] / BREATH
		draw_arc(lap, 70.0, 0.0, TAU, 40, Ui.DIM, 5.0)
		if part > 0.02:
			var up := -PI / 2.0
			draw_arc(lap, 70.0, up, up + TAU * part, 40, Ui.DIM.lightened(0.3) if hoarse[seat] else Color.WHITE, 12.0)
		if voices.has(seat):
			_draw_voice(seat, lap, clash)
	for cat in cats:
		_draw_cat(cat)


## Rings of sound that travel towards the middle.
func _draw_voice(seat: int, lap: Vector2, clash: bool) -> void:
	var way := (place(Vector2.ZERO) - lap).angle()
	for i in 4:
		var far := 96.0 + fposmod(time * 170.0 + i * 52.0, 208.0)
		var wide := 0.42
		var ink := Color.WHITE
		ink.a = clampf((310.0 - far) / 110.0, 0.0, 1.0)
		if clash:
			# Broken, jagged sound when voices meet.
			var points := PackedVector2Array()
			for k in 9:
				points.append(lap + Vector2.from_angle(way + lerpf(-wide, wide, k / 8.0)) * (far + (11.0 if k % 2 else -11.0)))
			draw_polyline(points, ink, 7.0)
		else:
			draw_arc(lap, far, way - wide, way + wide, 12, ink, 8.0)


## A cat from above, so it looks the same from every side of the table.
func _draw_cat(cat: Dictionary) -> void:
	var here := place(cat.at)
	if cat.lap:
		_draw_curled(place(HOMES[winner] * 0.86))
		return
	var cross: bool = cat.sulk > 0.0
	if cross:
		here += Vector2(sin(time * 60.0) * 4.0, 0)
	var ink := Ui.ACCENT
	var way := Vector2.from_angle(cat.way)
	var side := way.orthogonal()
	var step := sin(time * 16.0) * 9.0 if cat.walks else 0.0
	# Tail: swings when happy, stands up like a brush when cross.
	var tail := PackedVector2Array()
	for k in 6:
		var bend := sin(time * (4.0 if not cross else 22.0) - k * 0.7) * k * 3.4
		tail.append(here - way * (34.0 + k * 11.0) + side * bend)
	draw_polyline(tail, ink, 24.0 if cross else 13.0)
	for paw: Vector2 in [Vector2(24, 20), Vector2(-24, 20)]:
		Shapes.disc(self, here + way * (paw.x + step) + side * paw.y, 10.0, ink)
		Shapes.disc(self, here + way * (paw.x - step) - side * paw.y, 10.0, ink)
	Shapes.disc(self, here - way * 20.0, 27.0, ink)
	Shapes.disc(self, here, 25.0, ink)
	var head := here + way * 36.0
	Shapes.disc(self, head, 32.0, Color.BLACK)
	for turn: float in [-1.0, 1.0]:
		var root := head + side * turn * 16.0
		var tip := root + (way * -14.0 + side * turn * 18.0 if cross else way * 8.0 + side * turn * 24.0)
		draw_colored_polygon(PackedVector2Array([root + way * 13.0, tip, root - way * 13.0]), ink)
	Shapes.disc(self, head, 26.0, ink)
	for turn: float in [-1.0, 1.0]:
		var eye := head + way * 9.0 + side * turn * 10.0
		if cross:
			draw_line(eye - way * 5.0 + side * turn * 5.0, eye + way * 6.0 - side * turn * 5.0, Color.BLACK, 6.0)
		else:
			Shapes.disc(self, eye, 5.5, Color.BLACK)
	Shapes.disc(self, head + way * 21.0, 4.0, Color.BLACK)


## Asleep in somebody's lap, breathing, with a purr spreading round it.
func _draw_curled(here: Vector2) -> void:
	var puff := 1.0 + sin(clock * 9.0) * 0.05
	for i in 3:
		var far := fposmod(clock * 90.0 + i * 50.0, 150.0)
		draw_arc(here, 100.0 + far, 0.0, TAU, 40, Color(Ui.ACCENT, 1.0 - far / 150.0), 8.0)
	# Big, and turned to the person it chose.
	var turned: bool = winner in [1, 2] and seats.human.count(true) > 1
	var big := 1.8 * minf(1.0, 0.5 + clock * 4.0)
	draw_set_transform(here, PI if turned else 0.0, Vector2(big, big))
	Shapes.disc(self, Vector2.ZERO, 56.0 * puff, Color.BLACK)
	Shapes.ring(self, Vector2.ZERO, 50.0 * puff, 0.6, Ui.ACCENT)
	var head := Vector2(0, 26)
	Shapes.disc(self, head, 29.0, Color.BLACK)
	for turn: float in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([
			head + Vector2(turn * 4.0, -17), head + Vector2(turn * 24.0, -28), head + Vector2(turn * 22.0, -4)]), Ui.ACCENT)
	Shapes.disc(self, head, 23.0, Ui.ACCENT)
	for turn: float in [-1.0, 1.0]:
		draw_line(head + Vector2(turn * 5.0, 0), head + Vector2(turn * 15.0, 0), Color.BLACK, 5.0)
	draw_set_transform(Vector2.ZERO)
