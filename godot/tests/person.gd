extends RefCounted
## Human limits for the bots, so a run is played the way a person of a given age
## might play it: late, unsteady, and sometimes simply wrong.
##
## Directions come from research: adults react in about 0.23 s to one expected
## signal, slowing slightly each year; children are slower and least steady.
## https://pmc.ncbi.nlm.nih.gov/articles/PMC4374455
## https://pubmed.ncbi.nlm.nih.gov/22390656
## The exact figures below are estimates for a game, where the player must also
## see and decide. They stand in for real players; they do not replace them.
##
##   track:  seconds behind when steering by eye
##   timing: spread, in seconds, of a press the player can see coming
##   shake:  unsteadiness of steering, 0..1
##   slip:   chance of a wrong or missed decision
const AGES := {
	"10": {"track": 0.27, "timing": 0.060, "shake": 0.22, "slip": 0.040},
	"20": {"track": 0.19, "timing": 0.032, "shake": 0.10, "slip": 0.012},
	"24": {"track": 0.19, "timing": 0.032, "shake": 0.10, "slip": 0.012},
	"50": {"track": 0.23, "timing": 0.042, "shake": 0.14, "slip": 0.018},
}
const DT := 1.0 / 60

var age: String
var limits: Dictionary

var _rng := RandomNumberGenerator.new()
var _seen: Array[Vector2] = []
var _wobble := Vector2.ZERO
var _early := 0.0
var _set := false


func _init(whose: String, number: int) -> void:
	age = whose
	limits = AGES[whose]
	_rng.seed = hash("%s/%d" % [whose, number])


## How hard this person can correct without overshooting: the slower the eyes,
## the gentler the hand. Aim for a speed of distance * pace().
func pace() -> float:
	return 0.42 / limits.track


## Call once per frame with the ideal steering. Returns what the hand does.
func steer(ideal: Vector2) -> Vector2:
	_seen.append(ideal)
	if _seen.size() > int(limits.track / DT):
		_seen.pop_front()
	_wobble = _wobble.lerp(Vector2(_rng.randfn(), _rng.randfn()) * limits.shake * 3.0, 0.08)
	return (_seen[0] + _wobble).limit_length(1.0)


## Call once per frame with the seconds left until the ideal press (negative once
## it has passed). True on the one frame the finger lands.
func press_in(seconds_left: float) -> bool:
	if not _set:
		_early = clampf(_rng.randfn(0.0, limits.timing), -limits.timing * 2.0, limits.timing * 2.0)
		_set = true
	if seconds_left > _early:
		return false
	_set = false
	return true


## True when this decision goes wrong. Ask once per decision.
func slips() -> bool:
	return _rng.randf() < limits.slip
