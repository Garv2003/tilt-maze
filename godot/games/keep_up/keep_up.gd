extends Node2D
## Keep Up: four runners share one screen, and a tap jumps. The first one pulls
## the picture along. Whoever falls into a hole or drops off the back floats in a
## bubble until the next gate. The first through three gates wins.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Thumb := preload("res://shared/thumb.gd")

# Lengths are in pixels of a view 664 wide. Heights count upwards.
const GOAL := 3
const VIEW := Vector2(664, 648)
const LEAD := 290.0  # the first runner is kept this far from the back edge
const RUN := 285.0  # pixels a second
const FASTER := 11.0  # more after every gate
const JUMP := 760.0
const FALL := 2350.0
const CLEAR := 1.4  # how much a boost adds, as a factor
const SPARK := 1.22  # and a jump at the last moment
const NEAR := 44.0  # how late that is
const DRAFT := 0.08  # those behind run a little faster
const LATE := 0.08  # a jump this long after the edge still counts
const EARLY := 0.13  # and this long before landing
const HURDLE := Vector2(34, 42)
const HIGH := 104.0  # the upper road
const UNDER := 76.0  # room below a hanging block
const HEAD := 27.0
const TALL := 62.0
const STUMBLE := 0.7
const SLOW := 0.3
const PIT := -110.0
const REST := 2.0

enum { PLAY, SHOWN, LOBBY }

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var camera := 0.0
var x := PackedFloat32Array([0, 0, 0, 0])
var y := PackedFloat32Array([0, 0, 0, 0])
var up := PackedFloat32Array([0, 0, 0, 0])  # speed upwards
var trip := PackedFloat32Array([0, 0, 0, 0])  # seconds of stumbling left
var safe := PackedFloat32Array([0, 0, 0, 0])
var boost := PackedFloat32Array([0, 0, 0, 0])
var boost_by := PackedFloat32Array([1, 1, 1, 1])
var bubble: Array[bool] = [false, false, false, false]
var stood := PackedFloat32Array([0, 0, 0, 0])  # seconds since the feet touched
var gate := 0.0  # where the next one is
var gates := 0
var winner := -1

# The track, from left to right.
var roads: Array[Dictionary] = []  # {from, to, top}
var hurdles: Array[Dictionary] = []  # {at, top}
var blocks: Array[Dictionary] = []  # {from, to}
var pads: Array[Dictionary] = []  # {from, to, top}
var facts := {"stumbles": 0, "pits": 0, "left_behind": 0, "stomps": 0, "sparks": 0, "pads": 0, "all_fell": 0}

var hud := Hud.new()
var seats := Seats.new()
var thumbs: Array = [Thumb.new(), Thumb.new(), Thumb.new(), Thumb.new()]

var _built := 0.0
var _gate_at: Array[float] = []
var _wanted := PackedFloat32Array([0, 0, 0, 0])  # a jump asked for a little early
var _far := PackedFloat32Array([0, 0, 0, 0])  # where each one fell
var _seen := PackedFloat32Array([0, 0, 0, 0])  # what a computer made its mind up about
var _leap := PackedFloat32Array([0, 0, 0, 0])  # and where it will jump
var _down := PackedFloat32Array([0, 0, 0, 0])
var _dared := {}
var _step := PackedFloat32Array([0, 0, 0, 0])


func _ready() -> void:
	hud.setup(self, "keep_up", "KEEP UP", "")
	Shapes.prepare(self)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(jump)
	restart()


func restart() -> void:
	phase = LOBBY
	seats.lobby()


func _begin() -> void:
	phase = PLAY
	clock = 0.0
	gates = 0
	winner = -1
	roads.clear()
	hurdles.clear()
	blocks.clear()
	pads.clear()
	_gate_at.clear()
	_dared.clear()
	facts = {"stumbles": 0, "pits": 0, "left_behind": 0, "stomps": 0, "sparks": 0, "pads": 0, "all_fell": 0}
	_built = -400.0
	_road(700.0)
	_extend()
	gate = _gate_at[0]
	var skill := seats.skill()
	for seat in Seats.COUNT:
		thumbs[seat].computer(skill)
		_stand(seat, 0.0, 0.0)
	camera = -LEAD * 0.6
	hud.message.text = "First to %d gates" % GOAL
	hud.show_hint("Tap to jump. Be first at the gate", 8.0)


