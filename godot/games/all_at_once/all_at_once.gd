extends Node2D
## All at Once: everybody has two pieces on a floor that crumbles at the edge.
## Press to stop your arrow, hold to make it longer, let go to lock it. When all
## are ready, every piece slides at the same moment. Last one on the floor wins.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Seats := preload("res://shared/seats.gd")
const Shapes := preload("res://shared/shapes.gd")
const Discs := preload("res://shared/discs.gd")
const Thumb := preload("res://shared/thumb.gd")

# Lengths: 1 is the radius of the whole floor.
const GOAL := 2
const FLOORS: Array[float] = [1.0, 0.92, 0.82, 0.7, 0.57, 0.44, 0.31, 0.2, 0.1]
const WIDE := 0.105
const FAR := 1.05  # how far the strongest push slides
const THROW := 2.0  # and a ball thrown from a corner
const DRAG := 2.3
const TURN := 2.2  # radians a second
const GROW := 0.95  # seconds until an arrow is at its longest
const SHORT := 0.08
const AIM_TIME := 9.0
const HOLE := 0.2
const REST := 2.2
const MIDDLE := Vector2(10, 10)  # of the board of discs

enum { AIM, SLIDE, CRUMBLE, SHOWN, LOBBY }
enum { TURNING, GROWING, LOCKED }
enum { PLAIN, BALL, RING }  # kinds of floor

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var clock := 0.0
var round_ := 0
var turn := 0
var kind := PLAIN
var board := Discs.new()
var owner_of: Array[int] = []  # of each disc; -1 is the big ball
var thrown: Array[bool] = []  # by somebody already out
var stage: Array[int] = [TURNING, TURNING, TURNING, TURNING]
var look := PackedFloat32Array([0, 0, 0, 0])
var power := PackedFloat32Array([0, 0, 0, 0])
var grown := PackedFloat32Array([0, 0, 0, 0])
var alive: Array[bool] = [true, true, true, true]
var winner := -1
var facts := {"turns": 0, "rounds": 0, "falls": 0}

var hud := Hud.new()
var seats := Seats.new()
var thumbs: Array = [Thumb.new(), Thumb.new(), Thumb.new(), Thumb.new()]

var _left := 0.0  # of a step of the discs
var _plan := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])  # angle, power
var _planned: Array[bool] = [false, false, false, false]
var _wait := PackedFloat32Array([0, 0, 0, 0])
var _busy := false
var _rough := 1.5  # how badly a computer judges a push
var _falls: Array[Dictionary] = []  # {at, left, seat}
var _ground := Node2D.new()
var _seconds := 0
var _last := 0  # who fell last


func _ready() -> void:
	hud.setup(self, "all_at_once", "ALL AT ONCE", "")
	Shapes.prepare(self)
	_ground.show_behind_parent = true
	Shapes.prepare(_ground)
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	get_viewport().size_changed.connect(_ground.queue_redraw)
	seats.setup(hud)
	seats.started.connect(_begin)
	seats.pressed.connect(_press)
	seats.released.connect(_release)
	restart()


func restart() -> void:
	phase = LOBBY
	_falls.clear()
	seats.lobby()
	_ground.queue_redraw()


static func side(seat: int) -> Vector2:
	return [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)][seat] * sqrt(0.5)


func _begin() -> void:
	round_ = 0
	facts = {"turns": 0, "rounds": 0, "falls": 0}
	var skill := seats.skill()
	_rough = lerpf(9.0, 1.0, skill)
	for seat in Seats.COUNT:
		thumbs[seat].computer(skill)
	hud.message.text = "First to %d" % GOAL
	_new_round()
	hud.show_hint("Hold to push. Let go to lock it", 12.0)


