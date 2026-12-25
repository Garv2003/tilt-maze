extends CanvasLayer
## Home screen: a box of games. Each category is a solid tray of one colour with
## its games set into it.

signal chosen(id: String)

const Ui := preload("res://shared/ui.gd")
const Save := preload("res://shared/save.gd")
const Settings := preload("res://shared/settings.gd")
const Sfx := preload("res://shared/sfx.gd")
const Registry := preload("res://games/registry.gd")
const Sheet := preload("res://shared/sheet.gd")

const MARGIN := 24
const PAD := 20
const GAP := 14
const PICTURE := 201.0
const FEW := 6  # games a tray shows until it is opened
const TRAY := PICTURE * 3 + GAP * 2 + PAD * 2  # three pictures across
const TOGGLES := [
	["sound", "Sound"], ["vibration", "Vibration"], ["effects", "Shake and sparks"],
	["use_tilt", "Tilt to steer"], ["show_fps", "Show frame rate"],
]
## Ways to narrow the list: name, fewest and most players that must fit.
const FILTERS := [["All games", 0, 0], ["1 player", 1, 1], ["2 players", 2, 2], ["Group", 3, 99]]

var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _trays := GridContainer.new()
var _hero := PanelContainer.new()
var _hero_picture := TextureRect.new()
var _hero_name := Ui.label("", 52)
var _hero_best := Ui.label("", 30)
var _hero_id := ""
var _filter := 0
var _chips := HBoxContainer.new()
var _open := {}  # trays showing all their games
var _parts := {}  # category: {tray, grid, more}
var _bests := {}  # id: the label under its card
var _opener: Button
var _settings: Sheet
var _options := Ui.button("Settings", Ui.Kind.OUTLINE)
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
	top.add_theme_constant_override("separation", 16)
	var mark := TextureRect.new()
	mark.texture = preload("res://assets/mark.png")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(104, 104)
	top.add_child(mark)
	var name_label := Ui.label("Jubako", 88)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(name_label)
	var options := _options
	options.custom_minimum_size = Vector2(190, Ui.TOUCH)
	options.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	options.pressed.connect(_open_settings)
	top.add_child(options)

	_make_hero()
	_make_filters()
	_trays.add_theme_constant_override("h_separation", 22)
	_trays.add_theme_constant_override("v_separation", 22)
	_list.add_child(_trays)
	for entry in Registry.LIST:
		if not _parts.has(entry[2]):
			_tray(entry[2])
	_fill_all()
	_space(50)
	refresh()
	_fit()
	get_viewport().size_changed.connect(_fit)


func _space(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	_list.add_child(gap)


## The next thing to play, big enough to hit without looking.
func _make_hero() -> void:
	_list.add_child(_hero)
	_hero.custom_minimum_size.x = TRAY
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	_hero.add_child(row)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.custom_minimum_size = Vector2(230, 230)
	row.add_child(back)
	_hero_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.add_child(_hero_picture)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 0)
	row.add_child(side)
	for line in [_hero_name, _hero_best]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.add_theme_color_override("font_color", Color.BLACK)
		side.add_child(line)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(push)
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", GAP)
	side.add_child(both)
	var play := Ui.button("Play", Ui.Kind.DARK)
	var surprise := Ui.button("Surprise me", Ui.Kind.INK)
	for button in [play, surprise]:
		button.custom_minimum_size = Vector2(150 if button == play else 212, 100)
		both.add_child(button)
	surprise.add_theme_font_size_override("font_size", 32)
	play.pressed.connect(func() -> void: _choose(_hero_id))
	surprise.pressed.connect(_surprise)
	_opener = play


func _fits(entry: Array, filter: int) -> bool:
	var need: Array = FILTERS[filter]
	var fits: Array = Registry.players(entry)
	return filter == 0 or fits[0] <= need[2] and fits[1] >= need[1]


func _make_filters() -> void:
	var row := _chips
	row.add_theme_constant_override("separation", 16)
	_list.add_child(row)
	var chips: Array[Button] = []
	for i in FILTERS.size():
		if not Registry.LIST.any(func(entry: Array) -> bool: return _fits(entry, i)):
			continue
		var chip := Ui.button(FILTERS[i][0], Ui.Kind.PLAIN if i == _filter else Ui.Kind.OUTLINE)
		chip.custom_minimum_size = Vector2(156, Ui.TOUCH)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 30)
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(chip)
		chips.append(chip)
		chip.accessibility_name = FILTERS[i][0] + (", chosen" if i == _filter else "")
		chip.pressed.connect(func() -> void:
			_filter = i
			_sfx.play("tap")
			for other in chips:
				Ui.style(other, Ui.Kind.PLAIN if other == chip else Ui.Kind.OUTLINE)
				other.accessibility_name = other.text + (", chosen" if other == chip else "")
			_fill_all())


func _tray(group: String) -> void:
	var tray := PanelContainer.new()
	tray.custom_minimum_size.x = TRAY
	tray.size_flags_vertical = Control.SIZE_FILL
	tray.mouse_filter = Control.MOUSE_FILTER_PASS
	tray.add_theme_stylebox_override("panel", _tray_box(group, 10))
	_trays.add_child(tray)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 6)
	tray.add_child(inside)
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = Ui.TOUCH + 8.0
	inside.add_child(head)
	var title := Ui.label(group, 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color.BLACK)
	head.add_child(title)
	var more := Ui.button("", Ui.Kind.INK)
	more.custom_minimum_size = Vector2(170, Ui.TOUCH)
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	more.add_theme_font_size_override("font_size", 28)
	more.mouse_filter = Control.MOUSE_FILTER_PASS
	more.pressed.connect(func() -> void:
		_open[group] = not _open.get(group, false)
		_sfx.play("tap")
		_fill(group, Save.all()))
	head.add_child(more)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	inside.add_child(grid)
	_parts[group] = {"tray": tray, "grid": grid, "more": more}


