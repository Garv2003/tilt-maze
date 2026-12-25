extends Node2D
## Tilt Maze: roll the marble to the ring without dropping into a pit.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Tilt := preload("res://shared/tilt.gd")
const Save := preload("res://shared/save.gd")
const Level := preload("res://games/maze/level.gd")
const Marble := preload("res://games/maze/physics.gd")

const FRAME := 14.0
const REST := 0.2  # wall height while level, in cells
const LEAN := 0.28  # how far the tops slide at full tilt, in cells
const COUNTDOWN := 1.95
const DEATH_PAUSE := 0.48
const WALL_HIT_FELT := 4.0
const WALL_HIT_GAP := 0.16

enum Phase { COUNTDOWN, PLAYING, DEAD, WON }

var level_index := 0
var phase := Phase.COUNTDOWN
var marble := Marble.new()

var _levels := Level.load_all()
var _level: Level
var _tilt := Tilt.new()
var _smooth := Vector2.ZERO
var _hud := Ui.Hud.new()
var _next := Ui.button("NEXT LEVEL")
var _again := Ui.button("PLAY AGAIN")
var _sheet := CanvasLayer.new()
var _timer := 0.0
var _run := 0.0
var _falls := 0
var _last_hit := -1.0
var _sounds := {}
var _box := StyleBoxFlat.new()


func _ready() -> void:
	add_child(_tilt)
	_hud.back.connect(func() -> void: exit_requested.emit())
	add_child(_hud)
	for cue in ["win", "fall"]:
		var player := AudioStreamPlayer.new()
		player.stream = load("res://assets/sounds/%s.wav" % cue)
		add_child(player)
		_sounds[cue] = player

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.85)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(shade)
	_hud.layer = 2  # keeps BACK and the result above the shade

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 20)
	centre.add_child(list)
	_sheet.add_child(centre)
	add_child(_sheet)
	list.add_child(_next)
	list.add_child(_again)
	_next.pressed.connect(func() -> void: start_level((level_index + 1) % _levels.size()))
	_again.pressed.connect(func() -> void: start_level(level_index))
	start_level(Save.best("maze") % _levels.size())


func start_level(index: int) -> void:
	level_index = index
	_level = Level.new(_levels[index])
	_hud.title.text = _level.name.to_upper()
	_sheet.hide()
	_run = 0.0
	_falls = 0
	_last_hit = -1.0
	_timer = COUNTDOWN
	phase = Phase.COUNTDOWN
	_place_marble()


func _place_marble() -> void:
	marble.pos = _level.start
	marble.vel = Vector2.ZERO


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	_smooth += (_tilt.value - _smooth) * minf(1.0, dt * 12.0)
	match phase:
		Phase.COUNTDOWN:
			_timer -= delta
			_hud.message.text = str(ceili(_timer / COUNTDOWN * 3.0))
			if _timer <= 0.0:
				_tilt.calibrate()
				_smooth = Vector2.ZERO
				phase = Phase.PLAYING
		Phase.PLAYING:
			_run += delta
			_play(dt)
		Phase.DEAD:
			_run += delta
			_timer -= delta
			if _timer <= 0.0:
				_place_marble()
				phase = Phase.PLAYING
	queue_redraw()


func _play(dt: float) -> void:
	_hud.message.text = "%.1f" % _run
	var knock := marble.step_frame(_level.walls, _smooth, dt)
	if knock > WALL_HIT_FELT and _run - _last_hit > WALL_HIT_GAP:
		_last_hit = _run
		Input.vibrate_handheld(12)
	if _level.fell(marble.pos):
		_falls += 1
		_timer = DEATH_PAUSE
		phase = Phase.DEAD
		_sounds.fall.play()
		Input.vibrate_handheld(60)
	elif _level.won(marble.pos):
		phase = Phase.WON
		Save.submit("maze", level_index + 1)
		_sounds.win.play()
		_hud.message.text = "%.1fs   %s" % [_run, "*".repeat(stars(_run, _falls, _level.par))]
		_sheet.show()


## Three stars: inside par with no falls. Two: within half as long again.
static func stars(seconds: float, falls: int, par: float) -> int:
	if seconds <= par and falls == 0:
		return 3
	return 2 if seconds <= par * 1.5 else 1


func _draw() -> void:
	# The outer ring of cells is the frame, so only the inside is drawn.
	var view := get_viewport_rect().size
	var inner := Vector2(_level.size - Vector2i(2, 2))
	var cell := minf((view.x - 90.0) / inner.x, (view.y - 420.0) / inner.y)
	var origin := (view - inner * cell) / 2.0 - Vector2(cell, cell)
	var area := Rect2(origin + Vector2(cell, cell), inner * cell)
	var lift := -Vector2(_smooth.x * LEAN, REST + _smooth.y * LEAN) * cell
	var sink := -lift * 0.4

	_rounded(area.grow(FRAME), cell * 0.5, 2, false)
	for hole in _level.holes:
		draw_circle(origin + hole * cell + sink, Level.HOLE_RADIUS * cell, Color.WHITE, false, 3.0, true)
	var goal := origin + _level.goal * cell
	var pulse := 0.41 + 0.11 * sin(Time.get_ticks_msec() / 480.0)
	draw_circle(goal, Level.GOAL_RADIUS * cell, Color.WHITE, false, 3.0, true)
	draw_circle(goal, Level.GOAL_RADIUS * cell * pulse, Color.WHITE, true, -1.0, true)

	var tops: Array[Rect2] = []
	for wall in _level.walls:
		var seen := Rect2(origin + wall.position * cell, wall.size * cell).intersection(area)
		if seen.has_area():
			tops.append(seen)
			_rounded(seen, cell * 0.12, 2, false)

	for top in tops:
		top.position += lift
		_rounded(top, cell * 0.12, 0, true)
	var raised := area.grow(FRAME)
	raised.position += lift
	_rounded(raised, cell * 0.45, int(FRAME), false)

	# Last, so a raised wall never hides the marble. The black edge keeps it
	# readable against white.
	if phase != Phase.DEAD:
		var at := origin + marble.pos * cell
		draw_circle(at, Marble.RADIUS * cell + 3.0, Color.BLACK, true, -1.0, true)
		draw_circle(at, Marble.RADIUS * cell, Color.WHITE, true, -1.0, true)
		draw_circle(at, Marble.RADIUS * cell * 0.62, Color.BLACK, false, 3.0, true)


func _rounded(rect: Rect2, radius: float, border: int, filled: bool) -> void:
	_box.bg_color = Color.WHITE
	_box.border_color = Color.WHITE
	_box.draw_center = filled
	_box.set_border_width_all(border)
	_box.set_corner_radius_all(int(radius))
	draw_style_box(_box, rect)
