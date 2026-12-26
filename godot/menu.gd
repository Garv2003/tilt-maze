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
const Mascot := preload("res://shared/mascot.gd")

const MARGIN := 24
const PAD := 20
const GAP := 14
const PICTURE := 201.0
const FEW := 6  # games a tray shows until it is opened
const TRAY := PICTURE * 3 + GAP * 2 + PAD * 2  # three pictures across
const TOGGLES := [
	["sound", "Sound"], ["vibration", "Vibration"], ["use_tilt", "Tilt to steer"],
	["effects", "Movement and sparks"], ["show_fps", "Show frame rate"],
]
const TABS := 124.0  # height of the strip that jumps to a tray
const DARK := Color(0.15, 0.15, 0.15)
## Easy to understand at once, for somebody who has played nothing yet.
const FIRST := ["ludo", "one_more_room", "munch_maze", "spot_kick", "carrom", "two_flippers", "tippy_plate",
	"brick_breaker", "crossroads", "hand_cricket", "you_cut", "one_line_each", "long_rope"]
const ROUND := "shader_type canvas_item;
const float R = 0.09;
void fragment() {
	vec2 p = abs(UV - 0.5) - (0.5 - R);
	COLOR.a *= 1.0 - smoothstep(-0.007, 0.004, length(max(p, 0.0)) - R);
}"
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
var _play: Button
var _settings: Sheet
var _options := Ui.button("", Ui.Kind.OUTLINE)
var mark := Mascot.new(104.0)
var _first := GridContainer.new()  # the hero and what was played lately
var _hero_back := ColorRect.new()
var _hero_buttons := GridContainer.new()
var _lately := PanelContainer.new()
var _lately_title := Ui.label("", 40)
var _lately_grid := GridContainer.new()
var _bar := ColorRect.new()
var _tab_scroll := ScrollContainer.new()
var _tabs := {}  # category: its button in the strip
var _now := ""  # the tray in view
var _jump: Tween
var _rounded := ShaderMaterial.new()
var _sfx := Sfx.new()


func _ready() -> void:
	Settings.load_once()
	add_child(_sfx)
	_rounded.shader = Shader.new()
	_rounded.shader.code = ROUND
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
	top.add_child(mark)
	var name_label := Ui.label("Jubako", 88)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(name_label)
	var options := _options
	options.custom_minimum_size = Vector2(Ui.TOUCH, Ui.TOUCH)
	options.accessibility_name = "Settings"
	options.tooltip_text = "Settings"
	options.draw.connect(_draw_sliders.bind(options))
	options.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	options.pressed.connect(_open_settings)
	top.add_child(options)

	_make_filters()
	_first.add_theme_constant_override("h_separation", 22)
	_first.add_theme_constant_override("v_separation", 22)
	_list.add_child(_first)
	_make_hero()
	_make_lately()
	_trays.add_theme_constant_override("h_separation", 22)
	_trays.add_theme_constant_override("v_separation", 22)
	_list.add_child(_trays)
	for entry in Registry.LIST:
		if not _parts.has(entry[2]):
			_tray(entry[2])
	_fill_all()
	_make_tabs()
	_space(24)
	refresh()
	_fit()
	get_viewport().size_changed.connect(_fit)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_to: float) -> void: _see_where())
	_see_where.call_deferred()
	var blinks := Timer.new()
	blinks.wait_time = 6.0
	blinks.timeout.connect(mark.blink)
	add_child(blinks)
	blinks.start()


## Two sliders, the sign for settings, drawn like the pause bars in the games.
func _draw_sliders(on: Button) -> void:
	var middle := on.size / 2.0
	for i in 2:
		var y := middle.y + (i - 0.5) * 28.0
		var knob := middle.x + (12.0 if i == 0 else -12.0)
		on.draw_line(Vector2(middle.x - 24, y), Vector2(middle.x + 24, y), Color.WHITE, 6.0)
		on.draw_circle(Vector2(knob, y), 11.0, Color.WHITE, true, -1.0, true)
		on.draw_circle(Vector2(knob, y), 5.0, Color.BLACK, true, -1.0, true)


