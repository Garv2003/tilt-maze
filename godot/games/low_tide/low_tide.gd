extends Node2D
## Low Tide: hold your button to stay out on the sand. Shells wash up and are
## shared by whoever is still there. Let go to run home with yours before the
## sea in the middle comes back. It often only pretends.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

const TIDES := 5
const JOIN := 3.0  # seconds to walk out at the start of a tide
const EVERY := 1.3  # seconds between shells
const WALK := 0.6  # seconds from the sand to home
const SAFE := 0.3  # this near home the wave misses you
const TRUTH := [0.6, 0.65, 0.75, 0.85, 1.0]  # is the first swell real, the second, ...
const CRASH := 2.2
const LOW := 0.27  # size of the sea, 1 is half the room
const STAND := 0.66
const GRAB := 2.0  # seconds to press again after a pause

enum { OUT, WAVE, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var tide := 0
var clock := 0.0
var hand := PackedInt32Array([0, 0, 0, 0])  # shells not safe yet
var away := PackedFloat32Array([0, 0, 0, 0])  # 0 at home, 1 out on the sand
var out: Array[bool] = [false, false, false, false]
var drowned: Array[bool] = [false, false, false, false]
var left := 0  # shells on the sand that could not be shared
var swelling := false
var swells := 0  # so far in this tide
var shells := 0  # times they washed up

var hud := Hud.new()
var seats := Seats.new()

var _next_shell := 0.0
var _next_swell := 0.0
var _swell := 0.0
var _swell_for := 0.0
var _real := false
var _time := 0.0
var _sea := LOW
var _grab := 0.0
var _lost_grip: Array[bool] = [false, false, false, false]
var _flying: Array[Dictionary] = []  # {from, seat, part, spill}
var _skill := 0.0
var _leave := PackedFloat32Array([0, 0, 0, 0])  # when a computer goes home


func _ready() -> void:
	hud.setup(self, "low_tide", "LOW TIDE", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_on_press)
	seats.released.connect(_on_release)
	restart()


func restart() -> void:
	phase = LOBBY
	tide = 0
	_grab = 0.0
	_flying.clear()
	seats.lobby()


func _begin() -> void:
	_skill = seats.skill()
	hud.show_hint("Hold to stay out. Let go to run home", 9.0)
	_new_tide()


func _new_tide() -> void:
	tide += 1
	phase = OUT
	clock = 0.0
	left = 0
	swelling = false
	swells = 0
	shells = 0
	_next_shell = JOIN
	_next_swell = JOIN + rng.randf_range(2.0, 5.5)
	hud.message.text = "%d of %d" % [tide, TIDES]
	_flying.clear()
	for seat in Seats.COUNT:
		hand[seat] = 0
		away[seat] = 0.0
		drowned[seat] = false
		out[seat] = false
		seats.out[seat] = false
		seats.badge(seat, "")
		if seats.held[seat]:
			_go_out(seat)
		# Computers mean to go home some time, poor ones at a rather random one.
		_leave[seat] = JOIN + rng.randf_range(lerpf(4.0, 8.0, _skill), 20.0)
	seats.queue_redraw()


func _on_press(seat: int) -> void:
	if _lost_grip[seat]:
		_lost_grip[seat] = false
	elif phase == OUT and clock < JOIN and away[seat] <= 0.0:
		_go_out(seat)


func _go_out(seat: int) -> void:
	out[seat] = true
	seats.badge(seat, "+0")
	hud.play("tap", 1.0 + seat * 0.1)


func _on_release(seat: int) -> void:
	if phase != OUT or not out[seat]:
		return
	if get_tree().paused:
		# A pause lets go of every button. Give people time to press again.
		_lost_grip[seat] = true
		_grab = GRAB
		return
	_go_home(seat)


func _go_home(seat: int) -> void:
	out[seat] = false
	hud.play("whoosh", 1.1)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	_time += delta
	if _grab > 0.0:
		_grab -= delta
		if not _lost_grip.has(true):
			_grab = 0.0
		if _grab > 0.0:
			return
		for seat in Seats.COUNT:
			if _lost_grip[seat]:
				_lost_grip[seat] = false
				_go_home(seat)
	clock += delta
	for i in range(_flying.size() - 1, -1, -1):
		_flying[i].part += delta * 2.6
		if _flying[i].part >= 1.0:
			_flying.remove_at(i)
	if phase == WAVE:
		_sea = LOW + 1.75 * sin(minf(1.0, clock / CRASH) * PI)
		if clock >= CRASH:
			if tide >= TIDES:
				phase = LOBBY
				for seat in Seats.COUNT:
					seats.badge(seat, "")
				seats.finish()
			else:
				_new_tide()
		return
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			_think(seat)
		if drowned[seat]:
			continue
		var before := away[seat]
		away[seat] = move_toward(away[seat], 1.0 if out[seat] else 0.0, delta / WALK)
		if before > 0.0 and away[seat] <= 0.0 and not out[seat]:
			_arrive(seat)
	if clock >= JOIN and not out.has(true) and away[0] + away[1] + away[2] + away[3] <= 0.0:
		# Nobody left to tease.
		_crash()
		return
	_swelling(delta)
	if phase == OUT and not swelling and clock >= _next_shell:
		_next_shell = clock + EVERY
		_wash_up()


func _arrive(seat: int) -> void:
	seats.badge(seat, "")
	if hand[seat] > 0:
		seats.score(seat, hand[seat])
		hud.play("good", 1.0 + minf(hand[seat] * 0.02, 0.5))
	hand[seat] = 0
	# Home for this tide.
	seats.out[seat] = true
	seats.queue_redraw()


## A few more shells come when the sea stays away for long.
func _wash_up() -> void:
	var there: Array[int] = []
	for seat in Seats.COUNT:
		if out[seat]:
			there.append(seat)
	if there.is_empty():
		return
	shells += 1
	left += 4 + shells / 6
	var each := left / there.size()
	left -= each * there.size()
	hud.play("tick", 1.0 + minf(shells * 0.06, 0.8))
	if each == 0:
		return
	for seat in there:
		hand[seat] += each
		seats.badge(seat, "+%d" % hand[seat])
		for k in mini(each, 4):
			_flying.append({"from": Vector2.from_angle(rng.randf() * TAU) * LOW, "seat": seat, "part": -0.13 * k, "spill": false})


func _swelling(delta: float) -> void:
	if swelling:
		_swell += delta
		_sea = LOW + 0.17 * minf(1.0, _swell * 2.5) + sin(_time * 38.0) * 0.012
		if _swell >= _swell_for:
			swelling = false
			if _real:
				_crash()
			else:
				_next_swell = clock + rng.randf_range(2.0, 5.0)
	else:
		_sea = lerpf(_sea, LOW, minf(1.0, delta * 7.0))
		if clock >= _next_swell:
			swelling = true
			_swell = 0.0
			_swell_for = rng.randf_range(0.75, 1.8)
			_real = rng.randf() < TRUTH[mini(swells, TRUTH.size() - 1)]
			swells += 1
			hud.play("bad", 0.55)
			hud.buzz(20)
			_plan_escape()


func _crash() -> void:
	phase = WAVE
	clock = 0.0
	swelling = false
	var caught := false
	for seat in Seats.COUNT:
		if away[seat] > SAFE:
			drowned[seat] = true
			caught = true
			seats.badge(seat, "Wet")
			for k in mini(hand[seat], 10):
				_flying.append({"from": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 1.3), "seat": seat, "part": -0.4, "spill": true})
			hand[seat] = 0
			hud.burst(_spot(seat), Ui.ACCENT, 20)
		elif away[seat] > 0.0:
			_arrive(seat)
		out[seat] = false
	seats.queue_redraw()
	if caught:
		hud.play("hit", 0.7)
		hud.shake(18)
		hud.buzz(80)
	else:
		hud.play("whoosh", 0.6)


