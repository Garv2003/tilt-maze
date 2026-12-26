extends RefCounted
## Round pieces sliding on a flat board with a rim and pockets. No engine
## physics: every step is the same length, so the same shot always ends the same.
## Set the board up, add() discs, give one a velocity, then call step() until it
## returns false. copy() gives a second board to try shots on.

const DT := 1.0 / 120
const AWAY := Vector2(-99, -99)  # where a pocketed disc is kept

var size := Vector2(10, 10)
var pockets := PackedVector2Array()
var mouth := 0.42  # a disc whose middle is this near a pocket falls in
var drag := 6.0  # speed lost a second
var cushion := 0.72  # speed kept off the rim
var lively := 0.9  # speed kept when two discs meet

var at := PackedVector2Array()
var velocity := PackedVector2Array()
var radius := PackedFloat32Array()
var mass := PackedFloat32Array()

## What happened since the last clear(): discs that fell, in order, the first
## disc touched by disc 0, and the hardest knocks.
var dropped := PackedInt32Array()
var fell_at := Vector2.ZERO
var first := -1
var knock := 0.0
var thud := 0.0


func add(spot: Vector2, wide: float, heavy := 1.0) -> int:
	at.append(spot)
	velocity.append(Vector2.ZERO)
	radius.append(wide)
	mass.append(heavy)
	return at.size() - 1


func copy() -> RefCounted:
	var twin: RefCounted = get_script().new()
	for key in ["size", "mouth", "drag", "cushion", "lively", "first"]:
		twin.set(key, get(key))
	for key in ["pockets", "at", "velocity", "radius", "mass", "dropped"]:
		twin.set(key, get(key).duplicate())
	return twin


func clear() -> void:
	dropped.clear()
	first = -1
	knock = 0.0
	thud = 0.0


func in_play(disc: int) -> bool:
	return at[disc].x > -50.0


func take(disc: int) -> void:
	at[disc] = AWAY
	velocity[disc] = Vector2.ZERO


func place(disc: int, spot: Vector2) -> void:
	at[disc] = spot
	velocity[disc] = Vector2.ZERO


## Room for a disc of this size, not counting the disc `but`.
func is_free(spot: Vector2, wide: float, but := -1) -> bool:
	for i in at.size():
		var least := wide + radius[i]
		if i != but and at[i].distance_squared_to(spot) < least * least:
			return false
	return true


## One small step of everything. False once all is still.
func step() -> bool:
	var moving := false
	for i in at.size():
		var way := velocity[i]
		if way == Vector2.ZERO:
			continue
		var speed := way.length()
		if speed <= drag * DT:
			velocity[i] = Vector2.ZERO
			continue
		moving = true
		way *= (speed - drag * DT) / speed
		var to := at[i] + way * DT
		var fell := false
		for pocket in pockets:
			if to.distance_squared_to(pocket) < mouth * mouth:
				dropped.append(i)
				fell_at = pocket
				take(i)
				fell = true
				break
		if fell:
			continue
		var wide := radius[i]
		if to.x < wide or to.x > size.x - wide:
			way.x = absf(way.x) * cushion * (1.0 if to.x < wide else -1.0)
			to.x = clampf(to.x, wide, size.x - wide)
			thud = maxf(thud, speed)
		if to.y < wide or to.y > size.y - wide:
			way.y = absf(way.y) * cushion * (1.0 if to.y < wide else -1.0)
			to.y = clampf(to.y, wide, size.y - wide)
			thud = maxf(thud, speed)
		at[i] = to
		velocity[i] = way
	if not moving:
		return false
	for i in at.size():
		if at[i].x < -50.0:
			continue
		var still := velocity[i] == Vector2.ZERO
		for j in range(i + 1, at.size()):
			if still and velocity[j] == Vector2.ZERO:
				continue
			var by := at[j] - at[i]
			var least := radius[i] + radius[j]
			var gap := by.length_squared()
			if gap >= least * least or gap < 1e-9:
				continue
			_meet(i, j, by / sqrt(gap), least - sqrt(gap))
			still = velocity[i] == Vector2.ZERO
	return true


func _meet(i: int, j: int, normal: Vector2, over: float) -> void:
	var share := mass[j] / (mass[i] + mass[j])
	at[i] -= normal * over * share
	at[j] += normal * over * (1.0 - share)
	var closing := (velocity[i] - velocity[j]).dot(normal)
	if closing <= 0.0:
		return
	velocity[i] -= normal * closing * (1.0 + lively) * share
	velocity[j] += normal * closing * (1.0 + lively) * (1.0 - share)
	knock = maxf(knock, closing)
	if i == 0 and first == -1:
		first = j


## How far disc `mover` slides from `from` along `way` before it touches
## something: [distance, disc or -1 for the rim].
func reach(mover: int, from: Vector2, way: Vector2) -> Array:
	var wide := radius[mover]
	var best := 1e9
	var met := -1
	if absf(way.x) > 1e-6:
		best = minf(best, ((size.x - wide if way.x > 0.0 else wide) - from.x) / way.x)
	if absf(way.y) > 1e-6:
		best = minf(best, ((size.y - wide if way.y > 0.0 else wide) - from.y) / way.y)
	for i in at.size():
		if i == mover:
			continue
		var by := at[i] - from
		var along := by.dot(way)
		var least := wide + radius[i]
		var side := by.length_squared() - along * along
		if along > 0.0 and side < least * least:
			var far := along - sqrt(least * least - side)
			if far < best:
				best = maxf(far, 0.0)
				met = i
	return [maxf(best, 0.0), met]


## Nothing but `but` and `mover` within `wide` of the middle line.
func is_clear(from: Vector2, to: Vector2, wide: float, but: int, mover := 0) -> bool:
	for i in at.size():
		if i == but or i == mover or at[i].x < -50.0:
			continue
		var least := wide + radius[i]
		if Geometry2D.get_closest_point_to_segment(at[i], from, to).distance_squared_to(at[i]) < least * least:
			return false
	return true