func _new_round() -> void:
	round_ += 1
	facts.rounds += 1
	turn = 0
	winner = -1
	# The first floor is plain, then each kind comes before one comes again.
	kind = [PLAIN, BALL, RING][(round_ - 1) % 3]
	board = Discs.new()
	board.size = MIDDLE * 2.0
	board.drag = DRAG
	board.lively = 0.9
	owner_of.clear()
	thrown.clear()
	# Which seat's discs are counted first changes, so none has an advantage.
	var first := rng.randi_range(0, 3)
	for i in Seats.COUNT:
		var seat := (first + i) % Seats.COUNT
		for part: float in [-0.36, 0.36]:
			_add(seat, side(seat).rotated(part) * 0.66, WIDE, 1.0)
	if kind == BALL:
		_add(-1, Vector2.ZERO, 0.19, 2.5)
	for seat in Seats.COUNT:
		alive[seat] = true
		seats.out[seat] = false
		seats.light(seat, false)
		seats.badge(seat, "")
	seats.queue_redraw()
	if kind == RING:
		hud.show_hint("Mind the hole!", 4.0)
	elif kind == BALL:
		hud.show_hint("A big ball rolls along", 4.0)
	_aim()


func _add(seat: int, at: Vector2, wide: float, heavy: float, flies := false) -> int:
	owner_of.append(seat)
	thrown.append(flies)
	return board.add(at + MIDDLE, wide, heavy)


func at(disc: int) -> Vector2:
	return board.at[disc] - MIDDLE


func floor_now() -> float:
	return FLOORS[mini(turn, FLOORS.size() - 1)]


## What is left of it after this turn.
func floor_next() -> float:
	return FLOORS[mini(turn + 1, FLOORS.size() - 1)]


func _aim() -> void:
	phase = AIM
	clock = 0.0
	_seconds = 3
	var turned := rng.randf() * TAU
	for seat in Seats.COUNT:
		stage[seat] = TURNING
		grown[seat] = 0.0
		power[seat] = 0.0
		look[seat] = side(seat).angle() + turned if alive[seat] else (-side(seat)).angle()
		_planned[seat] = false
		_wait[seat] = thumbs[seat].late + rng.randf_range(0.1, 0.8)
	_ground.queue_redraw()


func _press(seat: int) -> void:
	if phase == AIM and stage[seat] == TURNING:
		stage[seat] = GROWING
		grown[seat] = 0.0
		power[seat] = SHORT
		hud.play("tap", 0.8 + seat * 0.1)


func _release(seat: int) -> void:
	if phase != AIM or stage[seat] != GROWING:
		return
	if get_tree().paused:
		stage[seat] = TURNING  # a pause must not lock anything
		return
	_lock(seat)


func _lock(seat: int) -> void:
	stage[seat] = LOCKED
	seats.badge(seat, "OK")
	hud.play("good" if seats.human[seat] else "tick", 0.9 + seat * 0.1)


## A long hold swings between short and long.
static func strength(held: float) -> float:
	return lerpf(SHORT, 1.0, pingpong(held / GROW, 1.0))


func advance(delta: float) -> void:
	for i in range(_falls.size() - 1, -1, -1):
		_falls[i].left -= delta
		if _falls[i].left <= 0.0:
			_falls.remove_at(i)
	if phase == LOBBY:
		return
	clock += delta
	match phase:
		AIM:
			_aiming(delta)
		SLIDE:
			_sliding(delta)
		CRUMBLE:
			if clock >= 0.75:
				_turn_over()
		SHOWN:
			if clock >= REST:
				if seats.points.max() >= GOAL:
					phase = LOBBY
					seats.finish()
				else:
					_new_round()


func _aiming(delta: float) -> void:
	_busy = false
	for seat in Seats.COUNT:
		if not seats.human[seat]:
			seats.act(seat, wish(seat, delta))
		match stage[seat]:
			TURNING:
				if alive[seat]:
					look[seat] = wrapf(look[seat] + TURN * delta, -PI, PI)
				else:
					look[seat] = swing(seat, clock)
			GROWING:
				grown[seat] += delta
				power[seat] = strength(grown[seat])
	var left := ceili(AIM_TIME - clock)
	if left <= _seconds and left > 0:
		_seconds = left - 1
		hud.show_hint("%d" % left, 1.0)
		hud.play("tick", 1.4)
	if clock >= AIM_TIME:
		for seat in Seats.COUNT:
			if stage[seat] != LOCKED:
				power[seat] = maxf(power[seat], SHORT)
				_lock(seat)
	if stage.count(LOCKED) == Seats.COUNT:
		_launch()


## From a corner the arrow swings to and fro across the floor.
static func swing(seat: int, when: float) -> float:
	return (-side(seat)).angle() + sin(when * 1.9 + seat) * 0.6


