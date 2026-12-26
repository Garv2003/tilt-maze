extends CanvasLayer
## The start of the app. The still picture the system shows while loading comes
## to life: the lid pops, and the box flies to its place on the home screen.
## Under a second, any tap skips it, and nothing waits for it.

const Mascot := preload("res://shared/mascot.gd")
const POP := 0.3
const FLY := 0.42

signal landed

var _back := ColorRect.new()
var _box := Mascot.new()
var _move: Tween


## `home` is the box on the home screen, already in its place.
func fly(home: Control) -> void:
	layer = 20
	_back.color = Color.BLACK
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_back)
	add_child(_box)
	# The system draws the picture in real pixels, so match that size.
	var view := get_viewport().get_visible_rect().size
	var real := Vector2(DisplayServer.window_get_size())
	var side := minf(preload("res://assets/mark.png").get_width() * view.x / maxf(real.x, 1.0), view.x * 0.6)
	_box.size = Vector2(side, side)
	_box.position = (view - _box.size) / 2.0
	home.modulate.a = 0.0
	# The first frames are slow, and would swallow the start of the movement.
	for i in 3:
		await get_tree().process_frame
	if is_queued_for_deletion():
		return
	_move = create_tween()
	_move.tween_callback(_box.hop.bind(1.0))
	_move.tween_interval(POP)
	_move.set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_move.chain().tween_property(_box, "position", home.global_position, FLY)
	_move.tween_property(_box, "size", home.size, FLY)
	_move.tween_property(_back, "color:a", 0.0, FLY * 0.7)
	_move.chain().tween_callback(land.bind(home))
	_back.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			land(home))


func land(home: Control) -> void:
	if is_queued_for_deletion():
		return
	if _move != null:
		_move.kill()
	home.modulate.a = 1.0
	landed.emit()
	queue_free()
