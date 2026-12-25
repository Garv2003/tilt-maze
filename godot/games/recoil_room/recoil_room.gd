extends Node2D
## Recoil Room: your cannon turns by itself. Firing is the only way to move, for
## the kick throws you backwards. Spikes close in from all round, and the last
## cannon left wins. The others keep firing from their corners.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")

# Lengths: 1 is the size of the room at first, from the middle to the spikes.
const GOAL := 3
const MOST_ROUNDS := 9
const TURN := 2.3  # radians a second, clockwise
const BODY := 0.115
const BALL := 0.045
const KICK := 0.72
const KNOCK := 0.95
const DRAG := 1.25  # share of speed lost a second
const BALL_SPEED := 1.9
const RELOAD := 0.8
const EARLY := 0.15  # a tap this much too soon still counts
const RELOAD_OUT := 1.7
const CALM := 3.0  # seconds before the spikes move
const CLOSED := 27.0
const SMALLEST := 0.1
const REST := 2.4
const SPIKES := 40

enum { FIGHT, SHOWN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var round_ := 0
var clock := 0.0
var at := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var by := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var look := PackedFloat32Array([0, 0, 0, 0])
var load_ := PackedFloat32Array([0, 0, 0, 0])  # seconds until it can fire
var alive: Array[bool] = [true, true, true, true]
var balls: Array[Dictionary] = []  # {at, by, from}
var winner := -1

var hud := Hud.new()
var seats := Seats.new()

var _skill := 0.0
var _miss := PackedFloat32Array([0, 0, 0, 0])  # how wrongly a computer sees its aim
var _rash: Array[bool] = [false, false, false, false]  # forgets about the kick
var _soon: Array[bool] = [false, false, false, false]
var _end := 0.0  # when the round was decided
var _calm := PackedFloat32Array([0, 0, 0, 0])
var _pops: Array[Dictionary] = []  # {at, left, seat}
var _thump := PackedFloat32Array([0, 0, 0, 0])


func _ready() -> void:
	hud.setup(self, "recoil_room", "RECOIL ROOM", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(fire)
	restart()


func restart() -> void:
	phase = LOBBY
	round_ = 0
	balls.clear()
	_pops.clear()
	seats.lobby()


func _begin() -> void:
	_skill = seats.skill()
	hud.message.text = "First to %d" % GOAL
	hud.show_hint("Tap to fire. The kick moves you", 9.0)
	_new_round()


## The direction from the middle towards a corner.
static func side(seat: int) -> Vector2:
	return [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)][seat] * sqrt(0.5)


func _new_round() -> void:
	round_ += 1
	phase = FIGHT
	clock = 0.0
	winner = -1
	balls.clear()
	var turned := rng.randf() * TAU
	for seat in Seats.COUNT:
		at[seat] = side(seat) * 0.52
		by[seat] = Vector2.ZERO
		look[seat] = side(seat).angle() + turned
		load_[seat] = 0.4
		_soon[seat] = false
		alive[seat] = true
		seats.out[seat] = false
		seats.light(seat, false)
		seats.badge(seat, "")
		_thump[seat] = 0.0
		_doubt(seat)
	seats.queue_redraw()


## How far the spikes are from the middle.
func wall(when := clock) -> float:
	return lerpf(1.0, SMALLEST, clampf((when - CALM) / (CLOSED - CALM), 0.0, 1.0))


func fire(seat: int) -> void:
	if phase != FIGHT:
		return
	if load_[seat] > EARLY:
		# Hammering the button jams the cannon.
		load_[seat] = maxf(load_[seat], RELOAD)
		hud.play("tick", 0.6)
		return
	if load_[seat] > 0.0:
		_soon[seat] = true
		return
	_soon[seat] = false
	var way := Vector2.from_angle(look[seat])
	balls.append({"at": at[seat] + way * (BODY + BALL + 0.02), "by": way * BALL_SPEED, "from": seat})
	load_[seat] = RELOAD if alive[seat] else RELOAD_OUT
	_thump[seat] = 1.0
	if alive[seat]:
		by[seat] -= way * KICK
	hud.play("tap", 0.7 + seat * 0.08)
	_doubt(seat)


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].left -= delta
		if _pops[i].left <= 0.0:
			_pops.remove_at(i)
	if phase == SHOWN:
		if winner >= 0:
			look[winner] += delta * 9.0
		if clock >= REST:
			if seats.points.max() >= GOAL or round_ >= MOST_ROUNDS:
				phase = LOBBY
				seats.finish()
			else:
				_new_round()
		return
	for seat in Seats.COUNT:
		load_[seat] = maxf(0.0, load_[seat] - delta)
		_thump[seat] = maxf(0.0, _thump[seat] - delta * 5.0)
		if alive[seat]:
			look[seat] = fposmod(look[seat] + TURN * delta, TAU)
			at[seat] += by[seat] * delta
			by[seat] *= maxf(0.0, 1.0 - DRAG * delta)
		else:
			# From the corner the barrel swings across the room.
			look[seat] = (-side(seat)).angle() + sin(clock * 1.7 + seat) * 0.55
		if _soon[seat] and load_[seat] <= 0.0:
			fire(seat)
		if not seats.human[seat]:
			seats.act(seat, load_[seat] <= 0.0 and _wants(seat, delta))
	_bump()
	_fly(delta)
	_spikes()


