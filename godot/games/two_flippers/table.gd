extends RefCounted
## The pinball table: a ball, walls, bumpers and two flippers. No engine physics:
## every step is the same length and short enough that the ball never moves
## further than half its size, so nothing can be passed through.
## The table is 10 wide and 15 tall, and y points down.

const SIZE := Vector2(10.0, 15.0)
const DT := 1.0 / 480
const BALL := 0.29
const PULL := 13.5
const FASTEST := 23.0
const BOUNCE := 0.42  # speed kept off a wall
const LONG := 1.6  # a flipper, from its hinge
const THICK := 0.2  # half its width
const HINGES := [Vector2(2.95, 13.0), Vector2(7.05, 13.0)]
const REST := 0.5  # radians below level
const RAISED := -0.5
const SWING := 24.0  # radians a second, up
const FALL := 11.0
const BUMPERS := [Vector2(3.35, 5.55), Vector2(6.65, 5.55), Vector2(5.0, 7.5)]
const BUMPER := 0.68
const KICK := 10.5  # speed a bumper gives
const SLING := 9.0
const HOLE := Vector2(5.0, 3.75)
const MOUTH := 0.52
const LAMPS := [Vector2(3.4, 2.05), Vector2(5.0, 1.75), Vector2(6.6, 2.05), Vector2(0.0, 9.2), Vector2(10.0, 9.2)]
const LAMP := 0.45  # the ball rolls over the first three
const LANES := [Vector2(0.6, 6.2), Vector2(9.4, 6.2)]  # the narrow ways up the sides

var at := Vector2(5, 3)
var speed := Vector2.ZERO
var angle := PackedFloat32Array([REST, REST])  # both as seen by the left one
var up := [false, false]
var live := false
var pull := PULL  # grows while a ball lasts
var open := false  # the deep hole

## What happened since the last clear: [what, which, where].
var events: Array = []
var slow := 0.0  # how long the ball has hardly moved

static var walls: Array = []  # [from, to, half width, kind, which]: kinds below
static var _near: Array[PackedInt32Array] = []  # square of the table -> walls in reach

enum { WALL, SLINGS, TARGET }


func _init() -> void:
	if walls.is_empty():
		_build()


static func _build() -> void:
	var arch := PackedVector2Array()
	for i in 25:
		var turn := PI + PI * i / 24.0
		arch.append(Vector2(5.0 + cos(turn) * 5.0, 4.8 + sin(turn) * 4.7))
	for i in 24:
		_wall(arch[i], arch[i + 1])
	for side in 2:
		_wall(_flip(Vector2(0, 4.8), side), _flip(Vector2(0, 10.9), side))
		_wall(_flip(Vector2(0, 10.9), side), _flip(Vector2(2.95, 12.8), side))
		# The guide that makes the lane, bent in at the top so the ball gets out.
		_wall(_flip(Vector2(1.2, 5.3), side), _flip(Vector2(1.2, 7.7), side), 0.1)
		_wall(_flip(Vector2(1.55, 9.9), side), _flip(Vector2(1.55, 10.75), side), 0.1)
		_wall(_flip(Vector2(1.55, 10.75), side), _flip(Vector2(2.75, 11.5), side), 0.1)
		_wall(_flip(Vector2(1.55, 9.9), side), _flip(Vector2(2.75, 11.5), side), 0.12, SLINGS, side)
		_wall(_flip(Vector2(0.06, 8.75), side), _flip(Vector2(0.06, 9.65), side), 0.12, TARGET, 3 + side)
	# A post that keeps balls from falling straight down the middle.
	_wall(Vector2(5.0, 9.55), Vector2(5.0, 9.6), 0.3)
	# Posts between the three lamps at the top.
	for x in [2.55, 4.2, 5.8, 7.45]:
		var y := 2.35 if x < 3.0 or x > 7.0 else 1.95
		_wall(Vector2(x, y - 0.35), Vector2(x, y + 0.35), 0.1)
	for y in 17:
		for x in 11:
			var found := PackedInt32Array()
			var middle := Vector2(x, y) + Vector2(0.5, 0.5)
			for i in walls.size():
				var near := Geometry2D.get_closest_point_to_segment(middle, walls[i][0], walls[i][1])
				if near.distance_to(middle) < walls[i][2] + BALL + 0.75:
					found.append(i)
			_near.append(found)


static func _flip(place: Vector2, side: int) -> Vector2:
	return place if side == 0 else Vector2(SIZE.x - place.x, place.y)


