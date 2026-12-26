extends Node2D
## Crossroads: a road runs in from every corner, and its light is yours. Hold
## your button to stop the cars. Let them all through without a crash, and
## without a queue that reaches back to your corner.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Crew := preload("res://shared/crew.gd")

# Lengths: 1 is half the room.
const ROAD := 1.36  # from a corner to the middle
const LINE := 0.98  # where the cars stop
const LANE := 0.095  # each side of the middle of the road
const LONG := 0.17
const GAP := 0.05
const SPEED := 0.62
const TOUCH := 0.125
const PACKED := 2.6  # seconds a full queue may stand
const REST := 1.5
const WAVE := 3  # cars let go together before each is worth double
const VAN := 5
const ASK := 1.1  # a computer's light blinks this long before it lets cars go
const HEAL := 60  # cars

enum { DRIVE, CRASH, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var time := 0.0
var cars: Array[Dictionary] = []  # {road, at, speed, van, stopped, passed}
var passed := 0
var full := PackedFloat32Array([0, 0, 0, 0])  # how long the queue has been full

var hud := Hud.new()
var seats := Seats.new()
var crew := Crew.new()

var _next := PackedFloat32Array([0, 0, 0, 0])
var _wave := PackedInt32Array([0, 0, 0, 0])
var _cost := PackedInt32Array([0, 0, 0, 0])
var _turn := 0  # which street the computers think should go
var _turn_for := 0.0
var _late := PackedFloat32Array([0, 0, 0, 0])
var _patience := PackedFloat32Array([0, 0, 0, 0])
var _asks := PackedFloat32Array([0, 0, 0, 0])
var _van_in := 6
var _bang := Vector2.ZERO
var _flash: Array[Vector3] = []


func _ready() -> void:
	hud.setup(self, "crossroads", "CROSSROADS", "")
	Shapes.prepare(self)
	seats.setup(hud)
	crew.setup(hud, seats)
	crew.asleep_after = 9.0
	seats.started.connect(_begin)
	crew.pressed.connect(_on_red)
	restart()


func restart() -> void:
	phase = LOBBY
	cars.clear()
	crew.clear()
	seats.lobby()


func _begin() -> void:
	crew.begin(3)
	hud.show_hint("Hold to stop your road. No crash, no long queue", 10.0)
	phase = DRIVE
	clock = 0.0
	time = 0.0
	passed = 0
	_turn = rng.randi_range(0, 1)
	_turn_for = 0.0
	_van_in = 5
	_flash.clear()
	for seat in Seats.COUNT:
		seats.badge(seat, " ")
		full[seat] = 0.0
		_next[seat] = 0.3 + 1.1 * ((seat * 3) % 4)
		_wave[seat] = 0
		_cost[seat] = 0
		_late[seat] = 0.0
		_patience[seat] = 0.0
		_asks[seat] = 0.0


func _on_red(seat: int) -> void:
	if phase == DRIVE:
		_wave[seat] = 0
		hud.play("tick", 0.7 + seat * 0.08)


## From the middle towards a corner.
static func out(seat: int) -> Vector2:
	return [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)][seat] * sqrt(0.5)


## Cars keep to the right.
static func spot(road: int, at: float) -> Vector2:
	var way := -out(road)
	return way * (at - ROAD) + way.orthogonal() * LANE * -1.0


static func street(seat: int) -> int:
	return seat % 2


## Seconds between two cars on one road.
func spacing() -> float:
	return maxf(0.75, 3.9 - time * 0.028)


func queue(seat: int) -> int:
	var many := 0
	for car in cars:
		if car.road == seat and car.at < LINE and car.speed < SPEED * 0.5:
			many += 1
	return many


func advance(delta: float) -> void:
	if phase == LOBBY or crew.waits(delta):
		return
	clock += delta
	for i in range(_flash.size() - 1, -1, -1):
		_flash[i].z -= delta * 2.0
		if _flash[i].z <= 0.0:
			_flash.remove_at(i)
	if phase == CRASH:
		if clock >= REST:
			if crew.lives <= 0:
				phase = LOBBY
				crew.finish()
				return
			phase = DRIVE
			clock = 0.0
		return
	time += delta
	_steer_lights(delta)
	_arrive(delta)
	_drive(delta)
	_look_for_bumps()