## A strip at the thumb with one tab for each tray, to reach any of them at once.
func _make_tabs() -> void:
	_bar.color = Color.BLACK
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	add_child(_bar)
	_tab_scroll.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tab_scroll.offset_top = 14
	_tab_scroll.offset_bottom = TABS
	_tab_scroll.offset_left = MARGIN
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_tab_scroll.follow_focus = true
	_bar.add_child(_tab_scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_tab_scroll.add_child(row)
	for group in _parts:
		var tab := Button.new()
		tab.text = group
		tab.custom_minimum_size = Vector2(118, Ui.TOUCH)
		tab.mouse_filter = Control.MOUSE_FILTER_PASS
		tab.add_theme_font_size_override("font_size", 30)
		tab.pressed.connect(func() -> void:
			_sfx.play("tap")
			_go_to(group))
		row.add_child(tab)
		_tabs[group] = tab
		_paint_tab(group, false)


func _paint_tab(group: String, here: bool) -> void:
	var tint: Color = Registry.GROUPS[group][0]
	var tab: Button = _tabs[group]
	for state in ["normal", "hover", "pressed"]:
		var look := Ui.box(tint if here else DARK.lightened(0.1) if state == "hover" else DARK, Color.BLACK, 0, 24)
		look.content_margin_left = 24
		look.content_margin_right = 24
		tab.add_theme_stylebox_override(state, look)
	var focus := Ui.box(Color.TRANSPARENT, Color.WHITE, 5, 24)
	focus.draw_center = false
	tab.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		tab.add_theme_color_override(state, Color.BLACK if here else tint)
	tab.accessibility_name = "%s games%s" % [group, ", in view" if here else ""]


func _top_of(group: String) -> float:
	return _trays.position.y + _parts[group].tray.position.y


func _go_to(group: String) -> void:
	if _jump != null:
		_jump.kill()
	var to := int(maxf(0.0, _top_of(group) - 14.0))
	_light(group)
	if not Settings.effects:
		_scroll.scroll_vertical = to
		_light(group)
		return
	_jump = create_tween()
	_jump.tween_property(_scroll, "scroll_vertical", to, 0.32).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	# The last trays cannot reach the top, so say again which was asked for.
	_jump.tween_callback(func() -> void:
		_jump = null
		_light(group))


## The tab of the tray nearest the top lights up while the list is scrolled.
func _see_where() -> void:
	if _jump != null and _jump.is_running():
		return
	var line := _scroll.scroll_vertical + _scroll.size.y * 0.35
	var found := ""
	for group in _parts:
		if _parts[group].tray.visible and (found == "" or _top_of(group) <= line and _top_of(group) > _top_of(found)):
			found = group
	if found != "" and _top_of(found) > line:
		found = ""
	_light(found)


func _light(group: String) -> void:
	if group == _now:
		return
	if _now != "":
		_paint_tab(_now, false)
	_now = group
	if group != "":
		_paint_tab(group, true)
		_tab_scroll.ensure_control_visible(_tabs[group])


## Beside the hero on a wide screen and under it on a phone.
func _make_lately() -> void:
	_first.add_child(_lately)
	var look := Ui.box(DARK, Color.BLACK, 0, 30)
	look.set_content_margin_all(PAD)
	look.content_margin_top = 12
	_lately.add_theme_stylebox_override("panel", look)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 10)
	_lately.add_child(inside)
	_lately_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	inside.add_child(_lately_title)
	_lately_grid.add_theme_constant_override("h_separation", GAP)
	inside.add_child(_lately_grid)


func _fill_lately(saved: Dictionary) -> void:
	for card in _lately_grid.get_children():
		_lately_grid.remove_child(card)
		card.queue_free()
	var room := 3 if _trays.columns < 3 else (_trays.columns - 1) * 3
	var fits := func(id: String) -> bool:
		return id != _hero_id and id in Registry.ids() and _fits(Registry.entry(id), _filter)
	var ids: Array = Settings.recent.filter(fits)
	var known := ids.size() >= 3
	_lately_title.text = "Played lately" if known else "Good to start with"
	if not known:
		ids = FIRST.filter(fits)
	_lately.visible = not ids.is_empty()
	_lately_grid.columns = room
	for id in ids.slice(0, room):
		var entry := Registry.entry(id)
		var card := _card(entry, Color.WHITE)
		_lately_grid.add_child(card)
		card.get_meta("best").text = _best_text(id, saved)
		card.accessibility_name = "%s, %s" % [entry[1], _best_text(id, saved)]


