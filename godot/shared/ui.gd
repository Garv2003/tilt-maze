extends RefCounted
## Black and white controls used by every screen.

## The one colour, kept for the thing you control or chase.
const ACCENT := Color("ff5a36")


static func label(text: String, size: int, alpha := 1.0) -> Label:
	var node := Label.new()
	node.text = text
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", Color(1, 1, 1, alpha))
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func button(text: String) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.custom_minimum_size = Vector2(420, 104)
	node.add_theme_font_size_override("font_size", 36)
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.BLACK if state == "pressed" else Color.WHITE
		box.border_color = Color.WHITE
		box.set_border_width_all(3)
		box.set_corner_radius_all(14)
		node.add_theme_stylebox_override(state, box)
	node.add_theme_color_override("font_color", Color.BLACK)
	node.add_theme_color_override("font_hover_color", Color.BLACK)
	node.add_theme_color_override("font_pressed_color", Color.WHITE)
	return node


## Shared by the games: back button, title, frame rate, a message line, and the
## end of a run with its score and a tap to try again.
class Hud extends CanvasLayer:
	signal back
	signal retry

	## Ignores taps right after the end, so a late tap does not skip the score.
	const RETRY_DELAY := 0.5

	var title: Label
	var message: Label
	var _fps: Label
	var _wait := -1.0

	func _init() -> void:
		var Kit := load("res://shared/ui.gd")
		var root := Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(root)

		var leave: Button = Kit.button("BACK")
		leave.custom_minimum_size = Vector2(150, 76)
		leave.add_theme_font_size_override("font_size", 26)
		leave.position = Vector2(28, 64)
		leave.pressed.connect(func() -> void: back.emit())
		root.add_child(leave)

		_fps = Kit.label("", 22, 0.55)
		_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_fps.offset_left = -170
		_fps.offset_right = -28
		_fps.offset_top = 86
		_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		root.add_child(_fps)

		title = Kit.label("", 34)
		title.set_anchors_preset(Control.PRESET_TOP_WIDE)
		title.offset_top = 78
		root.add_child(title)

		message = Kit.label("", 40)
		message.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		message.offset_top = -190
		message.offset_bottom = -60
		root.add_child(message)

	func finish(game: String, score: int) -> void:
		var top: int = load("res://shared/save.gd").submit(game, score)
		message.text = "SCORE %d   BEST %d\nTAP TO RETRY" % [score, top]
		Input.vibrate_handheld(60)
		_wait = RETRY_DELAY

	func _input(event: InputEvent) -> void:
		if _wait != 0.0 or not (event is InputEventScreenTouch and event.pressed):
			return
		if event.position.y < 160.0:
			return  # leaves the BACK button alone
		_wait = -1.0
		get_viewport().set_input_as_handled()
		retry.emit()

	func _process(delta: float) -> void:
		if _wait > 0.0:
			_wait = maxf(0.0, _wait - delta)
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