func _stand(seat: int, at: float, high: float) -> void:
	x[seat] = at
	y[seat] = high
	up[seat] = 0.0
	trip[seat] = 0.0
	safe[seat] = 0.7
	boost[seat] = 0.0
	stood[seat] = 0.0 if high == 0.0 else 9.0
	bubble[seat] = false
	seats.out[seat] = false
	_wanted[seat] = 0.0
	_seen[seat] = -INF
	_leap[seat] = INF
	seats.queue_redraw()


# --- The track --------------------------------------------------------------

func _road(long: float) -> void:
	if not roads.is_empty() and roads[-1].top == 0.0 and is_equal_approx(roads[-1].to, _built):
		roads[-1].to += long
	else:
		roads.append({"from": _built, "to": _built + long, "top": 0.0})
	_built += long


## Always knows the track up to the gate after the next one.
func _extend() -> void:
	while _gate_at.size() < 2:
		_section(gates + _gate_at.size())


## From one gate to the next: every kind of piece, in any order. Each piece can
## be passed on the lower road with one jump, and has room to land behind it.
func _section(number: int) -> void:
	var kinds := ["hurdle", "pit", "fork", "block" if number > 0 else "hurdle", ["pit", "twins", "fork"][rng.randi_range(0, 2)]]
	if number == 0:
		kinds = ["hurdle", "pit", "fork", "hurdle"]
	else:
		for i in range(kinds.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var held: String = kinds[i]
			kinds[i] = kinds[j]
			kinds[j] = held
	var room := maxf(235.0, 320.0 - number * 14.0)
	for kind: String in kinds:
		_road(room + rng.randf() * 60.0)
		match kind:
			"hurdle":
				hurdles.append({"at": _built, "top": 0.0})
				_road(HURDLE.x)
			"twins":
				hurdles.append({"at": _built, "top": 0.0})
				_road(330.0)
				hurdles.append({"at": _built, "top": 0.0})
				_road(HURDLE.x)
			"pit":
				_built += rng.randf_range(105.0, minf(120.0 + number * 4.0, 140.0))
			"block":
				blocks.append({"from": _built, "to": _built + 150.0})
				_road(150.0)
			"fork":
				_fork()
	_road(330.0)
	_gate_at.append(_built)
	_road(230.0)


## The upper road has the boost, and something nasty right behind it.
func _fork() -> void:
	var from := _built
	if rng.randf() < 0.5:
		roads.append({"from": from, "to": from + 560.0, "top": HIGH})
		pads.append({"from": from + 190.0, "to": from + 260.0, "top": HIGH})
		hurdles.append({"at": from + 440.0, "top": HIGH})
		_low(560.0)
	else:
		roads.append({"from": from, "to": from + 300.0, "top": HIGH})
		pads.append({"from": from + 150.0, "to": from + 220.0, "top": HIGH})
		roads.append({"from": from + 460.0, "to": from + 760.0, "top": HIGH})
		pads.append({"from": from + 560.0, "to": from + 630.0, "top": HIGH})
		hurdles.append({"at": from + 400.0, "top": 0.0})
		_low(760.0)


## The lower road goes on beneath, so the last piece of it is made longer.
func _low(long: float) -> void:
	for i in range(roads.size() - 1, -1, -1):
		if roads[i].top == 0.0:
			roads[i].to += long
			break
	_built += long
	# Later pieces must join this road, not the upper one.
	roads.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.to < b.to or a.to == b.to and a.top > b.top)


## Forgets what lies behind.
func _trim() -> void:
	var old := camera - 60.0
	for list: Array in [roads, blocks, pads]:
		while not list.is_empty() and list[0].to < old:
			list.pop_front()
	while not hurdles.is_empty() and hurdles[0].at < old - 40.0:
		hurdles.pop_front()


# --- The rules --------------------------------------------------------------

func jump(seat: int) -> void:
	if phase != PLAY or bubble[seat]:
		return
	if stood[seat] <= LATE and up[seat] <= 0.0:
		_leave(seat)
	else:
		_wanted[seat] = EARLY


func _leave(seat: int) -> void:
	_wanted[seat] = 0.0
	stood[seat] = 9.0
	up[seat] = JUMP
	if _is_near(seat):
		# At the last moment: a little spark of speed.
		facts.sparks += 1
		if boost[seat] <= 0.0 or boost_by[seat] < SPARK:
			boost_by[seat] = SPARK
			boost[seat] = 0.45
		if seats.human[seat]:
			hud.play("good", 1.3)
			hud.burst(place(Vector2(x[seat], y[seat])), Color.WHITE, 6)
	elif seats.human[seat]:
		hud.play("tap", 1.1 + seat * 0.08)