func _bump() -> void:
	for a in Seats.COUNT:
		for b in range(a + 1, Seats.COUNT):
			if not alive[a] or not alive[b]:
				continue
			var gap := at[b] - at[a]
			var far := gap.length()
			if far >= BODY * 2.0 or far < 0.0001:
				continue
			var way := gap / far
			var over := (BODY * 2.0 - far) / 2.0
			at[a] -= way * over
			at[b] += way * over
			var swap := (by[a] - by[b]).dot(way)
			if swap > 0.0:
				by[a] -= way * swap
				by[b] += way * swap
				hud.play("tick", 0.7)


func _fly(delta: float) -> void:
	for i in range(balls.size() - 1, -1, -1):
		var ball := balls[i]
		ball.at += ball.by * delta
		if ball.at.length() > 1.45:
			balls.remove_at(i)
			continue
		for seat in Seats.COUNT:
			if alive[seat] and seat != ball.from and at[seat].distance_to(ball.at) < BODY + BALL:
				by[seat] += ball.by.normalized() * KNOCK
				balls.remove_at(i)
				hud.play("hit", 1.2)
				hud.shake(7)
				hud.burst(place(at[seat]), Color.WHITE, 8)
				break


func _spikes() -> void:
	var edge := wall() - BODY * 0.8  # a scratch is forgiven
	var fell: Array[int] = []
	for seat in Seats.COUNT:
		if alive[seat] and at[seat].length() > edge:
			fell.append(seat)
	for seat in fell:
		alive[seat] = false
		_pops.append({"at": at[seat], "left": 0.8, "seat": seat})
		hud.burst(place(at[seat]), Color.WHITE, 22)
		at[seat] = side(seat) * 1.24
		by[seat] = Vector2.ZERO
		load_[seat] = 1.0
		_soon[seat] = false
		seats.out[seat] = true
		seats.queue_redraw()
	if not fell.is_empty():
		hud.play("bad", 0.9)
		hud.shake(15)
		hud.buzz(40)
	var left := alive.count(true)
	if left <= 1:
		phase = SHOWN
		_end = clock
		clock = 0.0
		winner = alive.find(true)
		if winner >= 0:
			seats.score(winner, 1)
			seats.light(winner)
			hud.play("great")
			hud.burst(place(at[winner]), Ui.ACCENT, 34)


func _doubt(seat: int) -> void:
	_miss[seat] = rng.randfn(0.0, lerpf(0.42, 0.14, _skill))
	_rash[seat] = rng.randf() < lerpf(0.2, 0.02, _skill)
	_calm[seat] = rng.randf_range(0.0, lerpf(0.9, 0.3, _skill))


## Where a cannon would come to rest if it fired while looking this way.
func rest_after(seat: int, angle: float) -> Vector2:
	return at[seat] + (by[seat] - Vector2.from_angle(angle) * KICK) / DRAG * 0.8


