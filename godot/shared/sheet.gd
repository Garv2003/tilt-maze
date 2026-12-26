extends ColorRect
## A pop-up: a solid tray that slides up over the dimmed screen. Used for pause,
## results and settings, so they all look and work alike.

const Ui := preload("res://shared/ui.gd")
const Settings := preload("res://shared/settings.gd")
const Mascot := preload("res://shared/mascot.gd")
const Switch := preload("res://shared/switch.gd")

const EDGE := 24.0
const WIDEST := 672.0
const SLIDE := 60.0
const FACE := 168.0  # the box that looks over the edge

signal dismissed  ## a tap beside the tray, for those who want to close it

var first: Button  # what Enter or a gamepad presses

var _tray := PanelContainer.new()
var _list := VBoxContainer.new()


## Tests set this to have pop-ups at once.
static var hurry := false


## Call once, after adding this to the tree. `wait` seconds pass before it shows,
## to let the end of a game sink in.
func open(tint: Color, headline: String, wait := 0.0) -> void:
	color = Color(0, 0, 0, 0.6)
	accessibility_name = headline
	get_viewport().gui_focus_changed.connect(_keep_focus)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view := get_viewport_rect().size
	var inset := Ui.insets(get_viewport())
	var look := Ui.box(tint, Color.BLACK, 0, 36)
	look.set_content_margin_all(32)
	look.content_margin_top = 24
	_tray.add_theme_stylebox_override("panel", look)
	_tray.custom_minimum_size.x = minf(view.x - EDGE * 2.0, WIDEST)
	# At the thumb on a phone, in the middle of a wide window.
	var wide := view.x > 900.0
	var down := 0.5 if wide else 1.0
	_tray.anchor_left = 0.5
	_tray.anchor_right = 0.5
	_tray.anchor_top = down
	_tray.anchor_bottom = down
	_tray.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tray.grow_vertical = Control.GROW_DIRECTION_BOTH if wide else Control.GROW_DIRECTION_BEGIN
	add_child(_tray)
	_list.add_theme_constant_override("separation", 16)
	_tray.add_child(_list)
	text(headline, 60)
	var rest := 0.0 if wide else -EDGE - inset.size.y
	if hurry:
		wait = 0.0
	if Settings.effects or wait > 0.0:
		modulate.a = 0.0
		var move := create_tween()
		move.tween_interval(wait)
		move.set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		move.chain().tween_property(self, "modulate:a", 1.0, 0.12)
		move.tween_method(_put, rest + SLIDE, rest, 0.22)
		_put(rest + SLIDE)
	else:
		_put(rest)


## Tab and the arrows stay inside while this is open.
func _keep_focus(node: Control) -> void:
	if first != null and is_inside_tree() and not is_queued_for_deletion() and not is_ancestor_of(node):
		first.grab_focus.call_deferred()


## The smiling box looks over the edge of the tray.
func face(mood: int, wait := 0.0) -> void:
	var box := Mascot.new(FACE)
	box.mood = mood
	add_child(box)
	move_child(box, 0)
	var stand := func() -> void:
		box.position = Vector2(_tray.position.x + (_tray.size.x - FACE) / 2.0, _tray.position.y - FACE * 0.77)
	_tray.item_rect_changed.connect(stand)
	stand.call()
	if Settings.effects and mood == Mascot.Mood.BEAMING:
		create_tween().tween_callback(box.hop).set_delay(wait + 0.2)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		dismissed.emit()


func _put(y: float) -> void:
	_tray.offset_top = y
	_tray.offset_bottom = y


func text(words: String, size: int, alpha := 1.0) -> Label:
	var node := Ui.label(words, size)
	node.add_theme_color_override("font_color", Color(0, 0, 0, alpha))
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(node)
	return node


## A line of buttons sharing the width. Each choice is [text, what to call].
func buttons(choices: Array, kind := Ui.Kind.INK) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_list.add_child(row)
	for choice in choices:
		var button := Ui.button(choice[0], kind)
		button.custom_minimum_size.x = 0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(choice[1])
		row.add_child(button)
		if first == null:
			first = button


## On and off switches for the named settings, `across` in a line.
func switches(names: Array, across: int, changed: Callable) -> void:
	names = names.filter(func(item: Array) -> bool: return Settings.usable(item[0]))
	var grid := GridContainer.new()
	grid.columns = mini(across, names.size())
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 0)
	_list.add_child(grid)
	var values: GDScript = Settings
	for item in names:
		var row := Switch.new(item[1], values.get(item[0]))
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.pressed.connect(func() -> void:
			values.set(item[0], not values.get(item[0]))
			Settings.store()
			row.turn(values.get(item[0]))
			changed.call())
		grid.add_child(row)
