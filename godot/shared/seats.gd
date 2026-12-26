extends Control
## One to four people round one device, a corner and one button each. Empty seats
## are played by the computer. This runs the lobby, says who pressed, keeps the
## points and draws the corners. The game only plays rounds.
##
## In the game: seats.setup(hud) in _ready() after hud.setup(),
## seats.lobby() in restart(), and connect `started`, `pressed` and `released`.
## Read `held`, `human`, `points`; call score(), badge() and finish().
##
## Seats go round clockwise from the bottom left, so next_seat() is a neighbour.

signal started
signal pressed(seat: int)
signal released(seat: int)

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Shapes := preload("res://shared/shapes.gd")

const COUNT := 4
const PAD := Vector2(208, 150)
const KEYS := [KEY_Z, KEY_Q, KEY_P, KEY_M]
const NAMES := ["Disc", "Square", "Triangle", "Diamond"]

var waiting := true  # in the lobby
var held: Array[bool] = [false, false, false, false]
var human: Array[bool] = [true, false, false, false]
var points: Array[int] = [0, 0, 0, 0]
var lit: Array[bool] = [false, false, false, false]  # a corner to look at now
var out: Array[bool] = [false, false, false, false]  # drawn dim

var _hud: Hud
var _badges: Array[String] = ["", "", "", ""]
var _pop: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _fingers := {}
var _start := Ui.button("Start", Ui.Kind.ACCENT)
var _font: Font
var _box := StyleBoxFlat.new()


