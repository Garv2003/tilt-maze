extends "res://shared/aim.gd"
## The shared aim, but keys turn slowly at first, so a shot can be put right by
## a hair, and the last shot by keys is where the next one starts.

const SLOW := 0.08
const QUICK := 1.4

var _held := 0.0


func _process(delta: float) -> void:
	var turn := Input.get_axis("ui_left", "ui_right")
	var power := Input.get_axis("ui_down", "ui_up")
	if not enabled or _finger != -1 or (turn == 0.0 and power == 0.0):
		_held = 0.0
		return
	_held += delta
	var rate := lerpf(SLOW, QUICK, clampf(_held - 0.25, 0.0, 1.0))
	var length := clampf(_keys.length() + power * rate * 0.4 * delta, 0.1, 1.0)
	_keys = _keys.normalized().rotated(turn * rate * delta) * length
	pull = _keys


## Where the keys start from, for a new thrower.
func begin(at: Vector2) -> void:
	_keys = at
	pull = Vector2.ZERO
