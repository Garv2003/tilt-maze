extends RefCounted
## A small truck and its trailer, seen from above. The hitch sits on the back
## axle of the truck, so the way in is always the way out driven backwards.
## Angles are measured from the x axis; y runs down the screen.

const BASE := 1.3  # between the axles of the truck
const TAIL := 2.3  # from the hitch to the axle of the trailer
const NOSE := 0.45  # truck in front of its front axle
const STERN := 0.75  # trailer behind its axle
const WIDE := 1.0
const TURN := 0.62  # most the front wheels turn
const FOLD := 1.05  # the trailer cannot swing out further than this

var hitch := Vector2.ZERO
var truck := PI / 2.0
var trailer := PI / 2.0
var wheels := 0.0


func copy() -> RefCounted:
	var twin: RefCounted = get_script().new()
	twin.set_to(self)
	return twin


func set_to(other: RefCounted) -> void:
	hitch = other.hitch
	truck = other.truck
	trailer = other.trailer
	wheels = other.wheels


func fold() -> float:
	return wrapf(truck - trailer, -PI, PI)


func axle() -> Vector2:
	return hitch - Vector2.from_angle(trailer) * TAIL


func tail() -> Vector2:
	return hitch - Vector2.from_angle(trailer) * (TAIL + STERN)


## Rolls some way, forwards when positive. False when the trailer is folded up
## as far as it goes.
func roll(way: float) -> bool:
	var from := hitch
	var old := [truck, trailer]
	truck += way / BASE * tan(wheels) / 2.0
	trailer += way / TAIL * sin(fold())
	hitch += Vector2.from_angle(truck) * way
	truck += way / BASE * tan(wheels) / 2.0
	if absf(fold()) > FOLD and absf(fold()) > absf(wrapf(old[0] - old[1], -PI, PI)):
		hitch = from
		truck = old[0]
		trailer = old[1]
		return false
	return true


## Round spots that cover both bodies; each is as wide as half of WIDE.
func spots() -> PackedVector2Array:
	var ahead := Vector2.from_angle(truck)
	var back := Vector2.from_angle(trailer)
	return PackedVector2Array([
		hitch + ahead * (BASE + NOSE - 0.5), hitch + ahead * 0.55,
		hitch - back * 0.75, hitch - back * 1.55, hitch - back * (TAIL + STERN - 0.5)])
