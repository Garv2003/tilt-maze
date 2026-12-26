extends RefCounted
## Balls falling and pressing in a jar. Every step is the same length, so the
## same drops always end the same. Sizes are in units of a tenth of the width.
##
## Each step moves the balls, pushes apart those that overlap, and takes the
## speed from what really moved. That keeps a full jar calm.

const WIDE := 10.0
const TALL := 12.0
const DT := 1.0 / 120
const PULL := 30.0
const FASTEST := 22.0
const TURNS := 3  # how often overlaps are pushed apart in one step
const REACH := 0.3  # neighbours this near are looked at until the next search
const GRIP := 0.12  # share of the sliding along each other that is lost
const GROW := 4.0  # a joined ball swells this much in a second
const WAIT := 0.1  # before a new ball may join again, so a chain can be followed
const REST := 0.12  # slower than this counts as lying still
const MOST := 45
const TOP := 11  # 2 to the power of this is the largest ball
const RADIUS := [0.0, 0.46, 0.60, 0.77, 0.96, 1.18, 1.42, 1.68, 1.96, 2.26, 2.58, 2.9]

var at := PackedVector2Array()
var speed := PackedVector2Array()
var radius := PackedFloat32Array()  # now; a new ball is still growing
var power := PackedInt32Array()  # the number is 2 to the power of this
var age := PackedFloat32Array()
var joined: Array = []  # [place, power] of each join since the last clear
var knock := 0.0  # hardest landing since then
var still := 0.0  # how long nothing has moved

var _pairs := PackedInt32Array()
var _was := PackedVector2Array()
var _touch := PackedInt32Array()


func count() -> int:
	return at.size()


func add(place: Vector2, which: int) -> void:
	at.append(place)
	speed.append(Vector2.ZERO)
	radius.append(RADIUS[which])
	power.append(which)
	age.append(0.0)
	still = 0.0


func copy() -> RefCounted:
	var twin: RefCounted = get_script().new()
	for key in ["at", "speed", "radius", "power", "age"]:
		twin.set(key, get(key).duplicate())
	return twin


func remove(ball: int) -> void:
	at.remove_at(ball)
	speed.remove_at(ball)
	radius.remove_at(ball)
	power.remove_at(ball)
	age.remove_at(ball)
	still = 0.0


## `steps` small steps. The neighbours are searched once for all of them.
func run(steps: int) -> void:
	if still > 0.5 or at.is_empty():
		return
	_search()
	for i in steps:
		if _step():
			_search()


func _search() -> void:
	_pairs.clear()
	var size := at.size()
	for i in size:
		var here := at[i]
		var near := radius[i] + REACH
		for j in range(i + 1, size):
			if here.distance_squared_to(at[j]) < (near + radius[j]) * (near + radius[j]):
				_pairs.append(i)
				_pairs.append(j)


## True when two balls joined, as the list of neighbours is then out of date.
func _step() -> bool:
	var size := at.size()
	_was = at.duplicate()
	for i in size:
		age[i] += DT
		var full: float = RADIUS[power[i]]
		if radius[i] < full:
			radius[i] = minf(radius[i] + GROW * DT, full)
		var way := speed[i]
		way.y += PULL * DT
		at[i] += way * DT
	var one := -1
	var two := -1
	_touch.clear()
	for turn in TURNS:
		for k in range(0, _pairs.size(), 2):
			var i := _pairs[k]
			var j := _pairs[k + 1]
			var a := at[i]
			var by := at[j] - a
			var ri := radius[i]
			var rj := radius[j]
			var gap := by.length_squared()
			if gap >= (ri + rj) * (ri + rj):
				continue
			if gap < 1e-8:
				by = Vector2(0.01, 0.0)
				gap = 1e-4
			if turn == 0:
				if power[i] == power[j] and one < 0 and age[i] > WAIT and age[j] > WAIT:
					one = i
					two = j
				_touch.append(k)
			gap = sqrt(gap)
			var push := by * ((ri + rj - gap) / gap / (ri * ri + rj * rj))
			at[i] = a - push * rj * rj
			at[j] += push * ri * ri
		for i in size:
			var r := radius[i]
			var a := at[i]
			if a.x < r or a.x > WIDE - r or a.y > TALL - r:
				at[i] = Vector2(clampf(a.x, r, WIDE - r), minf(a.y, TALL - r))
	var fastest := 0.0
	for i in size:
		var way := (at[i] - _was[i]) / DT
		var quick := way.length_squared()
		if quick < REST * REST:
			at[i] = _was[i]
			speed[i] = Vector2.ZERO
			continue
		fastest = maxf(fastest, quick)
		knock = maxf(knock, speed[i].y - way.y)
		speed[i] = way.limit_length(FASTEST) if quick > FASTEST * FASTEST else way
	for k in _touch:
		var i := _pairs[k]
		var j := _pairs[k + 1]
		var between := speed[j] - speed[i]
		if between == Vector2.ZERO:
			continue
		var side := (at[j] - at[i]).normalized().orthogonal()
		var slide := side * between.dot(side) * GRIP * 0.5
		speed[i] += slide
		speed[j] -= slide
	still = still + DT if fastest == 0.0 else 0.0
	if one >= 0:
		_join(one, two)
		return true
	return false


## The two largest balls vanish together instead of growing on.
func _join(i: int, j: int) -> void:
	var middle := (at[i] + at[j]) / 2.0
	joined.append([middle, power[i] + 1])
	if power[i] >= TOP:
		remove(j)
		remove(i)
		return
	at[i] = middle
	speed[i] = (speed[i] + speed[j]) / 2.0
	power[i] += 1
	age[i] = 0.0
	remove(j)


## The highest top edge of a ball that has come to rest.
func height() -> float:
	var top := TALL
	for i in at.size():
		if age[i] > 0.9 and speed[i].length_squared() < 4.0:
			top = minf(top, at[i].y - radius[i])
	return top


## Where a ball let go at this place first touches something: its height.
func landing(x: float, wide: float) -> Array:
	var best := TALL - wide
	var met := -1
	for i in at.size():
		var by := absf(at[i].x - x)
		var least := radius[i] + wide
		if by < least:
			var y := at[i].y - sqrt(least * least - by * by)
			if y < best:
				best = y
				met = i
	return [best, met]
