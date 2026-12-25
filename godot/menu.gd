extends CanvasLayer
## Home screen: every game as a card, grouped by category, plus the settings.

signal chosen(id: String)

const Ui := preload("res://shared/ui.gd")
const Save := preload("res://shared/save.gd")
const Settings := preload("res://shared/settings.gd")
const Registry := preload("res://games/registry.gd")

const CARD := Vector2(206, 262)
const GAP := 16
const TOGGLES := [
	["sound", "SOUND"], ["vibration", "VIBRATION"], ["effects", "SHAKE AND SPARKS"],
	["use_tilt", "TILT TO STEER"], ["show_fps", "SHOW FPS"],
]

var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _grids: Array[GridContainer] = []
var _bests := {}
var _settings: Control
var _last := ""


func _ready() -> void:
	Settings.load_once()
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 20)
	_scroll.add_child(_list)

	_space(36)
	_list.add_child(Ui.label("MONOBOX", 80))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", GAP)
	_list.add_child(row)
	for item in [["SURPRISE ME", _surprise], ["SETTINGS", _open_settings]]:
		var button := Ui.button(item[0])
		button.custom_minimum_size = Vector2(290, 84)
		button.add_theme_font_size_override("font_size", 28)
		button.pressed.connect(item[1])
		row.add_child(button)

	var groups := {}
	for entry in Registry.LIST:
		if not groups.has(entry[2]):
			_space(12)
			_list.add_child(Ui.label(entry[2], 30, 0.8))
			var grid := GridContainer.new()
			grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			grid.add_theme_constant_override("h_separation", GAP)
			grid.add_theme_constant_override("v_separation", GAP)
			_list.add_child(grid)
			_grids.append(grid)
			groups[entry[2]] = grid
		groups[entry[2]].add_child(_card(entry))
	_space(60)
	refresh()
	_fit()
	get_viewport().size_changed.connect(_fit)


func _space(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	_list.add_child(gap)


func _card(entry: Array) -> Button:
	var card := Ui.button("")
	card.custom_minimum_size = CARD
	card.set_meta("id", entry[0])
	card.mouse_filter = Control.MOUSE_FILTER_PASS  # lets a drag scroll the list
	card.pressed.connect(func() -> void: _choose(entry[0]))
	var list := VBoxContainer.new()
	list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 9)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override("separation", 2)
	card.add_child(list)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(0, 176)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(Registry.thumb_path(entry[0])):
		picture.texture = load(Registry.thumb_path(entry[0]))
	list.add_child(picture)
	for size in [25, 23]:
		var line := Ui.label("", size)
		line.add_theme_color_override("font_color", Color.BLACK)
		list.add_child(line)
	list.get_child(1).text = entry[1]
	_bests[entry[0]] = [list.get_child(2), entry[3]]
	return card


## Columns follow the width: three on a phone, more on tablets and desktops.
func _fit() -> void:
	var inset := Ui.insets(get_viewport())
	_scroll.offset_top = inset.position.y
	_scroll.offset_bottom = -inset.size.y
	var width := get_viewport().get_visible_rect().size.x - 40.0
	var columns := clampi(int((width + GAP) / (CARD.x + GAP)), 2, 10)
	for grid in _grids:
		grid.columns = columns


func refresh() -> void:
	for id in _bests:
		var best := Save.best(id)
		_bests[id][0].text = _bests[id][1] % best if best > 0 else "NEW"


func _choose(id: String) -> void:
	_last = id
	chosen.emit(id)


func _surprise() -> void:
	var ids := Registry.ids()
	ids.erase(_last)
	_choose(ids.pick_random())


func _open_settings() -> void:
	if _settings != null:
		return
	_settings = ColorRect.new()
	_settings.color = Color(0, 0, 0, 0.94)
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.add_child(centre)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 20)
	centre.add_child(list)
	list.add_child(Ui.label("SETTINGS", 44))
	for toggle in TOGGLES:
		var button := Ui.button("")
		button.custom_minimum_size.x = 560
		var show := func() -> void:
			button.text = "%s   %s" % [toggle[1], "ON" if (Settings as GDScript).get(toggle[0]) else "OFF"]
		show.call()
		button.pressed.connect(func() -> void:
			(Settings as GDScript).set(toggle[0], not (Settings as GDScript).get(toggle[0]))
			Settings.store()
			show.call())
		list.add_child(button)
	var done := Ui.button("DONE")
	done.custom_minimum_size.x = 560
	done.pressed.connect(close_settings)
	list.add_child(done)
	done.grab_focus(true)


## Returns false when there was nothing to close.
func close_settings() -> bool:
	if _settings == null:
		return false
	_settings.queue_free()
	_settings = null
	return true