func _launch() -> void:
	phase = SLIDE
	clock = 0.0
	_left = 0.0
	facts.turns += 1
	for seat in Seats.COUNT:
		seats.badge(seat, "")
		var way := Vector2.from_angle(look[seat])
		if alive[seat]:
			for disc in owner_of.size():
				if owner_of[disc] == seat and not thrown[disc] and board.in_play(disc):
					board.velocity[disc] = way * sqrt(2.0 * DRAG * power[seat] * FAR)
		else:
			var disc := _add(seat, side(seat) * 1.2, WIDE * 0.8, 1.5, true)
			board.velocity[disc] = way * sqrt(2.0 * DRAG * power[seat] * THROW)
	hud.play("whoosh", 0.9)


func _sliding(delta: float) -> void:
	_left += delta
	var moving := true
	while _left >= Discs.DT and moving:
		_left -= Discs.DT
		moving = board.step()
		if board.knock > 0.25:
			hud.play("hit", clampf(1.5 - board.knock * 0.25, 0.8, 1.5))
			if board.knock > 1.3:
				hud.shake(6)
				hud.buzz(15)
		board.clear()
		_drop(floor_now())
	if not moving or clock > 3.0:
		_crumble()


## Takes away whatever is over the edge, the furthest out first.
func _drop(edge: float) -> void:
	var over: Array[int] = []
	for disc in owner_of.size():
		if not board.in_play(disc):
			continue
		var far := at(disc).length()
		if thrown[disc]:
			if far > 1.5:
				board.take(disc)
			continue
		if far > edge + 0.015 or kind == RING and far < HOLE:
			over.append(disc)
	if over.size() > 1:
		over.sort_custom(func(a: int, b: int) -> bool: return at(a).length() > at(b).length())
	for disc in over:
		_fall(disc)


func _fall(disc: int) -> void:
	facts.falls += 1
	if owner_of[disc] >= 0:
		_last = owner_of[disc]
	_falls.append({"at": at(disc), "left": 0.6, "seat": owner_of[disc], "way": board.velocity[disc]})
	hud.play("bad", 1.1 + rng.randf() * 0.2)
	hud.burst(place(at(disc)), Color.WHITE, 10)
	board.take(disc)


func _crumble() -> void:
	phase = CRUMBLE
	clock = 0.0
	for disc in owner_of.size():
		board.velocity[disc] = Vector2.ZERO
		if thrown[disc] and board.in_play(disc):
			_falls.append({"at": at(disc), "left": 0.6, "seat": owner_of[disc], "way": Vector2.ZERO})
			board.take(disc)
	turn += 1
	_drop(floor_now())
	hud.play("tap", 0.5)
	hud.shake(4)
	_ground.queue_redraw()


func _turn_over() -> void:
	# Balls that were thrown are gone; forget them.
	for disc in range(owner_of.size() - 1, -1, -1):
		if thrown[disc]:
			for list: Variant in [owner_of, thrown]:
				list.remove_at(disc)
			board.at.remove_at(disc)
			board.velocity.remove_at(disc)
			board.radius.remove_at(disc)
			board.mass.remove_at(disc)
	for seat in Seats.COUNT:
		if alive[seat] and pieces(seat) == 0:
			alive[seat] = false
			seats.out[seat] = true
			seats.queue_redraw()
			if seats.human[seat] and alive.count(true) > 1:
				hud.show_hint("Out? Throw balls at the others!", 4.0)
	var left := alive.count(true)
	if left > 1:
		_aim()
		return
	phase = SHOWN
	clock = 0.0
	winner = alive.find(true)
	if winner < 0:
		winner = _last
		hud.show_hint("All gone! %s fell last and wins" % Seats.NAMES[winner], REST)
	seats.out[winner] = false
	seats.score(winner, 1)
	seats.light(winner)
	hud.play("great")
	hud.burst(seats.corner(winner), Ui.ACCENT, 20)
	for disc in owner_of.size():
		if owner_of[disc] == winner and board.in_play(disc):
			hud.burst(place(at(disc)), Ui.ACCENT, 26)


func pieces(seat: int) -> int:
	var many := 0
	for disc in owner_of.size():
		many += int(owner_of[disc] == seat and not thrown[disc] and board.in_play(disc))
	return many


# --- The computer -----------------------------------------------------------

