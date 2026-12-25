extends Node
## Pull back and let go, like a slingshot. `pull` points where the shot will go,
## with length 0..1 for power. Keys: left and right turn, up and down change
## power, Space shoots.

signal released(shot: Vector2)

const RANGE := 260.0  # drag length for full power, in viewport units
const LEAST := 0.08

var pull := Vector2.ZERO
var enabled := true
## Shoot towards the finger instead of away from it.
var direct := false

var _from := Vector2.ZERO
var _finger := -1
var _keys := Vector2(0, -0.6)


func _process(delta: float) -> void:
	if not enabled or _finger != -1:
		return
	var turn := Input.get_axis("ui_left", "ui_right")
	var power := Input.get_axis("ui_down", "ui_up")
	if turn == 0.0 and power == 0.0:
		return
	var length := clampf(_keys.length() + power * delta * 0.8, 0.15, 1.0)
	_keys = _keys.normalized().rotated(turn * delta * 1.8) * length
	pull = _keys


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		_finger = -1
		pull = Vector2.ZERO
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_from = event.position
			pull = Vector2.ZERO
		elif not event.pressed and event.index == _finger:
			_finger = -1
			_shoot()
	elif event is InputEventScreenDrag and event.index == _finger:
		var by: Vector2 = (event.position - _from) / RANGE
		pull = (by if direct else -by).limit_length(1.0)
	elif event.is_action_pressed("ui_accept") and pull != Vector2.ZERO:
		_shoot()


func _shoot() -> void:
	var shot := pull
	pull = Vector2.ZERO
	if shot.length() >= LEAST:
		released.emit(shot)