func _arrive(delta: float) -> void:
	for seat in Seats.COUNT:
		_next[seat] -= delta
		var last := 9.0
		for car in cars:
			if car.road == seat:
				last = minf(last, car.at)
		var room := last > LONG + GAP
		if _next[seat] <= 0.0 and room:
			_next[seat] = spacing() * rng.randf_range(0.65, 1.35)
			_van_in -= 1
			var van := _van_in <= 0
			if van:
				_van_in = rng.randi_range(8, 13)
			cars.append({"road": seat, "at": 0.0, "speed": SPEED, "van": van, "stopped": false, "passed": false})
		if room:
			full[seat] = maxf(0.0, full[seat] - delta * 2.0)
		elif _next[seat] <= 0.0:
			full[seat] += delta
		seats.light(seat, full[seat] > 0.3 and fmod(full[seat], 0.4) < 0.25)
		if full[seat] >= PACKED:
			_bump(seat, spot(seat, 0.3))
			for i in range(cars.size() - 1, -1, -1):
				if cars[i].road == seat and cars[i].at < LINE:
					cars.remove_at(i)
			full[seat] = 0.0
			return


## Every car looks at the one ahead and at the light.
func _drive(delta: float) -> void:
	var ahead := PackedFloat32Array([99, 99, 99, 99])
	for i in range(cars.size()):
		var car := cars[i]
		var road: int = car.road
		var stop := ahead[road] - LONG - GAP
		if crew.held[road] and car.at <= LINE + 0.001:
			stop = minf(stop, LINE)
		var gap: float = stop - car.at
		var want := clampf(gap * 5.0, 0.0, SPEED)
		car.speed = move_toward(car.speed, want, (2.2 if want > car.speed else 5.0) * delta)
		car.at += minf(car.speed * delta, maxf(0.0, gap))
		if car.speed < 0.05:
			car.stopped = true
		ahead[road] = car.at
		if not car.passed and car.at > ROAD + 0.25:
			_through(car)
	for i in range(cars.size() - 1, -1, -1):
		if cars[i].at > ROAD * 2.0 + 0.1:
			cars.remove_at(i)


func _through(car: Dictionary) -> void:
	car.passed = true
	passed += 1
	_wave[car.road] += 1
	var here := spot(car.road, car.at)
	var worth := 1
	if car.van and not car.stopped:
		worth = VAN
	elif _wave[car.road] > WAVE and car.stopped:
		worth = 2
	if worth > 1:
		_flash.append(Vector3(here.x, here.y, 1.0))
		hud.play("good", 1.0 + minf(_wave[car.road] * 0.05, 0.5))
	if worth == VAN:
		hud.burst(place(here), Ui.ACCENT, 16)
	crew.add(worth)
	if passed % HEAL == 0 and crew.gain():
		hud.play("great")


func _look_for_bumps() -> void:
	for i in cars.size():
		var a := cars[i]
		if absf(a.at - ROAD) > 0.35:
			continue
		for j in i:
			var b := cars[j]
			if street(a.road) == street(b.road) or absf(b.at - ROAD) > 0.35:
				continue
			if spot(a.road, a.at).distance_to(spot(b.road, b.at)) < TOUCH:
				# The one who came later was to blame.
				_bump(a.road if a.at < b.at else b.road, (spot(a.road, a.at) + spot(b.road, b.at)) / 2.0)
				return


## Nobody loses more than two lives for the others.
func _bump(seat: int, where: Vector2) -> void:
	phase = CRASH
	clock = 0.0
	_bang = where
	if seats.human.count(true) == 1 or _cost[seat] < 2 or crew.minded(seat):
		crew.lose()
	_cost[seat] += 1
	hud.play("hit")
	hud.shake(14)
	hud.buzz(60)
	hud.burst(place(where), Color.WHITE, 24)
	for i in range(cars.size() - 1, -1, -1):
		if spot(cars[i].road, cars[i].at).distance_to(where) < 0.3 or absf(cars[i].at - ROAD) < 0.3:
			cars.remove_at(i)


## Is a car of the other street in the way, or about to be?
func busy(seat: int) -> bool:
	for car in cars:
		if street(car.road) != street(seat) and car.at > LINE + 0.02 and car.at < ROAD + 0.2:
			return true
	return false