func setup(hud: Hud) -> void:
	_hud = hud
	_font = hud.title.get_theme_font("font")
	Shapes.prepare(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.add_child(self)
	hud.move_child(self, 0)
	_start.focus_mode = Control.FOCUS_NONE
	_start.pressed.connect(start)
	add_child(_start)


## Waits for people to take a corner. Those who sat down stay for a rematch.
func lobby() -> void:
	waiting = true
	points = [0, 0, 0, 0]
	lit = [false, false, false, false]
	out = [false, false, false, false]
	_badges = ["", "", "", ""]
	_start.show()
	_hud.score("Who plays?")
	_hud.show_hint("Tap a corner to sit there", 999.0)
	queue_redraw()


func start() -> void:
	if not waiting:
		return
	waiting = false
	_start.hide()
	_hud.message.text = ""
	_hud.play("open")
	queue_redraw()
	started.emit()


static func next_seat(seat: int) -> int:
	return (seat + 1) % COUNT


## How well the computer plays, from 0 towards 1 as one person keeps winning.
func skill() -> float:
	return 1.0 - exp(-Save.best(_hud.id) / 8.0) if human.count(true) == 1 else 0.4


## The part of the screen between the corners, for the game itself.
func field() -> Rect2:
	return _hud.area().grow_individual(0, -PAD.y - 16.0, 0, -PAD.y - 16.0)


## The middle of a corner, to throw things at or draw next to.
func corner(seat: int) -> Vector2:
	return _pad(seat).get_center()


func _pad(seat: int) -> Rect2:
	var room := _hud.area()
	var at := Vector2(
		room.position.x if seat < 2 else room.end.x - PAD.x,
		room.position.y if seat in [1, 2] else room.end.y - PAD.y)
	return Rect2(at, PAD)


func score(seat: int, by: int) -> void:
	points[seat] += by
	_pop[seat] = 1.0
	queue_redraw()


## Short text in a corner instead of the points, or "" for the points.
func badge(seat: int, text: String) -> void:
	if _badges[seat] != text:
		_badges[seat] = text
		queue_redraw()


func light(seat: int, on := true) -> void:
	if lit[seat] != on:
		lit[seat] = on
		queue_redraw()


## Ends the match. The most points win; equals share it.
func finish() -> void:
	var top: int = points.max()
	var best: Array[int] = []
	for seat in COUNT:
		if points[seat] == top:
			best.append(seat)
	var alone := human.count(true) == 1
	var won := best.any(func(seat: int) -> bool: return human[seat])
	var names := " and ".join(best.map(func(seat: int) -> String: return NAMES[seat]))
	var line := "%s win%s" % [names, "s" if best.size() == 1 else ""]
	if alone and won:
		Save.submit(_hud.id, Save.best(_hud.id) + 1)
		line = "You win" if best.size() == 1 else "You share the win"
	_hud.finish_match(line, "%d points" % top, not won)


## Solid disc, hollow square, striped triangle, diamond with a dot: told apart
## by shape, never by colour.
static func mark(canvas: CanvasItem, seat: int, at: Vector2, radius: float, ink := Color.WHITE, back := Color.BLACK) -> void:
	match seat:
		0:
			Shapes.disc(canvas, at, radius, ink)
		1:
			var side := radius * 0.82
			canvas.draw_rect(Rect2(at - Vector2(side, side), Vector2(side, side) * 2.0), ink)
			canvas.draw_rect(Rect2(at - Vector2(side, side) * 0.5, Vector2(side, side)), back)
		2:
			var top := at + Vector2(0, -radius)
			var left := at + Vector2(-radius, radius * 0.75)
			var right := at + Vector2(radius, radius * 0.75)
			# A polygon is cut into triangles again in every frame, a primitive is not.
			canvas.draw_primitive(PackedVector2Array([top, right, left]), PackedColorArray([ink]), PackedVector2Array())
			for part in [0.42, 0.72]:
				canvas.draw_line(top.lerp(left, part), top.lerp(right, part), back, radius * 0.17)
		3:
			var far := radius * 1.1
			canvas.draw_primitive(PackedVector2Array([
				at + Vector2(0, -far), at + Vector2(far, 0), at + Vector2(0, far), at + Vector2(-far, 0)]), PackedColorArray([ink]), PackedVector2Array())
			Shapes.disc(canvas, at, radius * 0.34, back)


func _press(seat: int) -> void:
	if waiting:
		human[seat] = not human[seat]
		if not human.has(true):
			human[seat] = true
		_hud.play("tap", 1.0 + seat * 0.12)
		queue_redraw()
	elif human[seat]:
		held[seat] = true
		queue_redraw()
		pressed.emit(seat)


func _release(seat: int) -> void:
	if held[seat]:
		held[seat] = false
		queue_redraw()
		released.emit(seat)


## For computer players, so they go through the same door as people.
func act(seat: int, down: bool) -> void:
	if human[seat] or held[seat] == down:
		return
	held[seat] = down
	queue_redraw()
	(pressed if down else released).emit(seat)


## A whole quarter of the screen counts, so nobody has to look down at it.
func _seat_at(at: Vector2) -> int:
	var middle := _hud.area().get_center()
	if at.x < middle.x:
		return 1 if at.y < middle.y else 0
	return 2 if at.y < middle.y else 3


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = _seat_at(event.position)
			_press(_fingers[event.index])
		elif _fingers.has(event.index):
			var seat: int = _fingers[event.index]
			_fingers.erase(event.index)
			if not _fingers.values().has(seat):
				_release(seat)
	elif event is InputEventKey and not event.echo:
		if waiting and event.pressed and event.is_action("ui_accept"):
			start()
		elif event.physical_keycode in KEYS:
			_key(KEYS.find(event.physical_keycode), event.pressed)
		elif event.is_action("ui_accept") and human.count(true) == 1:
			_key(human.find(true), event.pressed)
	elif event is InputEventJoypadButton and event.device < COUNT:
		if event.button_index == JOY_BUTTON_A:
			_key(event.device, event.pressed)
		elif event.button_index == JOY_BUTTON_START and event.pressed:
			start()


func _key(seat: int, down: bool) -> void:
	if down:
		_press(seat)
	else:
		_release(seat)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_fingers.clear()
		for seat in COUNT:
			_release(seat)


func _process(delta: float) -> void:
	_start.position = _hud.area().get_center() - _start.size / 2.0
	for seat in COUNT:
		if _pop[seat] > 0.0:
			_pop[seat] = maxf(0.0, _pop[seat] - delta * 4.0)
			queue_redraw()


## Corners at the top are turned round to face the people sitting there.
func _draw() -> void:
	for seat in COUNT:
		var pad := _pad(seat)
		var turned: bool = seat in [1, 2] and human.count(true) > 1
		draw_set_transform(pad.get_center(), PI if turned else 0.0)
		var here := Rect2(-PAD / 2.0, PAD)
		var ink := Color.BLACK if lit[seat] or held[seat] else Color.WHITE
		var fill := Ui.ACCENT if lit[seat] else Color.WHITE if held[seat] else Color.BLACK
		if out[seat]:
			ink = Ui.DIM
			fill = Color.BLACK
		_box.bg_color = fill
		_box.border_color = Ui.ACCENT if lit[seat] else Color.WHITE if human[seat] and not out[seat] else Ui.DIM
		_box.set_border_width_all(6 if human[seat] else 3)
		_box.set_corner_radius_all(32)
		draw_style_box(_box, here)
		mark(self, seat, Vector2(-54, -14), 32.0, ink, fill)
		var big := _badges[seat] if _badges[seat] != "" else str(points[seat])
		var small := "You" if human[seat] and human.count(true) == 1 else "Player" if human[seat] else "Computer"
		if waiting:
			big = "In" if human[seat] else "+"
		draw_string(_font, Vector2(-98, 58), small, HORIZONTAL_ALIGNMENT_CENTER, 196, 26, ink)
		# Stretched, not drawn at new font sizes: each new size costs a stutter.
		var wide := _font.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
		var grow := minf(1.0, 116.0 / maxf(wide, 1.0)) * (1.0 + _pop[seat] * 0.32)
		var spin := PI if turned else 0.0
		draw_set_transform(pad.get_center() + Vector2(40, 6).rotated(spin), spin, Vector2(grow, grow))
		draw_string(_font, Vector2(-wide / 2.0, 0), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, ink)
	draw_set_transform(Vector2.ZERO)