## Is there a hole or a hurdle right in front of the feet?
func _is_near(seat: int) -> bool:
	for hurdle in hurdles:
		var gap: float = hurdle.at - x[seat]
		if gap > 0.0 and gap < NEAR + 22.0 and absf(hurdle.top - y[seat]) < 10.0:
			return true
	for road in roads:
		var gap: float = road.to - x[seat]
		if absf(gap) < NEAR and absf(road.top - y[seat]) < 10.0:
			return true
	return false


func speed() -> float:
	return RUN + minf(gates, 8.0) * FASTER


func advance(delta: float) -> void:
	if phase == LOBBY:
		return
	clock += delta
	if phase == SHOWN:
		if clock >= REST:
			phase = LOBBY
			seats.finish()
		return
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			seats.act(seat, wish(seat, delta))
	var first := _first()
	for seat in Seats.COUNT:
		if not bubble[seat]:
			_move(seat, delta, first)
	_stomps()
	for seat in Seats.COUNT:
		if not bubble[seat]:
			if y[seat] < PIT:
				facts.pits += 1
				_float(seat, "Fell in!")
			elif x[seat] < camera - 6.0:
				facts.left_behind += 1
				_float(seat, "Too slow!")
	if bubble.count(false) == 0:
		_all_fell()
		return
	first = _first()
	camera = maxf(camera, lerpf(camera, first - LEAD, 1.0 - exp(-7.0 * delta)))
	if first >= gate:
		_pass_gate(first)
	_trim()


func _first() -> float:
	var best := -INF
	for seat in Seats.COUNT:
		if not bubble[seat]:
			best = maxf(best, x[seat])
	return best


func _move(seat: int, delta: float, first: float) -> void:
	trip[seat] = maxf(0.0, trip[seat] - delta)
	safe[seat] = maxf(0.0, safe[seat] - delta)
	boost[seat] = maxf(0.0, boost[seat] - delta)
	_wanted[seat] = maxf(0.0, _wanted[seat] - delta)
	stood[seat] += delta
	var fast := speed() * (1.0 + DRAFT * clampf((first - x[seat]) / 160.0, 0.0, 1.0))
	if trip[seat] > 0.0:
		fast *= SLOW
	elif boost[seat] > 0.0:
		fast *= boost_by[seat]
	x[seat] += fast * delta
	_step[seat] += fast * delta
	var before := y[seat]
	up[seat] -= FALL * delta
	y[seat] += up[seat] * delta
	if up[seat] <= 0.0:
		for road in roads:
			# The feet may be a little too low at the far side of a hole.
			var slack := 28.0 if road.top == 0.0 else 9.0
			if x[seat] >= road.from - 8.0 and x[seat] <= road.to + 4.0 and before >= road.top - slack and y[seat] <= road.top:
				y[seat] = road.top
				up[seat] = 0.0
				stood[seat] = 0.0
				if _wanted[seat] > 0.0:
					_leave(seat)
				break
	for pad in pads:
		if x[seat] >= pad.from and x[seat] <= pad.to and absf(y[seat] - pad.top) < 14.0 and (boost[seat] <= 0.3 or boost_by[seat] < CLEAR):
			facts.pads += 1
			boost_by[seat] = CLEAR
			boost[seat] = 0.85
			hud.play("whoosh", 1.2)
	if safe[seat] > 0.0:
		return
	for hurdle in hurdles:
		if x[seat] > hurdle.at - 8.0 and x[seat] < hurdle.at + HURDLE.x + 6.0 and y[seat] > hurdle.top - 10.0 and y[seat] < hurdle.top + HURDLE.y - 8.0:
			_stumble(seat)
			return
	for block in blocks:
		if x[seat] > block.from and x[seat] < block.to and y[seat] + TALL > UNDER + 12.0 and y[seat] < 200.0:
			up[seat] = minf(up[seat], -150.0)
			_stumble(seat)
			return


func _stumble(seat: int) -> void:
	facts.stumbles += 1
	trip[seat] = STUMBLE
	safe[seat] = STUMBLE + 0.45
	boost[seat] = 0.0
	hud.play("hit", 1.3)
	hud.burst(place(Vector2(x[seat], y[seat] + 30.0)), Color.WHITE, 8)
	if seats.human[seat]:
		hud.buzz(25)


