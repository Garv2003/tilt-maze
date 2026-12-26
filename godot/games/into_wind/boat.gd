extends RefCounted
## A small sailing boat, and somebody who can sail it well. The wind always
## blows down the screen. y runs up the screen here, against the wind.

const FAST := 4.8
const DEAD := 0.61  # radians either side of the wind where the sail only flaps
const TACK := 0.8  # the best way to win ground against the wind
const LONG := 0.55

var at := Vector2.ZERO
var way := 1.0  # radians from straight up, clockwise
var speed := 0.0
var side := 1.0  # which tack the sailor is on


## How well the sail pulls at an angle to the wind, 0..1.
static func filled(angle: float) -> float:
	var off := absf(wrapf(angle, -PI, PI))
	if off < DEAD:
		return 0.0
	if off < 0.95:
		return lerpf(0.62, 0.86, (off - DEAD) / (0.95 - DEAD))
	if off < 1.9:
		return lerpf(0.86, 1.0, clampf((off - 0.95) / 0.6, 0.0, 1.0))
	return lerpf(1.0, 0.72, (off - 1.9) / (PI - 1.9))


func heading() -> Vector2:
	return Vector2(sin(way), cos(way))


func sail(delta: float, steer: float, wind: float) -> void:
	way = wrapf(way + clampf(steer, -1.0, 1.0) * delta * 1.9 * (0.45 + 0.55 * minf(1.0, speed / FAST)), -PI, PI)
	var want := filled(way) * FAST * wind
	# It glides for a while, long enough to turn through the wind.
	speed += (want - speed) * minf(1.0, delta * (1.1 if want > speed else 0.7))
	at += heading() * speed * delta


## Slides off a rock. Returns how fast it hit one, or 0.
func knock(rocks: Array) -> float:
	for rock in rocks:
		var by: Vector2 = at - rock.at
		if by.length() < rock.size + 0.45:
			at = rock.at + by.normalized() * (rock.size + 0.46)
			var hard := speed
			speed = minf(speed, 1.0)
			return hard
	return 0.0


## Steers for a goal: straight there if the wind allows, otherwise zigzag.
func helm(goal: Vector2, rocks: Array, wide := 7.0) -> float:
	var to := goal - at
	var turn := atan2(to.x, to.y)
	var want := turn
	if absf(turn) < TACK:
		if side > 0.0 and (turn < -TACK + 0.06 or at.x > wide):
			side = -1.0
		elif side < 0.0 and (turn > TACK - 0.06 or at.x < -wide):
			side = 1.0
		want = side * TACK
	else:
		side = signf(turn)
	var ahead := Vector2(sin(want), cos(want))
	for rock in rocks:
		var by: Vector2 = rock.at - at
		var along := by.dot(ahead)
		if along > 0.0 and along < 6.0:
			var gap := by.x * ahead.y - by.y * ahead.x
			var room: float = rock.size + 0.95
			if absf(gap) < room:
				# Just past its nearer side, or the other one if that is into the wind.
				var edge := asin(clampf(room / maxf(by.length(), room), 0.0, 1.0))
				var middle := atan2(by.x, by.y)
				var near := middle - edge if gap > 0.0 else middle + edge
				var other := middle + edge if gap > 0.0 else middle - edge
				want = near if absf(wrapf(near, -PI, PI)) > DEAD + 0.1 else other
				break
	return clampf(wrapf(want - way, -PI, PI) * 2.6, -1.0, 1.0)