func _space(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	_list.add_child(gap)


## The next thing to play, big enough to hit without looking.
func _make_hero() -> void:
	_first.add_child(_hero)
	_hero.custom_minimum_size.x = TRAY
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	_hero.add_child(row)
	var back := _hero_back
	back.color = Color.BLACK
	back.material = _rounded
	_hero_picture.material = _rounded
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
	var both := _hero_buttons
	both.columns = 2
	both.add_theme_constant_override("h_separation", GAP)
	both.add_theme_constant_override("v_separation", GAP)
	side.add_child(both)
	var play := Ui.button("Play", Ui.Kind.DARK)
	var surprise := Ui.button("Surprise me", Ui.Kind.INK)
	for button in [play, surprise]:
		button.custom_minimum_size = Vector2(150 if button == play else 212, 100)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(button)
	surprise.add_theme_font_size_override("font_size", 32)
	play.pressed.connect(func() -> void: _choose(_hero_id))
	surprise.pressed.connect(_surprise)
	_opener = play
	_play = play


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
			_fill_all()
			_fill_lately(Save.all()))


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
	if _tabs.has(group):
		_tabs[group].visible = part.tray.visible
	part.more.visible = fitting.size() > FEW
	var open: bool = _open.get(group, false)
	part.more.text = "Show less" if open else "All %d" % fitting.size()
	part.more.accessibility_name = "%s %s games" % ["Show fewer" if open else "Show all %d" % fitting.size(), group]
	for entry in fitting if open else fitting.slice(0, FEW):
		var card := _card(entry)
		part.grid.add_child(card)
		_bests[entry[0]] = card.get_meta("best")
		_show_best(entry[0], saved)


func _card(entry: Array, ink := Color.BLACK) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(PICTURE, PICTURE + 80)
	card.mouse_filter = Control.MOUSE_FILTER_PASS  # lets a drag scroll the list
	for state in ["normal", "hover", "pressed"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := Ui.box(Color.TRANSPARENT, ink, 6, 24)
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
	picture.material = _rounded
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = picture.size
	back.material = _rounded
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
		line.add_theme_color_override("font_color", Color(ink, spec[3]))
		card.add_child(line)
		lines.append(line)
	card.set_meta("best", lines[1])
	return card


## One column of trays on a phone, more on tablets and desktops.
func _fit() -> void:
	var inset := Ui.insets(get_viewport())
	_scroll.offset_top = inset.position.y
	_scroll.offset_bottom = -inset.size.y - TABS
	_bar.offset_top = -inset.size.y - TABS
	_bar.offset_bottom = 0.0
	var width := get_viewport().get_visible_rect().size.x - MARGIN * 2
	_trays.columns = clampi(int((width + 22) / (TRAY + 22)), 1, 4)
	_chips.size_flags_horizontal = Control.SIZE_FILL if _trays.columns == 1 else Control.SIZE_SHRINK_BEGIN
	# With room beside it the hero is as tall as its neighbour, picture and all.
	var beside := _trays.columns > 1
	_first.columns = 2 if beside else 1
	_hero_back.custom_minimum_size = Vector2(334, 334) if beside else Vector2(230, 230)
	_hero_buttons.columns = 1 if beside else 2
	_lately.custom_minimum_size.x = TRAY if _trays.columns < 3 else (TRAY + 22) * (_trays.columns - 1) - 22
	_fill_lately(Save.all())
	# The strip starts where the trays start.
	var trays := _trays.columns * (TRAY + 22.0) - 22.0
	_tab_scroll.offset_left = MARGIN + maxf(0.0, (width - trays) / 2.0)


func _best_text(id: String, saved: Dictionary) -> String:
	return Registry.entry(id)[3] % saved[id] if saved.get(id, 0) > 0 else _who(Registry.entry(id))


## How many can play, which helps more than nothing before the first go.
func _who(entry: Array) -> String:
	var fits: Array = Registry.players(entry)
	if fits[1] <= 1:
		return "1 player"
	return "%d-%d players" % fits if fits[0] < fits[1] else "%d players" % fits[0]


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
	_fill_lately(saved)
	if is_instance_valid(_opener) and _opener.is_inside_tree():
		_opener.grab_focus.call_deferred(true)
	else:
		_play.grab_focus.call_deferred(true)


func _choose(id: String) -> void:
	_sfx.play("open")
	Settings.opened(id)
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
	_settings.open(Color("f2eee4"), "Settings")
	_settings.face(Mascot.Mood.HAPPY)
	_settings.switches(TOGGLES, 1, _sfx.play.bind("tap"))
	var saved := Save.all()
	var tried: int = Registry.ids().filter(func(id: String) -> bool: return saved.get(id, 0) > 0).size()
	_settings.text("%d of %d games have a score" % [tried, Registry.LIST.size()], 28, 0.7)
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