## Computers take a moment to notice the swell, and some do not believe it.
func _plan_escape() -> void:
	for seat in Seats.COUNT:
		if seats.human[seat] or not out[seat]:
			continue
		var fear := lerpf(0.72, 0.9, _skill) if hand[seat] >= 5 else 0.3
		if rng.randf() < fear:
			_leave[seat] = minf(_leave[seat], clock + rng.randf_range(0.25, lerpf(1.1, 0.5, _skill)))


func _think(seat: int) -> void:
	if phase != OUT:
		return
	if clock < JOIN:
		if not seats.held[seat] and clock > 0.5 + seat * 0.35:
			seats.act(seat, true)
	elif seats.held[seat] and clock >= _leave[seat]:
		seats.act(seat, false)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unit() -> float:
	var here := seats.field().size
	return minf(here.x, here.y) / 2.0


func _home(seat: int) -> Vector2:
	var here := seats.field().grow(-44.0)
	return [Vector2(here.position.x, here.end.y), here.position, Vector2(here.end.x, here.position.y), here.end][seat]


## Where somebody stands now.
func _spot(seat: int) -> Vector2:
	var middle := seats.field().get_center()
	var home := _home(seat)
	return home.lerp(middle + (home - middle).normalized() * STAND * _unit(), smoothstep(0.0, 1.0, away[seat]))