## Which street has waited longest should go. All computers agree on this, but
## each notices it a little sooner or later.
func _steer_lights(delta: float) -> void:
	_turn_for += delta
	var here := maxi(queue(_turn), queue(_turn + 2))
	var there := queue(1 - _turn) + queue(3 - _turn)
	if _turn_for > 2.6 and there > 0 and (here == 0 and there >= 2 or there >= 4 or _turn_for > 5.5):
		_turn = 1 - _turn
		_turn_for = 0.0
		for seat in Seats.COUNT:
			_late[seat] = rng.randf_range(0.2, 0.5)
			if rng.randf() < 0.05:
				_late[seat] = 1.0
			_patience[seat] = 0.0
			_asks[seat] = 0.0
	for seat in Seats.COUNT:
		if not crew.minded(seat):
			continue
		_late[seat] -= delta
		if _late[seat] > 0.0:
			continue
		if street(seat) != _turn:
			_asks[seat] = 0.0
			crew.act(seat, true)
		elif crew.held[seat]:
			# Blink first, then wait a little longer for the junction to clear.
			_asks[seat] += delta
			if _asks[seat] < ASK:
				continue
			_patience[seat] += delta
			if not busy(seat) or _patience[seat] > 2.5:
				crew.act(seat, false)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unit() -> float:
	var here := seats.field().size
	return minf(here.x, here.y) / 2.0


func place(at: Vector2) -> Vector2:
	return seats.field().get_center() + at * _unit()


func _draw() -> void:
	if phase == LOBBY:
		return
	var unit := _unit()
	var wide := LANE * 4.0 * unit
	for seat in [0, 1]:
		draw_line(place(out(seat) * ROAD * 0.99), place(-out(seat) * ROAD * 0.99), Color.WHITE, wide + 10.0)
	for seat in [0, 1]:
		draw_line(place(out(seat) * ROAD), place(-out(seat) * ROAD), Color(0.17, 0.17, 0.17), wide)
	for seat in Seats.COUNT:
		for k in 5:
			var from := 0.36 + k * 0.2
			draw_line(place(out(seat) * from), place(out(seat) * (from + 0.09)), Color(0.55, 0.55, 0.55), 5.0)
	for seat in Seats.COUNT:
		_draw_light(seat, unit)
	for car in cars:
		_draw_car(car, unit)
	for flash in _flash:
		Shapes.ring(self, place(Vector2(flash.x, flash.y)), (0.13 + 0.12 * (1.0 - flash.z)) * unit, 0.2, Ui.ACCENT)
	if phase == CRASH:
		var here := place(_bang)
		var part := clampf(clock * 2.2, 0.0, 1.0)
		for k in 12:
			var way := Vector2.from_angle(k * TAU / 12.0 + 0.2)
			draw_line(here + way * (26.0 + part * 40.0), here + way * (60.0 + part * 75.0 + 20.0 * (k % 2)), Color.WHITE, 12.0 * (1.0 - part) + 3.0)


## A bar across the lane when it is shut, and the owner's mark beside the road.
func _draw_light(seat: int, unit: float) -> void:
	var way := -out(seat)
	var side := -way.orthogonal()
	var line := place(way * (LINE + LONG * 0.62 - ROAD))
	var shut := crew.held[seat]
	var from := line + side * LANE * 0.25 * unit
	var to := line + side * LANE * 1.85 * unit
	if shut:
		draw_line(from, to, Color.WHITE, 13.0)
	var post := line + side * (LANE * 2.0 * unit + 34.0)
	var asking := _asks[seat] > 0.0 and _asks[seat] < ASK and fmod(clock, 0.3) < 0.15
	Shapes.disc(self, post, 31.0, Color.BLACK)
	Shapes.ring(self, post, 28.0, 1.0 if shut != asking else 0.15, Color.WHITE)
	Seats.mark(self, seat, post, 14.0, Color.BLACK if shut != asking else Color.WHITE, Color.WHITE if shut != asking else Color.BLACK)


func _draw_car(car: Dictionary, unit: float) -> void:
	var way := -out(car.road)
	var long := LONG * unit * (1.05 if car.van else 0.92)
	var wide := LANE * 1.25 * unit
	draw_set_transform(place(spot(car.road, car.at)), way.angle())
	draw_rect(Rect2(-long / 2.0 - 4.0, -wide / 2.0 - 4.0, long + 8.0, wide + 8.0), Color.BLACK)
	draw_rect(Rect2(-long / 2.0, -wide / 2.0, long, wide), Ui.ACCENT if car.van else Color.WHITE)
	draw_rect(Rect2(long * 0.12, -wide * 0.36, long * 0.16, wide * 0.72), Color.BLACK)
	if car.van:
		draw_rect(Rect2(-long * 0.32, -4.0, long * 0.34, 8.0), Color.BLACK)
		draw_rect(Rect2(-long * 0.15 - 4.0, -long * 0.17, 8.0, long * 0.34), Color.BLACK)
	draw_set_transform(Vector2.ZERO)
