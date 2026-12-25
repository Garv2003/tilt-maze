extends Node
## Input for games played on a grid. Taps, long presses and swipes from touch or
## mouse; arrow keys move a cursor and Space taps it.
##
## Add as a child, set `cells`, and keep `rect` equal to the board on screen.

signal tapped(cell: Vector2i)
## Long press, right click or the X key.
signal held(cell: Vector2i)
signal swiped(way: Vector2i)

const Ui := preload("res://shared/ui.gd")
const SWIPE := 50.0
const HOLD := 0.38

var cells := Vector2i.ONE
var rect := Rect2()
## Arrow keys swipe instead of moving the cursor.
var arrows_swipe := false
## Tap on press rather than release. For quick games that never swipe.
var instant := false
var cursor := Vector2i.ZERO
## True once arrow keys are in use; hides again on touch.
var show_cursor := false

var _from := Vector2.ZERO
var _finger := -1
var _down := 0.0


func cell_at(point: Vector2) -> Vector2i:
	if not rect.has_point(point):
		return Vector2i(-1, -1)
	var at := Vector2i((point - rect.position) / rect.size * Vector2(cells))
	return at.clamp(Vector2i.ZERO, cells - Vector2i.ONE)


func cell_rect(cell: Vector2i) -> Rect2:
	var side := rect.size / Vector2(cells)
	return Rect2(rect.position + Vector2(cell) * side, side)


func draw_cursor(canvas: CanvasItem) -> void:
	if show_cursor:
		canvas.draw_rect(cell_rect(cursor).grow(-3), Ui.ACCENT, false, 6.0)


func _process(delta: float) -> void:
	if _finger == -1:
		return
	_down += delta
	if _down >= HOLD:
		_finger = -1
		_emit(held, cell_at(_from))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		show_cursor = false
		if event.pressed and _finger == -1:
			_from = event.position
			if instant:
				_emit(tapped, cell_at(_from))
				return
			_finger = event.index
			_down = 0.0
		elif not event.pressed and event.index == _finger:
			_finger = -1
			var moved: Vector2 = event.position - _from
			if moved.length() < SWIPE:
				_emit(tapped, cell_at(_from))
			elif absf(moved.x) > absf(moved.y):
				swiped.emit(Vector2i(int(signf(moved.x)), 0))
			else:
				swiped.emit(Vector2i(0, int(signf(moved.y))))
	elif event is InputEventScreenDrag and event.index == _finger:
		if event.position.distance_to(_from) >= SWIPE:
			_down = -1000.0  # a swipe is never a long press
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_emit(held, cell_at(event.position))
	elif event is InputEventKey and event.pressed and event.keycode == KEY_X:
		held.emit(cursor)
	elif event.is_action_pressed("ui_accept"):
		show_cursor = true
		tapped.emit(cursor)
	else:
		for way in {
			"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT,
			"ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN,
		}.keys():
			if event.is_action_pressed(way, true):
				_arrow({"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}[way])


func _arrow(way: Vector2i) -> void:
	if arrows_swipe:
		swiped.emit(way)
		return
	show_cursor = true
	cursor = (cursor + way + cells) % cells


func _emit(what: Signal, cell: Vector2i) -> void:
	if cell.x >= 0:
		what.emit(cell)