## Would firing now, as this corner sees it, do some good?
func good_shot(seat: int, miss: float, hunts: float, rash := false) -> bool:
	var angle := look[seat] + miss
	if alive[seat] and not rash:
		var stay := (at[seat] + by[seat] / DRAG * 0.8).length()
		var after := rest_after(seat, angle).length()
		var room := wall(clock + 1.3) - BODY
		if stay > room - 0.12:
			return after < stay - 0.2 or after < room * 0.5
		if after > room - 0.1:
			return false
	for other in Seats.COUNT:
		if other == seat or not alive[other]:
			continue
		var gap := at[other] - at[seat]
		if absf(angle_difference(angle, gap.angle())) < hunts / maxf(0.4, gap.length()):
			return true
	return false


func _wants(seat: int, delta: float) -> bool:
	_calm[seat] -= delta
	if _calm[seat] > 0.0 and alive[seat] and at[seat].length() < wall(clock + 0.5) - 0.25:
		return false
	return good_shot(seat, _miss[seat], 0.09, _rash[seat])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unit() -> float:
	var here := seats.field().size
	return minf(here.x, here.y) / 2.0 / 1.02


func place(spot: Vector2) -> Vector2:
	return seats.field().get_center() + spot * _unit()


func _draw() -> void:
	if phase == LOBBY:
		return
	var unit := _unit()
	_draw_spikes(unit)
	for ball in balls:
		var here := place(ball.at)
		for k in 3:
			Shapes.disc(self, here - ball.by * unit * 0.028 * (k + 1), BALL * unit * (0.8 - k * 0.2), Color.WHITE)
		Shapes.disc(self, here, BALL * unit + 5.0, Color.BLACK)
		Shapes.disc(self, here, BALL * unit, Ui.ACCENT)
	for seat in Seats.COUNT:
		_draw_cannon(seat, unit)
	for pop in _pops:
		# Somebody met the spikes: their mark flies apart.
		var part: float = 1.0 - pop.left / 0.8
		var here := place(pop.at)
		for k in 10:
			var way := Vector2.from_angle(k * TAU / 10.0)
			draw_line(here + way * (40.0 + part * 70.0), here + way * (70.0 + part * 90.0), Color.WHITE, 10.0 * (1.0 - part) + 1.0)
		Seats.mark(self, pop.seat, here, 50.0 * (1.0 - part * 0.7))


## All spikes in one go.
func _draw_spikes(unit: float) -> void:
	var middle := seats.field().get_center()
	var near := wall(clock if phase == FIGHT else _end) * unit
	var points := PackedVector2Array()
	var numbers := PackedInt32Array()
	var tall := 24.0
	for i in SPIKES:
		var from := Vector2.from_angle(i * TAU / SPIKES)
		var to := Vector2.from_angle((i + 1) * TAU / SPIKES)
		var first := points.size()
		points.append_array([middle + from * (near + tall), middle + to * (near + tall),
			middle + (from + to).normalized() * near,
			middle + from * (near + tall + 7.0), middle + to * (near + tall + 7.0)])
		numbers.append_array([first, first + 1, first + 2, first, first + 3, first + 1, first + 1, first + 3, first + 4])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), numbers, points, PackedColorArray([Color.WHITE]))


func _draw_cannon(seat: int, unit: float) -> void:
	if phase == SHOWN and not alive[seat]:
		return
	var here := place(at[seat])
	var way := Vector2.from_angle(look[seat])
	var size := BODY * unit * (1.0 if alive[seat] else 0.72)
	if phase == SHOWN:
		size *= 1.0 + 0.5 * minf(1.0, clock * 4.0)
	here -= way * _thump[seat] * 7.0
	var ink := Color.WHITE if alive[seat] else Color(0.6, 0.6, 0.6)
	var long := size * (1.95 - _thump[seat] * 0.25)
	draw_line(here, here + way * (long + 5.0), Color.BLACK, size * 0.8 + 10.0)
	draw_line(here, here + way * long, ink, size * 0.8)
	if load_[seat] <= 0.0:
		# The shot is ready.
		Shapes.disc(self, here + way * long, size * 0.36 + 4.0, Color.BLACK)
		Shapes.disc(self, here + way * long, size * 0.36, Ui.ACCENT)
	Shapes.disc(self, here, size + 5.0, Color.BLACK)
	Shapes.disc(self, here, size, ink)
	Shapes.disc(self, here, size - 5.0, Color.BLACK)
	Seats.mark(self, seat, here, size * 0.58, ink)
