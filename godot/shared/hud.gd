extends CanvasLayer
## Everything around a game: title, score line, hint, pause, the end panel,
## sounds, vibration and effects. Make one per game with setup().

signal back
signal retry
signal next

const Ui := preload("res://shared/ui.gd")
const Save := preload("res://shared/save.gd")
const Settings := preload("res://shared/settings.gd")
const Sfx := preload("res://shared/sfx.gd")
const Fx := preload("res://shared/fx.gd")
const Sheet := preload("res://shared/sheet.gd")
const Mascot := preload("res://shared/mascot.gd")

const TOP := 190.0  # height kept for the title and score
const BOTTOM := 110.0  # height kept for the hint
## Ignores presses right after the end, so a late tap does not skip the score.
const PANEL_DELAY := 0.35
const LOOK_BACK := 0.45  # how long the end of a run stays in view
const LOOK_LONGER := 1.0  # and the final board of a match

var id := ""
var title := Ui.label("", 28, 0.75)
var message := Ui.label("", 56)
var hint := Ui.label("", 30, 0.9)

var _root := Control.new()
var _sfx := Sfx.new()
var _fx := Fx.new()
var _fps := Ui.label("", 20, 0.5)
var _pause_button := Ui.button("", Ui.Kind.OUTLINE)
var _panel: Sheet
var _how := ""  # the first hint, shown again on pause
var _panel_wait := 0.0
var _paused := false  # the open panel is only a pause
var _hint_left := 0.0
var _inset := Rect2()  # kept, because asking a phone for it is slow
var _title_seen := ""


## `game` needs exit_requested and restart(). Call once from _ready().
func setup(game: Node, game_id: String, game_title: String, hint_text := "") -> void:
	id = game_id
	title.text = game_title
	back.connect(func() -> void: game.exit_requested.emit())
	retry.connect(game.restart)
	game.add_child(self)
	show_hint(hint_text)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_fx)
	add_child(_sfx)
	_fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_pause_button.custom_minimum_size = Vector2(Ui.TOUCH, Ui.TOUCH)
	_pause_button.accessibility_name = "Pause"
	for x in [33.0, 53.0]:
		var bar := ColorRect.new()
		bar.position = Vector2(x, 32)
		bar.size = Vector2(10, 32)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pause_button.add_child(bar)
	_pause_button.position = Vector2(24, 40)
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.pressed.connect(pause)
	_root.add_child(_pause_button)

	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 40
	_root.add_child(title)
	message.set_anchors_preset(Control.PRESET_TOP_WIDE)
	message.offset_top = 78
	message.offset_bottom = 160
	_root.add_child(message)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -92
	hint.offset_bottom = -40
	_root.add_child(hint)
	_fps.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps.offset_left = -130
	_fps.offset_right = -24
	_fps.offset_top = 44
	_root.add_child(_fps)


func _ready() -> void:
	Settings.load_once()
	_fps.visible = Settings.show_fps
	_fit()
	get_viewport().size_changed.connect(_fit)


## Keeps the bar clear of notches and rounded corners.
func _fit() -> void:
	_inset = Ui.insets(get_viewport())
	_root.offset_top = _inset.position.y
	_root.offset_bottom = -_inset.size.y


## The part of the screen a game may draw in, in viewport units.
func area() -> Rect2:
	var view := _root.get_viewport_rect().size
	return Rect2(
		28.0, TOP + _inset.position.y,
		view.x - 56.0, view.y - TOP - BOTTOM - _inset.position.y - _inset.size.y
	)


## The largest box of the given proportions centred in area().
func fit(proportions: Vector2) -> Rect2:
	var room := area()
	var size := proportions * minf(room.size.x / proportions.x, room.size.y / proportions.y)
	return Rect2(room.get_center() - size / 2.0, size)


## Shows the score with a small jump.
func score(value: Variant) -> void:
	message.text = str(value)
	message.pivot_offset = message.size / 2.0
	message.scale = Vector2(1.18, 1.18)
	create_tween().tween_property(message, "scale", Vector2.ONE, 0.14)


func show_hint(text: String, seconds := 8.0) -> void:
	hint.text = Ui.sentence(text)
	if _how == "":
		_how = hint.text
	_hint_left = seconds


func play(cue: String, pitch := 1.0) -> void:
	_sfx.play(cue, pitch)


