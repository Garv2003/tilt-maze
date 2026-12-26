extends RefCounted
## One simulated player's thumb: how late it is, how badly it times a press it
## sees coming, and how often it gets a decision wrong. The computer in an empty
## seat and the simulated people in the tests both use it, so they play the same
## game with different faults.

var late := 0.35  # seconds to notice something new
var timing := 0.09  # spread, in seconds, of a press that can be seen coming
var slip := 0.1  # share of decisions that are plainly wrong

var _out := false
var _since := 0.0


## A computer player: 0 is slower and clumsier than a child, 1 never perfect.
func computer(skill: float) -> void:
	late = lerpf(0.36, 0.22, skill)
	timing = lerpf(0.095, 0.04, skill)
	slip = lerpf(0.13, 0.02, skill)


## One of the ages in tests/person.gd.
func person(limits: Dictionary) -> void:
	late = limits.track
	timing = limits.timing
	slip = limits.slip


func miss(rng: RandomNumberGenerator) -> float:
	return clampf(rng.randfn(0.0, timing), -timing * 2.5, timing * 2.5)


func slips(rng: RandomNumberGenerator) -> bool:
	return rng.randf() < slip


## A wish becomes a press only when it has lasted as long as this player needs.
func react(want: bool, delta: float) -> bool:
	_since = _since + delta if want != _out else 0.0
	if _since >= late:
		_out = want
		_since = 0.0
	return _out


## The button is down or up for another reason, so start from there.
func reset(down: bool) -> void:
	_out = down
	_since = 0.0