static func _wall(from: Vector2, to: Vector2, half := 0.0, kind := WALL, which := 0) -> void:
	walls.append([from, to, half, kind, which])


func copy() -> RefCounted:
	var twin: RefCounted = get_script().new()
	twin.at = at
	twin.speed = speed
	twin.angle = angle.duplicate()
	twin.up = up.duplicate()
	twin.live = live
	twin.pull = pull
	twin.open = open
	return twin


func serve(place: Vector2, way: Vector2) -> void:
	at = place
	speed = way
	live = true
	slow = 0.0


## The far end of a flipper.
func tip(side: int) -> Vector2:
	return HINGES[side] + _flip_way(Vector2.from_angle(angle[side]), side) * LONG


static func _flip_way(way: Vector2, side: int) -> Vector2:
	return way if side == 0 else Vector2(-way.x, way.y)


## One small step of flippers and ball.
func step() -> void:
	var turning := [0.0, 0.0]
	for side in 2:
		var to: float = RAISED if up[side] else REST
		var before := angle[side]
		if before != to:
			angle[side] = move_toward(before, to, (SWING if up[side] else FALL) * DT)
			turning[side] = (angle[side] - before) / DT
	if not live:
		return
	speed.y += pull * DT
	speed = speed.limit_length(FASTEST)
	at += speed * DT
	if at.y > SIZE.y + 0.5:
		live = false
		events.append(["lost", 0, at])
		return
	for i in _near[clampi(int(at.y), 0, 16) * 11 + clampi(int(at.x), 0, 10)]:
		_hit_wall(walls[i])
	for i in 3:
		var by: Vector2 = at - BUMPERS[i]
		if by.length_squared() < (BUMPER + BALL) * (BUMPER + BALL):
			var normal := by.normalized() if by != Vector2.ZERO else Vector2.UP
			at = BUMPERS[i] + normal * (BUMPER + BALL)
			speed -= normal * speed.dot(normal)
			speed += normal * KICK
			events.append(["bumper", i, at])
	if at.y > 11.3:
		for side in 2:
			_hit_flipper(side, turning[side])
	for i in 3:
		if at.distance_squared_to(LAMPS[i]) < LAMP * LAMP:
			events.append(["over", i, at])
	for side in 2:
		if absf(at.x - LANES[side].x) < 0.6 and absf(at.y - LANES[side].y) < 0.06 and speed.y < 0.0:
			events.append(["lane", side, at])
	if open and at.distance_squared_to(HOLE) < MOUTH * MOUTH * 0.55:
		events.append(["hole", 0, HOLE])
		live = false
	slow = slow + DT if speed.length_squared() < 0.5 else maxf(0.0, slow - DT * 4.0)


func _hit_wall(wall: Array) -> void:
	var near := Geometry2D.get_closest_point_to_segment(at, wall[0], wall[1])
	var by := at - near
	var least: float = wall[2] + BALL
	var gap := by.length()
	if gap >= least:
		return
	var normal := by / gap if gap > 1e-5 else (Vector2(5, 7) - at).normalized()
	at = near + normal * least
	var into := speed.dot(normal)
	if into >= 0.0:
		return
	if wall[3] == SLINGS and into < -1.5:
		speed += normal * (SLING - into)
		events.append(["sling", wall[4], at])
		return
	speed -= normal * into * (1.0 + (BOUNCE if into < -0.6 else 0.0))
	if wall[3] == TARGET and into < -0.8:
		events.append(["over", wall[4], at])
	elif into < -5.0:
		events.append(["wall", 0, at])


## A moving flipper passes its own speed on, more so near the tip.
func _hit_flipper(side: int, turning: float) -> void:
	var hinge: Vector2 = HINGES[side]
	var near := Geometry2D.get_closest_point_to_segment(at, hinge, tip(side))
	var by := at - near
	var least := THICK + BALL
	var gap := by.length()
	if gap >= least or gap < 1e-5:
		return
	var normal := by / gap
	at = near + normal * least
	var arm := near - hinge
	var own := Vector2(-arm.y, arm.x) * (turning if side == 0 else -turning)
	var into := (speed - own).dot(normal)
	if into >= 0.0:
		return
	speed -= normal * into * (1.0 + (0.3 if into < -1.0 else 0.0))
	if turning < 0.0 and into < -4.0:
		events.append(["flip", side, at])