## Coming down on a head: up again, and the one below is flat for a moment.
func _stomps() -> void:
	# Somebody else is asked first every time, so no seat has an advantage.
	var start := rng.randi_range(0, 3)
	for i in Seats.COUNT:
		var seat := (start + i) % Seats.COUNT
		if bubble[seat] or up[seat] > -120.0:
			continue
		for other in Seats.COUNT:
			if other == seat or bubble[other] or safe[other] > 0.0 or absf(x[other] - x[seat]) > 22.0:
				continue
			var over := y[seat] - y[other]
			if over > 26.0 and over < TALL and up[other] > up[seat]:
				facts.stomps += 1
				up[seat] = JUMP * 0.85
				boost_by[seat] = SPARK
				boost[seat] = 0.4
				trip[other] = 0.35
				safe[other] = 0.9
				hud.play("tap", 1.7)
				hud.shake(4)
				if facts.stomps == 1:
					hud.show_hint("%s jumped on %s!" % [Seats.NAMES[seat], Seats.NAMES[other]], 2.5)
				break


func _float(seat: int, why: String) -> void:
	bubble[seat] = true
	_far[seat] = x[seat]
	seats.out[seat] = true
	seats.badge(seat, why)
	seats.queue_redraw()
	hud.play("bad", 1.2)
	if seats.human[seat]:
		hud.buzz(40)


func _pass_gate(first: float) -> void:
	gates += 1
	for seat in Seats.COUNT:
		if not bubble[seat] and x[seat] == first:
			_reward(seat)
	hud.play("great")
	hud.burst(place(Vector2(gate, 90.0)), Ui.ACCENT, 26)
	_next_gate()
	# Bubbles burst, and those in them drop in behind the first one.
	var place_in_line := 0
	var start := rng.randi_range(0, 3)
	for i in Seats.COUNT:
		var seat := (start + i) % Seats.COUNT
		if bubble[seat]:
			_stand(seat, first - 90.0 - 26.0 * place_in_line, 210.0)
			place_in_line += 1
		seats.badge(seat, "")


func _next_gate() -> void:
	_gate_at.pop_front()
	_extend()
	gate = _gate_at[0]
	if gates == 1:
		hud.show_hint("Try the upper road: it is faster", 4.0)


func _reward(seat: int) -> void:
	seats.score(seat, 1)
	if seats.points[seat] >= GOAL:
		phase = SHOWN
		clock = 0.0
		winner = seat
		seats.light(seat)


## Nobody left: whoever got furthest has the gate, and all start again behind it.
func _all_fell() -> void:
	facts.all_fell += 1
	var best := 0
	for seat in Seats.COUNT:
		_far[seat] += rng.randf() * 0.5
		if _far[seat] > _far[best]:
			best = seat
	gates += 1
	hud.show_hint("All fell! %s got furthest" % Seats.NAMES[best], 3.0)
	hud.play("good")
	var here := gate
	_reward(best)
	_next_gate()
	camera = here - LEAD * 0.75
	for seat in Seats.COUNT:
		_stand(seat, here - 40.0, 210.0)
		seats.badge(seat, "")
	_trim()


# --- The computer -----------------------------------------------------------

## Should this seat hold its button now? It decides once about each thing ahead
## where to jump, and then presses a little too early or too late.
func wish(seat: int, delta: float) -> bool:
	_down[seat] -= delta
	if _down[seat] > 0.0:
		return true
	if phase != PLAY or bubble[seat]:
		return false
	var next := _ahead(seat)
	if next[0] != _seen[seat]:
		_seen[seat] = next[0]
		var thumb: Thumb = thumbs[seat]
		_leap[seat] = next[1] + thumb.miss(rng) * speed()
		if thumb.slips(rng):
			# Jumps far too soon, or forgets to.
			_leap[seat] = next[1] - 80.0 if rng.randf() < 0.5 else INF
	if x[seat] >= _leap[seat] and stood[seat] <= LATE:
		_leap[seat] = INF
		_down[seat] = 0.07
		return true
	return false


