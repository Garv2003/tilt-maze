extends Node
## Steering as a -1..1 vector (x right, y down), from the gravity sensor, a
## drag, or the arrow keys.
##
## Tilt is the angle between the current down direction and the one stored by
## calibrate(), split along two axes at right angles to the stored direction.
## Measuring from the held pose keeps both axes equally sensitive whether the
## phone is flat, upright, overhead or on its side. Two separate pitch and roll
## angles do not: sideways lean is exaggerated as the phone nears upright.

const Settings := preload("res://shared/settings.gd")

const DRAG_RANGE := 140.0
const LIVE_THRESHOLD := 0.05

## Radians of lean that count as full tilt.
var full_tilt := 0.4
var value := Vector2.ZERO

var _rest := Vector3(0, 0, -1)
var _drag := Vector2.ZERO
var _drag_from := Vector2.ZERO
var _finger := -1


## Lean in radians from `rest` to `now`. Both point towards the ground in phone
## axes: x to the right edge, y to the top edge, z out of the screen.
static func lean(rest: Vector3, now: Vector3) -> Vector2:
	var from := rest.normalized()
	var to := now.normalized()
	var right := Vector3.RIGHT - from * from.x
	if right.length() < 0.35:
		# On its side the x axis points at the ground, so lean about y instead.
		right = from.cross(Vector3.UP)
	right = right.normalized()
	var down := from.cross(right)
	var moved := Vector2(to.dot(right), to.dot(down))
	if moved.length() < 1e-6:
		return Vector2.ZERO
	return moved.normalized() * from.angle_to(to)


func has_sensor() -> bool:
	return Settings.use_tilt and Input.get_gravity().length() > LIVE_THRESHOLD


## Makes the way the phone is held right now count as level.
func calibrate() -> void:
	if has_sensor():
		_rest = Input.get_gravity()


## The phone is rarely held the same way after a pause.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		calibrate()


func _process(_delta: float) -> void:
	# A finger or the keys win over the sensor, so every steering game can also be
	# played lying down.
	var keys := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if has_sensor() and _finger == -1 and keys == Vector2.ZERO:
		value = (lean(_rest, Input.get_gravity()) / full_tilt).clampf(-1, 1)
		return
	value = keys if keys != Vector2.ZERO else _drag


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_finger = event.index
			_drag_from = event.position
		elif not event.pressed and event.index == _finger:
			_finger = -1
			_drag = Vector2.ZERO
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag = ((event.position - _drag_from) / DRAG_RANGE).clampf(-1, 1)