func _draw() -> void:
	if phase == LOBBY:
		return
	var middle := seats.field().get_center()
	var unit := _unit()
	for seat in Seats.COUNT:
		Shapes.ring(self, _home(seat), 42.0, 0.1, Color.WHITE if not seats.out[seat] else Ui.DIM)
	for seat in Seats.COUNT:
		if not drowned[seat]:
			_draw_one(seat, _spot(seat), 0.0)
	_draw_sea(middle, unit)
	for k in left if phase == OUT else 0:
		_draw_shell(middle + Vector2.from_angle(k * 2.4 + 0.6) * (18.0 if left > 1 else 0.0), 21.0)
	for seat in Seats.COUNT:
		if drowned[seat]:
			# Swept off their feet, round and round.
			var part := minf(1.0, clock / CRASH)
			var from := _spot(seat)
			var way := (from - middle).rotated(part * 1.1)
			_draw_one(seat, middle + way * (1.0 + sin(part * PI) * 0.25), clock * 9.0, 1.35)
	for shell in _flying:
		if shell.part < 0.0 and not shell.spill:
			continue
		if shell.spill:
			_draw_shell(middle + shell.from * unit + Vector2(0, sin(_time * 9.0 + shell.from.x * 9.0) * 10.0), 19.0)
		else:
			_draw_shell((middle + shell.from * unit).lerp(_spot(shell.seat), shell.part), 22.0)


func _draw_sea(middle: Vector2, unit: float) -> void:
	var rough := 6.0 if phase == OUT and not swelling else 16.0
	var points := PackedVector2Array()
	for k in 49:
		var turn := (k % 48) * TAU / 48.0
		points.append(middle + Vector2.from_angle(turn) * (_sea * unit + sin(turn * 9.0 + _time * 5.0) * rough))
	Shapes.disc(self, middle, _sea * unit, Color(0.22, 0.22, 0.22))
	draw_polyline(points, Color.WHITE, 12.0 if swelling or phase == WAVE else 6.0)
	for ring in 3:
		var far := fposmod(_time * (0.9 if swelling or phase == WAVE else 0.25) + ring / 3.0, 1.0)
		Shapes.ring(self, middle, _sea * unit * far, 0.1, Color(1, 1, 1, 0.5 * (1.0 - far)))


func _draw_shell(at: Vector2, size: float) -> void:
	Shapes.disc(self, at, size + 4.0, Color.BLACK)
	var fan := PackedVector2Array([at + Vector2(-size * 0.35, size), at + Vector2(-size, -size * 0.1),
		at + Vector2(-size * 0.6, -size * 0.8), at + Vector2(0, -size), at + Vector2(size * 0.6, -size * 0.8),
		at + Vector2(size, -size * 0.1), at + Vector2(size * 0.35, size)])
	draw_colored_polygon(fan, Ui.ACCENT)
	for lean: float in [-0.45, 0.0, 0.45]:
		draw_line(at + Vector2(lean * size * 0.4, size * 0.6), at + Vector2(lean * size * 1.2, -size * 0.6), Color.BLACK, 3.0)


func _draw_one(seat: int, at: Vector2, turn: float, big := 1.0) -> void:
	var walks := away[seat] > 0.0 and away[seat] < 1.0
	var middle := seats.field().get_center()
	var way := (at - middle).normalized().rotated(turn) * (1.0 if not out[seat] else -1.0)
	var side := way.orthogonal()
	if out[seat] and swelling:
		at += Vector2(sin(_time * 50.0 + seat), cos(_time * 43.0 + seat)) * 4.0
	var swing := sin(_time * 22.0) * 14.0 if walks else 0.0
	var ink := Color.WHITE if away[seat] > 0.0 or not seats.out[seat] else Color(0.6, 0.6, 0.6)
	for foot: float in [-1.0, 1.0]:
		Shapes.disc(self, at + side * foot * 22.0 * big + way * (10.0 + swing * foot), 14.0 * big, ink)
	Shapes.disc(self, at, 37.0 * big, Color.BLACK)
	Shapes.disc(self, at, 33.0 * big, ink)
	Shapes.disc(self, at, 28.0 * big, Color.BLACK)
	Seats.mark(self, seat, at, 18.0 * big, ink)
