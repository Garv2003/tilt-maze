extends Control
## What a match needs around it: the switch between one and two players, whose
## finger is whose, the points, and a ladder of rivals. Beat one and the next is
## better; lose and you step one back, so a match is always close.
## Side 0 is below (accent, round marks), side 1 above (white, square marks).

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")

const ARROWS := [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]
const LETTERS := [KEY_A, KEY_D, KEY_W, KEY_S]
const REACH := 110.0  # finger travel for full steering
const SWIPE := 24.0

var two := false
var rival := 1
var goal := 5
var plain := false  # hide the two rows of points, for a game played alone
var points: Array[int] = [0, 0]
## Finger movement since the last take_drag(), per side.
var drags: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

var _hud: Hud
var _facing := 1  # the rival of the match on screen
var _switch := Ui.button("", Ui.Kind.OUTLINE)
var _fingers := {}  # finger -> {side, from, at}


## Call in _ready(), after hud.setup().
func setup(game: Node, hud: Hud, first_to: int) -> void:
	_hud = hud
	goal = first_to
	rival = Save.best(hud.id) + 1
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.add_child(self)
	_switch.custom_minimum_size = Vector2(180, Ui.TOUCH)
	_switch.add_theme_font_size_override("font_size", 28)
	_switch.focus_mode = Control.FOCUS_NONE
	_switch.pressed.connect(func() -> void:
		two = not two
		hud.play("tap")
		game.restart())
	add_child(_switch)


## A new match. The switch stays until the first point.
func begin(hint: String) -> void:
	points = [0, 0]
	_facing = rival
	_fingers.clear()
	drags = [Vector2.ZERO, Vector2.ZERO]
	_switch.text = "1 player" if two else "2 players"
	_switch.visible = true
	if two:
		hint = "ONE HALF EACH" if DisplayServer.is_touchscreen_available() else "ARROWS BELOW, WASD ABOVE"
	elif rival > 1:
		hint = "RIVAL %d: FIRST TO %d" % [rival, goal]
	_hud.show_hint(hint)
	_hud.score("0 - 0")
	queue_redraw()


## How good the rival is: 0 for the first, towards 1 up the ladder.
func skill() -> float:
	return 1.0 - exp(-(rival - 1) / 9.0)


func point(side: int) -> void:
	points[side] += 1
	_switch.visible = false
	_hud.score("%d - %d" % points)
	queue_redraw()


## For a game played alone, which has no points to hide it.
func hide_switch() -> void:
	_switch.visible = false


func done() -> bool:
	return maxi(points[0], points[1]) >= goal


## Ends the match and moves along the ladder.
func finish() -> void:
	var won := points[0] > points[1]
	var tally := "%d - %d" % points
	if two:
		_hud.finish_match("Bottom player wins" if won else "Top player wins", tally)
	elif won:
		Save.submit(_hud.id, rival)
		rival += 1
		_hud.finish_match("You win", "%s   Next: rival %d" % [tally, rival])
	else:
		rival = maxi(1, rival - 1)
		_hud.finish_match("Rival %d wins" % _facing, "%s   Next: rival %d" % [tally, rival], true)


func side_at(at: Vector2) -> int:
	return int(two and at.y < _hud.area().get_center().y)


## The side that just pressed, or -1.
func pressed_by(event: InputEvent) -> int:
	if event is InputEventScreenTouch:
		return side_at(event.position) if event.pressed else -1
	if two and event is InputEventKey:
		if not event.pressed or event.echo:
			return -1
		if event.physical_keycode in LETTERS:
			return 1
		if event.physical_keycode in ARROWS:
			return 0
	return 0 if event.is_action_pressed("ui_accept") else -1


## Steering keys of one side, as a direction.
func keys(side: int) -> Vector2:
	if not two:
		return Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") if side == 0 else Vector2.ZERO
	var set: Array = [ARROWS, LETTERS][side]
	return Vector2(
		float(Input.is_physical_key_pressed(set[1])) - float(Input.is_physical_key_pressed(set[0])),
		float(Input.is_physical_key_pressed(set[3])) - float(Input.is_physical_key_pressed(set[2]))
	).limit_length()


## Keys or a finger held and pulled, as a direction up to length 1.
func stick(side: int) -> Vector2:
	var push := keys(side)
	for finger in _fingers.values():
		if finger.side == side:
			push += (finger.at - finger.from) / REACH
	return push.limit_length()


## Is this side's finger or key down?
func holds(side: int) -> bool:
	for finger in _fingers.values():
		if finger.side == side:
			return true
	return keys(side) != Vector2.ZERO or side == 0 and Input.is_action_pressed("ui_accept")


func take_drag(side: int) -> Vector2:
	var by := drags[side]
	drags[side] = Vector2.ZERO
	return by


## The way a finger just swiped, or zero. One finger can swipe again and again.
func swipe(side: int) -> Vector2i:
	for finger in _fingers.values():
		var by: Vector2 = finger.at - finger.from
		if finger.side == side and by.length() > SWIPE:
			finger.from = finger.at
			return Vector2i(int(signf(by.x)), 0) if absf(by.x) > absf(by.y) else Vector2i(0, int(signf(by.y)))
	return Vector2i.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = {"side": side_at(event.position), "from": event.position, "at": event.position}
		else:
			_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var finger: Dictionary = _fingers[event.index]
		finger.at = event.position
		drags[finger.side] += event.relative
		# Turning back works at once, however far the finger went.
		finger.from = finger.at + (finger.from - finger.at).limit_length(REACH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_fingers.clear()


func _draw() -> void:
	var top := _hud.area().position.y
	_switch.position = Vector2(size.x - 204.0, top - Hud.TOP + 40.0)
	if plain:
		return
	var y := top - 18.0
	var middle := size.x / 2.0
	for i in goal:
		var left := Vector2(middle - 30.0 - i * 28.0, y)
		if i < points[0]:
			draw_circle(left, 10.0, Ui.ACCENT, true, -1.0, true)
		else:
			draw_circle(left, 9.0, Ui.DIM, false, 3.0, true)
		var box := Rect2(middle + 21.0 + i * 28.0, y - 9.0, 18.0, 18.0)
		draw_rect(box, Color.WHITE if i < points[1] else Ui.DIM, i < points[1], -1.0 if i < points[1] else 3.0)
	var font := ThemeDB.fallback_font
	var names := ["Below", "Above"] if two else ["You", "Rival %d" % _facing]
	var gap := 30.0 + goal * 28.0
	var wide := font.get_string_size(names[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	draw_string(font, Vector2(middle - gap - wide, y + 10.0), names[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Ui.ACCENT)
	draw_string(font, Vector2(middle + gap, y + 10.0), names[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 28)
