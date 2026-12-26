extends Node2D
## Long Rope: a rope sweeps round the middle and reaches everybody in turn. Hop
## over it with your own button. A hop at the last moment counts double.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Crew := preload("res://shared/crew.gd")

const STAND := 0.72  # 1 is half the room
const AIR := 0.56  # seconds off the ground
const LAND := 0.2  # seconds before the next hop
const PUFFED := 0.6  # after a hop over nothing, so tapping madly does not help
const LATE := 0.1  # a tap this much too late still counts
const SKIM := 0.17  # taking off this close to the rope is worth double
const SLOWEST := 2.8  # seconds for one turn
const FASTEST := 1.75
const SECOND_ROPE := 11  # turns
const TURNS_BACK := 6  # from this turn on it may swing back
const FALL := 1.5
const HEAL := 45  # hops in a row that give a life back

enum { TURN, FALLEN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var angle := 0.0  # of the rope where people stand
var way := 1.0
var ropes := 1
var turns := 0.0  # swept so far
var pace := 0.0  # how fast it has become, in turns
var streak := 0
var air := PackedFloat32Array([0, 0, 0, 0])  # seconds left in the air
var tripped := -1
var sits: Array[bool] = [false, false, false, false]

var hud := Hud.new()
var seats := Seats.new()
var crew := Crew.new()

var _land := PackedFloat32Array([0, 0, 0, 0])
var _slack := PackedFloat32Array([0, 0, 0, 0])  # time left for a late tap
var _taken := PackedFloat32Array([9, 9, 9, 9])  # since the last take-off
var _cleared: Array[bool] = [true, true, true, true]  # hopped since the last fall
var _cost := PackedInt32Array([0, 0, 0, 0])  # lives each has lost
var _rest := PackedFloat32Array([0, 0, 0, 0])  # the turn when they may get up
var _useful: Array[bool] = [false, false, false, false]  # this hop cleared a rope
var _aim := PackedFloat32Array([0.3, 0.3, 0.3, 0.3])
var _swing := 0.0  # 1 to 0 while the rope turns back
var _back_at := 0.0
var _skims := 0
var _flash := PackedFloat32Array([0, 0, 0, 0])
var _time := 0.0


func _ready() -> void:
	hud.setup(self, "long_rope", "LONG ROPE", "")
	Shapes.prepare(self)
	seats.setup(hud)
	crew.setup(hud, seats)
	crew.asleep_after = 9.0
	seats.started.connect(_begin)
	crew.pressed.connect(_hop)
	restart()


func restart() -> void:
	phase = LOBBY
	crew.clear()
	seats.lobby()


func _begin() -> void:
	crew.begin(3)
	hud.show_hint("Tap to hop over the rope. Late is double", 9.0)
	angle = -PI / 2.0
	way = 1.0
	ropes = 1
	turns = 0.0
	pace = 0.0
	streak = 0
	_swing = 0.0
	_back_at = TURNS_BACK + rng.randf_range(0.0, 2.0)
	tripped = -1
	for seat in Seats.COUNT:
		sits[seat] = false
		_cost[seat] = 0
		_rest[seat] = 0.0
		_cleared[seat] = true
		_flash[seat] = 0.0
		seats.badge(seat, " ")
	_ready_all()
	phase = TURN
	clock = 0.0


func _ready_all() -> void:
	for seat in Seats.COUNT:
		air[seat] = 0.0
		_land[seat] = 0.0
		_slack[seat] = 0.0
		_taken[seat] = 9.0
		_plan(seat)


static func spot_angle(seat: int) -> float:
	return PI * 0.75 + seat * PI / 2.0


## Seconds for a whole turn.
func lap() -> float:
	var one := maxf(FASTEST, SLOWEST - pace * 0.055)
	return one if ropes == 1 else one + 0.75 - minf(pace * 0.01, 0.4)


## Radians a second, with its direction. It slows down before it swings back.
func speed() -> float:
	return way * TAU / lap() * (absf(_swing * 2.0 - 1.0) if _swing > 0.0 else 1.0)


## Seconds until a rope reaches a corner.
func due(seat: int) -> float:
	var least := TAU
	for i in ropes:
		var gap := (spot_angle(seat) - angle - i * PI) * way
		least = minf(least, fposmod(gap, TAU))
	return least * lap() / TAU


func _hop(seat: int) -> void:
	if phase != TURN:
		return
	if sits[seat]:
		if turns < _rest[seat]:
			return
		sits[seat] = false
		seats.out[seat] = false
		seats.queue_redraw()
		return
	if air[seat] > 0.0 or _land[seat] > 0.0:
		return
	air[seat] = AIR
	_taken[seat] = 0.0
	_useful[seat] = false
	hud.play("tap", 0.9 + seat * 0.12)
	if _slack[seat] > 0.0:
		_slack[seat] = 0.0
		_over(seat, true)


func advance(delta: float) -> void:
	if phase == LOBBY or crew.waits(delta):
		return
	_time += delta
	clock += delta
	for seat in Seats.COUNT:
		_flash[seat] = maxf(0.0, _flash[seat] - delta * 2.5)
	if phase == FALLEN:
		if clock >= FALL:
			if crew.lives <= 0:
				phase = LOBBY
				crew.finish()
			else:
				_again()
		return
	for seat in Seats.COUNT:
		if crew.minded(seat):
			_think(seat)
		_taken[seat] += delta
		if air[seat] > 0.0:
			air[seat] -= delta
			if air[seat] <= 0.0:
				_land[seat] = LAND if _useful[seat] else PUFFED
		else:
			_land[seat] -= delta
		if _slack[seat] > 0.0:
			_slack[seat] -= delta
			if _slack[seat] <= 0.0:
				_trip(seat)
				return
	_sweep(delta)


func _sweep(delta: float) -> void:
	if _swing > 0.0:
		var before := _swing
		_swing = maxf(0.0, _swing - delta / 1.1)
		if before >= 0.5 and _swing < 0.5:
			way = -way
			hud.play("whoosh", 0.8)
	var step := speed() * delta
	turns += absf(step) / TAU
	pace += absf(step) / TAU
	var from := angle
	angle += step
	for seat in Seats.COUNT:
		for i in ropes:
			var gap := angle_difference(from + i * PI, spot_angle(seat))
			var after := gap - step
			if absf(gap) < 1.0 and gap * way > 0.0 and after * way <= 0.0:
				_reach(seat)
	angle = fposmod(angle, TAU)
	if ropes == 1 and turns >= SECOND_ROPE:
		ropes = 2
		hud.play("open")
		hud.show_hint("Two ropes", 2.5)
	if turns >= _back_at and _swing <= 0.0:
		# Right after somebody's feet, so it comes to rest between two people.
		for seat in Seats.COUNT:
			var past := angle_difference(spot_angle(seat), angle) * way
			if past > 0.05 and past < 0.25:
				_swing = 1.0
				_back_at = turns + rng.randf_range(2.0, 5.0)
				break


func _reach(seat: int) -> void:
	if sits[seat]:
		return
	if air[seat] > 0.0:
		_over(seat, _taken[seat] < SKIM)
	else:
		_slack[seat] = LATE


func _over(seat: int, skim: bool) -> void:
	_cleared[seat] = true
	_useful[seat] = true
	streak += 1
	_skims = _skims + 1 if skim else 0
	crew.add(2 if skim else 1)
	hud.play("tick", 1.0 + minf(streak * 0.02, 0.8))
	if skim:
		_flash[seat] = 1.0
		hud.burst(_spot(seat), Ui.ACCENT, 6)
	if _skims == 4:
		# All four in a row at the last moment.
		_skims = 0
		crew.add(8)
		hud.play("great")
		for other in Seats.COUNT:
			_flash[other] = 1.0
	if streak % HEAL == 0 and crew.gain():
		hud.play("good", 1.3)
	_plan(seat)


## Whoever falls sits out two turns and then taps to get up. Nobody can cost
## more than two lives, so one weak player never ends it for the others. Alone,
## every fall counts.
func _trip(seat: int) -> void:
	phase = FALLEN
	clock = 0.0
	tripped = seat
	streak = 0
	_skims = 0
	var alone := seats.human.count(true) == 1
	if alone or (_cleared[seat] and _cost[seat] < 2):
		_cost[seat] += 1
		crew.lose()
	if not alone:
		_rest[seat] = turns + 2.0
		sits[seat] = true
		seats.out[seat] = true
		seats.queue_redraw()
	_cleared[seat] = false
	hud.play("hit")
	hud.shake(12)
	hud.buzz(50)


func _again() -> void:
	phase = TURN
	clock = 0.0
	tripped = -1
	pace = maxf(0.0, pace - 4.0)
	_swing = 0.0
	# Everybody gets most of a gap to find their feet.
	angle = spot_angle(rng.randi_range(0, 3)) + 0.08 * way
	_ready_all()


## Computers mean to take off a little before the rope, and now and then dream.
func _plan(seat: int) -> void:
	_aim[seat] = 0.27 + rng.randfn(0.0, 0.055)
	if rng.randf() < 0.004 + pace * 0.0007:
		_aim[seat] = -0.3


func _think(seat: int) -> void:
	crew.act(seat, air[seat] <= 0.0 and _land[seat] <= 0.0 and (not sits[seat]) and absf(due(seat) - _aim[seat]) < 0.05 or sits[seat] and turns >= _rest[seat] and air[seat] <= 0.0 and not crew.held[seat])


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unit() -> float:
	var here := seats.field().size
	return minf(here.x, here.y) / 2.0


func _spot(seat: int) -> Vector2:
	return seats.field().get_center() + Vector2.from_angle(spot_angle(seat)) * STAND * _unit()


func _draw() -> void:
	if phase == LOBBY:
		return
	var middle := seats.field().get_center()
	var unit := _unit()
	for seat in Seats.COUNT:
		Shapes.ring(self, _spot(seat), 62.0, 0.05, Ui.DIM)
	for seat in Seats.COUNT:
		if air[seat] <= 0.0:
			_draw_one(seat)
	for i in ropes:
		_draw_rope(middle, unit, angle + i * PI)
	for seat in Seats.COUNT:
		if air[seat] > 0.0:
			_draw_one(seat)
	# The two who turn the rope share one hat.
	Shapes.disc(self, middle, 34.0, Color.BLACK)
	Shapes.disc(self, middle, 28.0, Color.WHITE)
	Shapes.disc(self, middle, 12.0, Color.BLACK)


## The end of the rope drags behind.
func _draw_rope(middle: Vector2, unit: float, at: float) -> void:
	var points := PackedVector2Array()
	var drag := speed() * 0.16
	for k in 13:
		var far := k / 12.0
		var bend := drag * (STAND - far) + sin(_time * 9.0 - k * 0.8) * 0.03 * far
		if phase == FALLEN:
			bend += sin(k * 1.1) * 0.12 * far
		points.append(middle + Vector2.from_angle(at + bend) * far * unit)
	draw_polyline(points, Color.BLACK, 24.0)
	draw_polyline(points, Ui.ACCENT, 13.0)
	Shapes.disc(self, points[12], 13.0, Ui.ACCENT)


func _draw_one(seat: int) -> void:
	var here := _spot(seat)
	var high := sin(clampf(air[seat] / AIR, 0.0, 1.0) * PI)
	var ink := Color.WHITE
	if sits[seat]:
		ink = Color(0.55, 0.55, 0.55)
	if high > 0.0:
		Shapes.disc(self, here, 40.0 - high * 8.0, Color(0.25, 0.25, 0.25))
	var size := 41.0 * (1.0 + high * 0.55)
	var spin := 0.0
	if phase == FALLEN and seat == tripped:
		spin = clock * 14.0 * maxf(0.0, 1.0 - clock)
		here += Vector2(sin(clock * 40.0), cos(clock * 33.0)) * 9.0 * maxf(0.0, 1.0 - clock * 1.4)
		for k in 6:
			var star := Vector2.from_angle(k * TAU / 6.0 + clock * 3.0)
			draw_line(here + star * 58.0, here + star * 78.0, Color.WHITE, 8.0)
	var out := Vector2.from_angle(spot_angle(seat) + spin)
	for foot: float in [-1.0, 1.0]:
		Shapes.disc(self, here + out.orthogonal() * foot * size * 0.55 - out * size * (0.75 if high <= 0.0 else 0.45), size * 0.34, ink)
	Shapes.disc(self, here, size + 5.0, Color.BLACK)
	Shapes.disc(self, here, size, Ui.ACCENT if _flash[seat] > 0.0 else ink)
	Shapes.disc(self, here, size - 6.0, Color.BLACK)
	draw_set_transform(here, spin)
	Seats.mark(self, seat, Vector2.ZERO, size * 0.55, ink)
	draw_set_transform(Vector2.ZERO)
