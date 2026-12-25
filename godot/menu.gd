extends CanvasLayer
## Home screen: a box of games. Each category is a solid tray of one colour with
## its games set into it.

signal chosen(id: String)

const Ui := preload("res://shared/ui.gd")
const Save := preload("res://shared/save.gd")
const Settings := preload("res://shared/settings.gd")
const Sfx := preload("res://shared/sfx.gd")
const Registry := preload("res://games/registry.gd")

const MARGIN := 24
const PAD := 20
const GAP := 14
const PICTURE := 201.0
const TRAY := PICTURE * 3 + GAP * 2 + PAD * 2  # three pictures across
const TOGGLES := [
	["sound", "Sound"], ["vibration", "Vibration"], ["effects", "Shake and sparks"],
	["use_tilt", "Tilt the phone to steer"], ["show_fps", "Show frame rate"],
]

var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _trays := GridContainer.new()
var _again := Ui.button("")
var _bests := {}
var _settings: Control
var _sfx := Sfx.new()


func _ready() -> void:
	Settings.load_once()
	add_child(_sfx)
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	add_child(_scroll)
	var centre := HBoxContainer.new()
	centre.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(centre)
	centre.add_child(_list)
	_list.add_theme_constant_override("separation", 22)

	_space(30)
	var top := HBoxContainer.new()
	_list.add_child(top)
	var name_label := Ui.label("Monobox", 88)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(name_label)
	var options := Ui.button("Settings", Ui.Kind.OUTLINE)
	options.custom_minimum_size = Vector2(190, 88)
	options.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	options.pressed.connect(_open_settings)
	top.add_child(options)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	_list.add_child(row)
	var surprise := Ui.button("Surprise me", Ui.Kind.OUTLINE)
	for button in [_again, surprise]:
		button.custom_minimum_size = Vector2(0, 100)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	_again.pressed.connect(func() -> void: _choose(Settings.last_game))
	surprise.pressed.connect(_surprise)

	_trays.add_theme_constant_override("h_separation", 22)
	_trays.add_theme_constant_override("v_separation", 22)
	_list.add_child(_trays)
	var grids := {}
	for entry in Registry.LIST:
		if not grids.has(entry[2]):
			grids[entry[2]] = _tray(entry[2])
		grids[entry[2]].add_child(_card(entry))
	_space(50)
	refresh()
	_fit()
	get_viewport().size_changed.connect(_fit)


func _space(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	_list.add_child(gap)


func _tray(group: String) -> GridContainer:
	var tray := PanelContainer.new()
	tray.custom_minimum_size.x = TRAY
	tray.size_flags_vertical = Control.SIZE_FILL
	tray.mouse_filter = Control.MOUSE_FILTER_PASS
	var box := Ui.box(Registry.GROUPS[group][0], Color.BLACK, 0, 30)
	box.set_content_margin_all(PAD)
	box.content_margin_top = 10
	tray.add_theme_stylebox_override("panel", box)
	_trays.add_child(tray)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 6)
	tray.add_child(inside)
	var title := Ui.label(group, 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_color_override("font_color", Color.BLACK)
	inside.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	inside.add_child(grid)
	return grid


func _card(entry: Array) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(PICTURE, PICTURE + 74)
	card.mouse_filter = Control.MOUSE_FILTER_PASS  # lets a drag scroll the list
	for state in ["normal", "hover", "pressed"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := Ui.box(Color.TRANSPARENT, Color.BLACK, 6, 8)
	focus.set_expand_margin_all(8)
	card.add_theme_stylebox_override("focus", focus)
	card.pressed.connect(func() -> void: _choose(entry[0]))
	# Pressing pushes the picture in, like a button in a tray.
	var picture := TextureRect.new()
	picture.size = Vector2(PICTURE, PICTURE)
	picture.pivot_offset = picture.size / 2.0
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = picture.size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(back)
	card.add_child(picture)
	card.button_down.connect(func() -> void: picture.scale = Vector2(0.92, 0.92))
	card.button_up.connect(func() -> void: picture.scale = Vector2.ONE)
	if ResourceLoader.exists(Registry.thumb_path(entry[0])):
		picture.texture = load(Registry.thumb_path(entry[0]))
	var lines: Array[Label] = []
	for spec in [[entry[1], 28, PICTURE + 2, 1.0], ["", 25, PICTURE + 34, 0.72]]:
		var line := Ui.label(spec[0], spec[1])
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.position = Vector2(0, spec[2])
		line.add_theme_color_override("font_color", Color(0, 0, 0, spec[3]))
		card.add_child(line)
		lines.append(line)
	_bests[entry[0]] = [lines[1], entry[3]]
	return card


## One column of trays on a phone, more on tablets and desktops.
func _fit() -> void:
	var inset := Ui.insets(get_viewport())
	_scroll.offset_top = inset.position.y
	_scroll.offset_bottom = -inset.size.y
	var width := get_viewport().get_visible_rect().size.x - MARGIN * 2
	_trays.columns = clampi(int((width + 22) / (TRAY + 22)), 1, 4)


func refresh() -> void:
	for id in _bests:
		var best := Save.best(id)
		_bests[id][0].text = _bests[id][1] % best if best > 0 else "Not played"
	_again.visible = Settings.last_game in Registry.ids()
	if _again.visible:
		_again.text = "Play %s" % Registry.entry(Settings.last_game)[1]


func _choose(id: String) -> void:
	_sfx.play("open")
	Settings.last_game = id
	Settings.store()
	chosen.emit(id)


## Games not played yet come first, so none gets lost in the list.
func _surprise() -> void:
	var ids := Registry.ids()
	ids.erase(Settings.last_game)
	var fresh := ids.filter(func(id: String) -> bool: return Save.best(id) == 0)
	_choose((ids if fresh.is_empty() else fresh).pick_random())


func _open_settings() -> void:
	if _settings != null:
		return
	_sfx.play("open")
	_settings = ColorRect.new()
	_settings.color = Color.BLACK
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.add_child(centre)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 18)
	centre.add_child(list)
	list.add_child(Ui.label("Settings", 64))
	for toggle in TOGGLES:
		var button := Ui.button("", Ui.Kind.OUTLINE)
		button.custom_minimum_size.x = 600
		var show := func() -> void:
			var on: bool = (Settings as GDScript).get(toggle[0])
			button.text = "%s: %s" % [toggle[1], "on" if on else "off"]
			Ui.style(button, Ui.Kind.PLAIN if on else Ui.Kind.OUTLINE)
		show.call()
		button.pressed.connect(func() -> void:
			(Settings as GDScript).set(toggle[0], not (Settings as GDScript).get(toggle[0]))
			Settings.store()
			_sfx.play("tap")
			show.call())
		list.add_child(button)
	var gap := Control.new()
	gap.custom_minimum_size.y = 16
	list.add_child(gap)
	var done := Ui.button("Done", Ui.Kind.ACCENT)
	done.custom_minimum_size.x = 600
	done.pressed.connect(close_settings)
	list.add_child(done)
	done.grab_focus(true)


## Returns false when there was nothing to close.
func close_settings() -> bool:
	if _settings == null:
		return false
	_sfx.play("back")
	_settings.queue_free()
	_settings = null
	return true