func _tray_box(group: String, top: int) -> StyleBoxFlat:
	var box := Ui.box(Registry.GROUPS[group][0], Color.BLACK, 0, 30)
	box.set_content_margin_all(PAD)
	box.content_margin_top = top
	return box


func _fill_all() -> void:
	var saved := Save.all()
	for group in _parts:
		_fill(group, saved)


## Only the cards on show exist, so a long list costs nothing.
func _fill(group: String, saved: Dictionary) -> void:
	var part: Dictionary = _parts[group]
	for card in part.grid.get_children():
		part.grid.remove_child(card)
		card.queue_free()
	var fitting := Registry.LIST.filter(func(entry: Array) -> bool: return entry[2] == group and _fits(entry, _filter))
	for entry in Registry.LIST:
		if entry[2] == group:
			_bests.erase(entry[0])
	part.tray.visible = not fitting.is_empty()
	part.more.visible = fitting.size() > FEW
	var open: bool = _open.get(group, false)
	part.more.text = "Show less" if open else "All %d" % fitting.size()
	part.more.accessibility_name = "%s %s games" % ["Show fewer" if open else "Show all %d" % fitting.size(), group]
	for entry in fitting if open else fitting.slice(0, FEW):
		part.grid.add_child(_card(entry))
		_show_best(entry[0], saved)


func _card(entry: Array) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(PICTURE, PICTURE + 80)
	card.mouse_filter = Control.MOUSE_FILTER_PASS  # lets a drag scroll the list
	for state in ["normal", "hover", "pressed"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := Ui.box(Color.TRANSPARENT, Color.BLACK, 6, 8)
	focus.set_expand_margin_all(8)
	card.add_theme_stylebox_override("focus", focus)
	card.pressed.connect(func() -> void:
		_opener = card
		_choose(entry[0]))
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
	for spec in [[entry[1], 30, PICTURE + 2, 1.0], ["", 28, PICTURE + 37, 0.75]]:
		var line := Ui.label(spec[0], spec[1])
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.position = Vector2(0, spec[2])
		line.add_theme_color_override("font_color", Color(0, 0, 0, spec[3]))
		card.add_child(line)
		lines.append(line)
	_bests[entry[0]] = lines[1]
	return card


## One column of trays on a phone, more on tablets and desktops.
func _fit() -> void:
	var inset := Ui.insets(get_viewport())
	_scroll.offset_top = inset.position.y
	_scroll.offset_bottom = -inset.size.y
	var width := get_viewport().get_visible_rect().size.x - MARGIN * 2
	_trays.columns = clampi(int((width + 22) / (TRAY + 22)), 1, 4)
	for part: Control in [_hero, _chips]:
		part.size_flags_horizontal = Control.SIZE_FILL if _trays.columns == 1 else Control.SIZE_SHRINK_BEGIN


func _best_text(id: String, saved: Dictionary) -> String:
	return Registry.entry(id)[3] % saved[id] if saved.get(id, 0) > 0 else "New"


func _show_best(id: String, saved: Dictionary) -> void:
	_bests[id].text = _best_text(id, saved)
	_bests[id].get_parent().accessibility_name = "%s, %s" % [Registry.entry(id)[1], _bests[id].text]


func refresh() -> void:
	var saved := Save.all()
	for id in _bests:
		_show_best(id, saved)
	_hero_id = Settings.last_game if Settings.last_game in Registry.ids() else "stack"
	var entry := Registry.entry(_hero_id)
	_hero.add_theme_stylebox_override("panel", _tray_box(entry[2], PAD))
	_hero_picture.texture = load(Registry.thumb_path(_hero_id))
	_hero_name.text = entry[1]
	_hero_best.text = _best_text(_hero_id, saved) if Settings.last_game != "" else "Start here"
	if is_instance_valid(_opener) and _opener.is_inside_tree():
		_opener.grab_focus.call_deferred(true)


func _choose(id: String) -> void:
	_sfx.play("open")
	Settings.last_game = id
	Settings.store()
	chosen.emit(id)


## Games not played yet come first, so none gets lost in the list.
func _surprise() -> void:
	var saved := Save.all()
	var ids: Array = Registry.LIST.filter(_fits.bind(_filter)).map(func(entry: Array) -> String: return entry[0])
	if ids.size() > 1:
		ids.erase(Settings.last_game)
	var fresh := ids.filter(func(id: String) -> bool: return saved.get(id, 0) == 0)
	_choose((ids if fresh.is_empty() else fresh).pick_random())


func _open_settings() -> void:
	if _settings != null:
		return
	_sfx.play("open")
	_settings = Sheet.new()
	add_child(_settings)
	_settings.open(Color.WHITE, "Settings")
	_settings.switches(TOGGLES, 1, _sfx.play.bind("tap"))
	_settings.buttons([["Done", close_settings]], Ui.Kind.DARK)
	_settings.dismissed.connect(close_settings)
	_settings.first.grab_focus(true)


## Returns false when there was nothing to close.
func close_settings() -> bool:
	if _settings == null:
		return false
	_sfx.play("back")
	_settings.queue_free()
	_settings = null
	_options.grab_focus(true)
	return true