## Should this seat hold its button now?
func wish(seat: int, delta: float) -> bool:
	if phase != AIM or stage[seat] == LOCKED:
		return false
	var thumb: Thumb = thumbs[seat]
	if not _planned[seat]:
		if not _busy:
			_busy = true
			_planned[seat] = true
			_plan[seat] = _think(seat)
			_plan[seat].x += thumb.miss(rng) * TURN
			_plan[seat].y = clampf(_plan[seat].y + thumb.miss(rng) / GROW, SHORT, 1.0)
		return false
	if stage[seat] == GROWING:
		return grown[seat] < GROW and power[seat] < _plan[seat].y
	_wait[seat] -= delta
	return _wait[seat] <= 0.0 and absf(angle_difference(look[seat], _plan[seat].x)) < 0.05


## Looks at pushes in many directions as if the others stayed where they are.
func _think(seat: int) -> Vector2:
	var blind: bool = thumbs[seat].slips(rng)
	var best := -INF
	var pick := Vector2.ZERO
	var turned := rng.randf() * TAU
	for i in 18:
		var angle := turned + i * TAU / 18.0
		if not alive[seat]:
			angle = (-side(seat)).angle() + lerpf(-0.55, 0.55, i / 17.0)
		var way := Vector2.from_angle(angle)
		for much: float in [0.12, 0.35, 0.6, 0.95]:
			var worth := rng.randf_range(0.0, 1.5 if seats.human[seat] else _rough)
			if not blind:
				worth += _worth(seat, way, much)
			if worth > best:
				best = worth
				pick = Vector2(wrapf(angle, -PI, PI), much)
	return pick


func _worth(seat: int, way: Vector2, much: float) -> float:
	var worth := 0.0
	var edge := floor_next()
	if not alive[seat]:
		return _push(seat, -1, side(seat) * 1.2, way, much * THROW, edge)
	for disc in owner_of.size():
		if owner_of[disc] == seat and board.in_play(disc):
			worth += _push(seat, disc, at(disc), way, much * FAR, edge)
	return worth


## What one sliding disc does: whom it meets first and where both end.
func _push(seat: int, mover: int, from: Vector2, way: Vector2, far: float, edge: float) -> float:
	var met := -1
	var first := far
	for other in owner_of.size():
		if other == mover or not board.in_play(other) or owner_of[other] == seat and mover >= 0:
			continue  # the own pieces move along
		var gap := at(other) - from
		var along := gap.dot(way)
		var least := WIDE + board.radius[other]
		var beside := gap.length_squared() - along * along
		if along > 0.0 and beside < least * least:
			var touch := along - sqrt(least * least - beside)
			if touch < first:
				first = maxf(touch, 0.0)
				met = other
	var worth := 0.0
	var stop := from + way * first
	if met >= 0:
		var normal := (at(met) - stop).normalized()
		var share := normal.dot(way)
		var end := at(met) + normal * (far - first) * share * share
		var gone := end.length() > edge or kind == RING and _crosses_hole(at(met), end)
		if owner_of[met] == seat:
			worth -= 5.0 if gone else 0.0
		elif owner_of[met] >= 0:
			worth += 6.0 if gone else 0.6
		stop += (way - normal * share) * (far - first) * (1.0 - share * share)
	if mover >= 0:
		if stop.length() > edge - 0.03 or kind == RING and _crosses_hole(from, stop):
			worth -= 9.0
		worth -= stop.length() / edge * 1.2
	return worth


static func _crosses_hole(from: Vector2, to: Vector2) -> bool:
	return Geometry2D.get_closest_point_to_segment(Vector2.ZERO, from, to).length() < HOLE + 0.02


# --- Drawing ----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unit() -> float:
	var here := seats.field().size
	return minf(here.x, here.y) / 2.0 - 6.0


func place(spot: Vector2) -> Vector2:
	return seats.field().get_center() + spot * _unit()