## The next thing on this road: [where it is, where to jump].
func _ahead(seat: int) -> Array:
	var here := x[seat]
	var level := HIGH if y[seat] > HIGH - 12.0 else 0.0
	var near := here + 460.0
	var found := [INF, INF]
	for hurdle in hurdles:
		if hurdle.top == level and hurdle.at > here and hurdle.at < near:
			near = hurdle.at
			found = [near, near - 72.0]
	for road in roads:
		if road.top == level and road.to > here and road.from <= here and road.to < near:
			near = road.to
			if level == 0.0 or _goes_on(road.to):
				found = [near, near - 16.0]
			else:
				found = [near, INF]
		elif road.top > level and road.from > here and road.from - 40.0 < near and boost[seat] <= 0.0:
			# The upper road, if this player dares to.
			if _dares(road.from, seat):
				near = road.from - 40.0
				found = [road.from, road.from - 45.0]
	return found


## Made up once for each upper road.
func _dares(from: float, seat: int) -> bool:
	var what := Vector2(from, seat)
	if not _dared.has(what):
		_dared[what] = rng.randf() < 0.6
	return _dared[what]


## Does the upper road continue behind a hole?
func _goes_on(edge: float) -> bool:
	for road in roads:
		if road.top > 0.0 and road.from > edge and road.from < edge + 200.0:
			return true
	return false


# --- Drawing ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _by() -> float:
	var here := seats.field().size
	return minf(here.x / VIEW.x, here.y / VIEW.y)


## The road lies in the lower part of the field.
func place(spot: Vector2) -> Vector2:
	var room := seats.field()
	var by := _by()
	return Vector2(room.position.x + (spot.x - camera) * by, room.get_center().y + (150.0 - spot.y) * by)


func _draw() -> void:
	if phase == LOBBY:
		return
	var room := seats.field()
	var by := _by()
	var left := camera
	var right := camera + room.size.x / by
	draw_set_transform(place(Vector2(camera, 0)), 0.0, Vector2(by, by))
	# From here on: x from the back edge, y downwards from the lower road.
	_draw_far(right - left)
	for road in roads:
		if road.from < right and road.to > left:
			_draw_road(maxf(road.from - left, 0.0), minf(road.to, right) - left, -road.top, road.from >= left, road.to <= right)
	for pad in pads:
		if pad.from < right and pad.to > left:
			_draw_pad(pad.from - left, -pad.top)
	for block in blocks:
		if block.from < right and block.to > left:
			_draw_block(maxf(block.from - left, 0.0), minf(block.to, right) - left)
	for hurdle in hurdles:
		if hurdle.at < right - 30.0 and hurdle.at > left:
			_draw_hurdle(hurdle.at - left, -hurdle.top)
	for at in _gate_at:
		if at < right - 20.0:
			_draw_gate(at - left)
	for seat in Seats.COUNT:
		_draw_runner(seat)
	draw_rect(Rect2(-3, -330, 6, 440), Color.WHITE)
	for i in 11:
		# The teeth at the back: do not get caught.
		var top := -330.0 + i * 40.0
		draw_primitive(PackedVector2Array([Vector2(0, top), Vector2(22, top + 20), Vector2(0, top + 40)]), PackedColorArray([Color.WHITE]), PackedVector2Array())
	draw_set_transform(Vector2.ZERO)


## Posts far away slide past slowly.
func _draw_far(wide: float) -> void:
	for i in 8:
		var at := fposmod(i * 150.0 - camera * 0.35, 1200.0) - 100.0
		if at > 24.0 and at < wide - 20.0:
			var tall := 90.0 + fposmod(i * 67.0, 110.0)
			draw_rect(Rect2(at, -tall, 14, tall), Color(0.2, 0.2, 0.2))


func _draw_road(from: float, to: float, top: float, open_left: bool, open_right: bool) -> void:
	var deep := 50.0 if top == 0.0 else 46.0
	draw_rect(Rect2(from, top, to - from, deep), Color(0.3, 0.3, 0.3) if top == 0.0 else Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(from, top, to - from, 5), Color.WHITE)
	draw_rect(Rect2(from, top + deep, to - from, 5), Color.WHITE)
	if open_left:
		draw_rect(Rect2(from, top, 5, deep + 5), Color.WHITE)
	if open_right:
		draw_rect(Rect2(to - 5, top, 5, deep + 5), Color.WHITE)


## Three arrow heads that run forwards.
func _draw_pad(from: float, top: float) -> void:
	for i in 3:
		var at := from + i * 25.0 + fmod(clock * 60.0, 25.0) * 0.4
		draw_primitive(PackedVector2Array([Vector2(at, top + 11), Vector2(at + 20, top + 25), Vector2(at, top + 39)]), PackedColorArray([Ui.ACCENT]), PackedVector2Array())