func buzz(milliseconds := 12) -> void:
	if Settings.vibration:
		Input.vibrate_handheld(milliseconds)


func burst(at: Vector2, color := Ui.ACCENT, count := 12) -> void:
	_fx.burst(at, color, count)


func shake(strength := 8.0) -> void:
	_fx.shake(strength)


## Ends an endless run: saves the score and offers another go.
func finish(value: int, headline := "") -> void:
	var before := Save.best(id)
	var top := Save.submit(id, value)
	var record := value > before
	play("win" if record else "bad")
	buzz(60)
	if headline == "":
		headline = "NEW BEST" if record else "SCORE"
	var detail := "%d more to beat your best of %d" % [top - value + 1, top]
	if record:
		detail = "Your best was %d" % before if before > 0 else "Your first score"
	elif value == top:
		detail = "Same as your best"
	_open_panel(headline, str(value), detail, [["PLAY AGAIN", retry.emit]], LOOK_BACK, Mascot.Mood.BEAMING if record else Mascot.Mood.HAPPY)


## Ends a match with no score, such as two players on one phone. Pass `lost`
## when the player lost to the computer.
func finish_match(headline: String, detail := "", lost := false) -> void:
	play("bad" if lost else "win")
	buzz(60)
	_open_panel(headline, "", detail, [["PLAY AGAIN", retry.emit]], LOOK_LONGER, Mascot.Mood.HAPPY if lost else Mascot.Mood.BEAMING)


## Ends a level. `level` is saved as the highest one cleared; the game deals the
## following level when `next` fires.
func cleared(level: int, headline := "CLEARED", detail := "") -> void:
	Save.submit(id, level)
	play("win")
	buzz(30)
	_open_panel(headline, "", detail, [["NEXT", next.emit], ["AGAIN", retry.emit]], LOOK_BACK, Mascot.Mood.BEAMING)


func pause() -> void:
	if _panel != null:
		return
	_open_panel("PAUSED", "", _how, [["RESUME", Callable()], ["RESTART", retry.emit]], 0.0, Mascot.Mood.ASLEEP, true)
	_paused = true
	_panel.dismissed.connect(_choose.bind(Callable()))
	get_tree().paused = true


func is_open() -> bool:
	return _panel != null


func _open_panel(headline: String, big: String, detail: String, choices: Array, wait: float, mood: int, switches := false) -> void:
	_close_panel(false)
	_panel_wait = wait + PANEL_DELAY
	_panel = Sheet.new()
	add_child(_panel)
	_panel.open(Ui.ACCENT, Ui.sentence(headline), wait)
	_panel.face(mood, wait)
	if big != "":
		_panel.text(big, 150)
	if detail != "":
		_panel.text(Ui.sentence(detail), 32, 0.8)
	var ready_choices := (choices + [["MENU", back.emit]]).map(func(choice: Array) -> Array:
		return [Ui.sentence(choice[0]), _choose.bind(choice[1])])
	_panel.buttons([ready_choices[0]], Ui.Kind.DARK)
	_panel.buttons(ready_choices.slice(1))
	if switches:
		_panel.switches([["sound", "Sound"], ["vibration", "Vibration"]], 2, play.bind("tap"))
	# Ready for Enter or a gamepad, with the outline hidden until keys are used.
	_panel.first.grab_focus(true)


func _choose(action: Callable) -> void:
	if _panel == null or _panel_wait > 0.0:
		return
	play("open")
	_close_panel(true)
	if action.is_valid():
		action.call()


func _close_panel(reset_fx: bool) -> void:
	get_tree().paused = false
	_paused = false
	if _panel != null:
		_panel.queue_free()
		_panel = null
	if reset_fx:
		_fx.clear()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()


## Android back or Escape: pauses, and pressed again goes on playing, so nobody
## loses a run by accident. After the end it leads to the menu.
func go_back() -> void:
	if _panel == null:
		pause()
	elif _paused:
		_choose(Callable())
	else:
		play("back")
		_close_panel(true)
		back.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_inside_tree():
		pause()


func _process(delta: float) -> void:
	_panel_wait = maxf(0.0, _panel_wait - delta)
	if title.text != _title_seen:
		_title_seen = Ui.name_case(title.text)
		title.text = _title_seen
	if _hint_left > 0.0 and _panel == null:
		_hint_left -= delta
		hint.modulate.a = clampf(_hint_left * 2.0, 0.0, 1.0)
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