## The floor, drawn again only when it changes.
func _draw_ground() -> void:
	if phase == LOBBY:
		return
	var unit := _unit()
	var middle := place(Vector2.ZERO)
	var edge := floor_now() * unit
	_ground.draw_circle(middle, edge, Color.WHITE, true, -1.0, true)
	_ground.draw_circle(middle, edge - 5.0, Color(0.17, 0.17, 0.17), true, -1.0, true)
	var next := floor_next()
	if phase == AIM or phase == SLIDE:
		# What will break off after this turn has cracks in it.
		for i in 40:
			var way := Vector2.from_angle((i + 0.5) * TAU / 40.0)
			Shapes.disc(_ground, middle + way * next * unit, 4.0, Color(0.75, 0.75, 0.75))
			if i % 2 == 0:
				var bend := way.rotated(0.05)
				_ground.draw_line(middle + way * next * unit, middle + bend * edge, Color(0.5, 0.5, 0.5), 3.0)
	if kind == RING:
		_ground.draw_circle(middle, HOLE * unit + 5.0, Color.WHITE, true, -1.0, true)
		_ground.draw_circle(middle, HOLE * unit, Color.BLACK, true, -1.0, true)


func _draw() -> void:
	if phase == LOBBY:
		return
	var unit := _unit()
	if phase == CRUMBLE:
		_draw_crumbs(unit)
	for fall in _falls:
		var part: float = 1.0 - fall.left / 0.6
		var here := place(fall.at + fall.way * 0.16 * part)
		_draw_piece(here, WIDE * unit * (1.0 - part), fall.seat)
	if phase == AIM:
		for seat in Seats.COUNT:
			if stage[seat] != LOCKED:
				_draw_arrows(seat, unit)
	for disc in owner_of.size():
		if board.in_play(disc):
			var hop := 0.0
			if phase == SHOWN:
				hop = absf(sin(clock * 8.0 + disc)) * 0.09
			_draw_piece(place(at(disc) - Vector2(0, hop)), board.radius[disc] * unit, owner_of[disc])
	if phase == AIM:
		for seat in Seats.COUNT:
			if not alive[seat]:
				_draw_piece(place(side(seat) * 1.2), WIDE * 0.8 * unit, seat)


func _draw_piece(here: Vector2, size: float, seat: int) -> void:
	if size < 3.0:
		return
	Shapes.disc(self, here, size + 4.0, Color.BLACK)
	Shapes.disc(self, here, size, Color.WHITE)
	if seat < 0:
		Shapes.disc(self, here, size * 0.8, Ui.DIM)
		return
	Shapes.disc(self, here, size * 0.86, Color.BLACK)
	Seats.mark(self, seat, here, size * 0.58)


## As long as the way the piece will slide if nothing stops it.
func _draw_arrows(seat: int, unit: float) -> void:
	var way := Vector2.from_angle(look[seat])
	var growing := stage[seat] == GROWING
	var tone := Ui.ACCENT if growing else Color.WHITE
	if not alive[seat]:
		_draw_arrow(place(side(seat) * 1.2), way, unit * (power[seat] * THROW if growing else 0.32), tone)
		return
	for disc in owner_of.size():
		if owner_of[disc] == seat and board.in_play(disc):
			_draw_arrow(place(at(disc)), way, unit * maxf(WIDE + 0.09, power[seat] * FAR if growing else 0.27), tone)


func _draw_arrow(from: Vector2, way: Vector2, long: float, tone: Color) -> void:
	var tip := from + way * long
	var root := tip - way * 24.0
	var wing := way.orthogonal() * 15.0
	draw_line(from, root, Color.BLACK, 17.0)
	draw_line(from, root, tone, 8.0)
	draw_primitive(PackedVector2Array([tip + way * 8.0, root + wing * 1.5 - way * 4.0, root - wing * 1.5 - way * 4.0]), PackedColorArray([Color.BLACK]), PackedVector2Array())
	draw_primitive(PackedVector2Array([tip, root + wing, root - wing]), PackedColorArray([tone]), PackedVector2Array())


## The old edge breaks into pieces that fall away.
func _draw_crumbs(unit: float) -> void:
	var part := clock / 0.75
	var was := FLOORS[mini(turn - 1, FLOORS.size() - 1)]
	var middle := (was + floor_now()) / 2.0
	var tall := (was - floor_now()) * unit * (1.0 - part)
	var wide := middle * TAU / 26.0 * unit * (1.0 - part) * 0.44
	for i in 26:
		var way := Vector2.from_angle((i + 0.5) * TAU / 26.0)
		var here := place(way * middle) + Vector2(0, part * part * 40.0) + way * part * 16.0
		draw_line(here - way * tall * 0.5, here + way * tall * 0.5, Color.WHITE, wide * 2.0)