func _draw_hurdle(at: float, top: float) -> void:
	draw_rect(Rect2(at - 4, top - HURDLE.y - 4, HURDLE.x + 8, HURDLE.y + 48), Color.BLACK)
	draw_rect(Rect2(at, top - HURDLE.y, HURDLE.x, HURDLE.y + 40), Color.WHITE)
	draw_rect(Rect2(at + 6, top - HURDLE.y + 10, HURDLE.x - 12, 8), Color.BLACK)
	draw_rect(Rect2(at + 6, top - HURDLE.y + 28, HURDLE.x - 12, 8), Color.BLACK)


## Hangs from two ropes: run below it, do not jump.
func _draw_block(from: float, to: float) -> void:
	var low := -UNDER
	for rope: float in [from + 14.0, to - 18.0]:
		draw_rect(Rect2(rope, -330, 4, 330 - UNDER - 80), Color(0.6, 0.6, 0.6))
	draw_rect(Rect2(from, low - 84, to - from, 84), Color.WHITE)
	draw_rect(Rect2(from + 5, low - 79, to - from - 10, 74), Color.BLACK)
	var at := from + 16.0
	while at < to - 30.0:
		# Spikes below, so nobody jumps.
		draw_primitive(PackedVector2Array([Vector2(at, low - 5), Vector2(at + 20, low - 5), Vector2(at + 10, low + 12)]), PackedColorArray([Color.WHITE]), PackedVector2Array())
		at += 26.0


## A pole with a chequered flag.
func _draw_gate(at: float) -> void:
	if at < 0.0:
		return
	draw_rect(Rect2(at - 4, -230, 8, 262), Ui.ACCENT)
	for i in 8:
		var cell := Vector2(i % 4, i / 4)
		draw_rect(Rect2(Vector2(at + 4, -230) + cell * 21.0, Vector2(21, 21)), Ui.ACCENT if (i + i / 4) % 2 == 0 else Color.WHITE)


## Four lanes, one a little in front of the other, so all four stay visible.
func _draw_runner(seat: int) -> void:
	if bubble[seat]:
		var here := Vector2(80.0 + seat * 74.0, -270.0 + sin(clock * 2.0 + seat) * 14.0)
		Shapes.ring(self, here, 34.0, 0.1, Color.WHITE)
		Shapes.disc(self, here + Vector2(-14, -16), 5.0, Color.WHITE)
		Seats.mark(self, seat, here, 15.0)
		return
	var foot := Vector2(x[seat] - camera, -y[seat] + 4.0 + seat * 13.0)
	if foot.y > 40.0 and y[seat] < -20.0:
		foot.y = -y[seat] + 6.0
	var middle := foot - Vector2(0, 38)
	if phase == SHOWN and seat == winner:
		middle.y -= absf(sin(clock * 9.0)) * 40.0
	var spin := 0.0
	var ink := Color.WHITE
	if trip[seat] > 0.0:
		spin = trip[seat] / STUMBLE * TAU
	elif boost[seat] > 0.0:
		for i in 3:
			draw_rect(Rect2(middle.x - 62.0 - i * 12.0, middle.y - 14.0 + i * 13.0, 34, 5), Ui.ACCENT if boost_by[seat] >= CLEAR else Color.WHITE)
	# Legs swing while on the ground and stay apart in the air.
	var swing := sin(_step[seat] * 0.07) * 13.0 if stood[seat] < 0.05 else 11.0
	if trip[seat] <= 0.0:
		for leg: float in [swing, -swing]:
			draw_line(middle + Vector2(0, 14), foot + Vector2(leg, 0), Color.BLACK, 13.0)
		for leg: float in [swing, -swing]:
			draw_line(middle + Vector2(0, 14), foot + Vector2(leg, 0), ink, 6.0)
	else:
		middle.y = foot.y - 22.0
	Shapes.disc(self, middle, HEAD + 4.0, Color.BLACK)
	Shapes.disc(self, middle, HEAD, ink)
	Shapes.disc(self, middle, HEAD - 4.0, Color.BLACK)
	Seats.mark(self, seat, middle + Vector2.from_angle(spin) * (5.0 if trip[seat] > 0.0 else 0.0), HEAD * 0.6, ink)
