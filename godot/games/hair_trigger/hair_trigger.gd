extends Node2D
## Hair Trigger: shapes come and go. Hit first when the solid coloured star
## appears. Hit anything else and the point goes to the other side.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")

const FIELD := Vector2(660, 980)
const NOTHING := -1
const STAR := 0
## The others, from easy to hard to tell from the star.
const CIRCLE := 1
const SQUARE := 2
const TRIANGLE := 3
const COLOUR_CIRCLE := 4
const EMPTY_STAR := 5
const COLOUR_SQUARE := 6
const CROSS := 7  # solid, coloured and pointed, but with four points
const SIZE := 150.0
const PATIENCE := 2.5  # seconds a star waits for somebody
const REST := 1.7

var rng := RandomNumberGenerator.new()
var over := false
var shown := NOTHING
var since := 0.0  # seconds since the last change
var rest := 0.0
var plan: Array[int] = []  # shapes still to come this round, the star last
var winner := -1

var hud := Hud.new()
var duel := Duel.new()
var _lasts := 1.0
var _rival_in := INF
var _times: Array[float] = [-1.0, -1.0]
var _note := ""
var _warned := false  # the first false start of a new player is free
var _turn := 0.0
var _pressed: Array[float] = [1.0, 1.0]
var _streak := 0


func _ready() -> void:
	hud.setup(self, "hair_trigger", "HAIR TRIGGER", "")
	duel.setup(self, hud, 5)
	restart()


func restart() -> void:
	over = false
	_warned = duel.two or duel.rival > 1
	_streak = 0
	duel.begin("TAP ONLY WHEN YOU SEE THE STAR")
	_deal()


func _deal() -> void:
	var played := duel.points[0] + duel.points[1]
	var tricky := mini(3 + int(duel.skill() * 5.0 + played * 0.5) + int(duel.two), CROSS)
	plan.clear()
	# The very first round shows one plain shape, then the star.
	var count := 1 if played == 0 and duel.rival == 1 else rng.randi_range(0, 3 + int(duel.skill() * 2.0))
	for i in count:
		var kind := rng.randi_range(1, tricky)
		if not plan.is_empty() and kind == plan[-1]:
			kind = kind % tricky + 1
		plan.append(kind)
	plan.append(STAR)
	rest = 0.0
	winner = -1
	_note = ""
	_times = [-1.0, -1.0]
	_hide(rng.randf_range(1.0, 2.0))


func _hide(seconds: float) -> void:
	shown = NOTHING
	since = 0.0
	_lasts = seconds
	_rival_in = INF


func _show(kind: int) -> void:
	shown = kind
	since = 0.0
	_turn = rng.randf_range(-0.3, 0.3)
	var skill := duel.skill()
	_lasts = PATIENCE if kind == STAR else rng.randf_range(0.75, 1.05) - skill * 0.25
	_rival_in = INF
	if kind == STAR:
		_rival_in = maxf(0.2, rng.randfn(lerpf(0.82, 0.25, sqrt(skill)), lerpf(0.17, 0.05, skill)))
	elif rng.randf() < 0.035 + kind * 0.008:
		# Rivals are fooled as well, mostly by the closest shapes.
		_rival_in = rng.randf_range(0.3, 0.6)
	# Every shape sounds the same, so the ear gives nothing away.
	hud.play("tick", 0.8)


func advance(delta: float) -> void:
	_pressed[0] += delta
	_pressed[1] += delta
	if over:
		return
	since += delta
	if rest > 0.0:
		rest -= delta
		if rest <= 0.0:
			if duel.done():
				over = true
				duel.finish()
			else:
				_deal()
		return
	if not duel.two and shown != NOTHING and since >= _rival_in:
		press(1)
		return
	if since < _lasts:
		return
	if shown == STAR:
		_note = "Nobody"
		rest = REST
		hud.play("tick", 0.5)
	elif shown == NOTHING:
		_show(plan.pop_front())
	else:
		_hide(rng.randf_range(0.4, 1.3))


## Side 0 is you, or the player below.
func press(side: int) -> void:
	if over or rest > 0.0:
		return
	_pressed[side] = 0.0
	if shown == STAR:
		_times[side] = since
		if side == 0 and not duel.two:
			_times[1] = _rival_in
		_note = ""
		_win(side)
		return
	if side == 0 and not _warned:
		_warned = true
		hud.show_hint("TOO SOON: WAIT FOR THE STAR", 3.0)
		hud.play("tick", 0.5)
		hud.shake(5)
		return
	_note = "Too soon"
	_win(1 - side)


func _win(side: int) -> void:
	winner = side
	rest = REST
	duel.point(side)
	var good := side == 0 or duel.two
	_streak = _streak + 1 if side == 0 else 0
	hud.play("great" if good else "bad", 1.0 + (_streak - 1) * 0.12 if side == 0 else 1.0)
	hud.buzz(30)
	hud.shake(7)
	hud.burst(to_screen(FIELD / 2.0), Ui.ACCENT if side == 0 else Color.WHITE, 26)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var side := duel.pressed_by(event)
	if side < 0 and not duel.two and event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and (event.physical_keycode in Duel.ARROWS or event.physical_keycode in Duel.LETTERS):
		side = 0
	if side >= 0:
		press(side)


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + at * field.size.x / FIELD.x


func _draw() -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position, 0.0, Vector2(by, by))
	var middle := FIELD / 2.0
	for side in 2:
		var half := Rect2(0, middle.y + 8.0 if side == 0 else 0.0, FIELD.x, middle.y - 8.0)
		var tone := Ui.ACCENT if side == 0 else Color.WHITE
		var won := rest > 0.0 and winner == side
		if won:
			draw_rect(half, tone)
		else:
			draw_rect(half.grow(-3.0), Color(0.6, 0.6, 0.6) if _pressed[side] < 0.12 else Ui.DIM, false, 6.0)
		var at := Vector2(middle.x, half.get_center().y + (105.0 if side == 0 else -105.0))
		var ink := Color.BLACK if won else Color.WHITE
		# The player above reads from the other end of the phone.
		var flip := duel.two and side == 1
		if rest > 0.0:
			if _times[side] >= 0.0:
				_text(at, "%.2f s" % _times[side], 72, ink, flip)
			elif _note == "Nobody":
				_text(at, "Too slow", 48, ink, flip)
			elif _note != "" and not won:
				_text(at, _note, 56, ink, flip)
			elif _note != "":
				_text(at, "Point", 56, ink, flip)
		else:
			# Your button: round below, square above.
			if side == 0:
				draw_circle(at, 58.0, tone, false, 8.0, true)
			else:
				draw_rect(Rect2(at - Vector2(50, 50), Vector2(100, 100)), tone, false, 8.0)
	# The stage.
	draw_circle(middle, SIZE + 46.0, Color.BLACK, true, -1.0, true)
	draw_circle(middle, SIZE + 38.0, Color.WHITE if shown != NOTHING else Ui.DIM, false, 6.0, true)
	if shown != NOTHING and not (rest > 0.0 and _note == "Nobody"):
		_shape(middle, shown, minf(1.0, 0.7 + since * 4.0))
	elif rest <= 0.0:
		draw_circle(middle, 10.0, Ui.DIM, true, -1.0, true)


func _shape(at: Vector2, kind: int, grow: float) -> void:
	var r := SIZE * grow
	match kind:
		STAR:
			draw_colored_polygon(_star(at, r, 5, 0.42), Ui.ACCENT)
		EMPTY_STAR:
			var line := _star(at, r * 0.96, 5, 0.42)
			line.append(line[0])
			draw_polyline(line, Color.WHITE, 12.0, true)
		CROSS:
			draw_colored_polygon(_star(at, r, 4, 0.42), Ui.ACCENT)
		CIRCLE, COLOUR_CIRCLE:
			draw_circle(at, r * 0.8, Color.WHITE if kind == CIRCLE else Ui.ACCENT, true, -1.0, true)
		TRIANGLE:
			draw_colored_polygon(_ring(at, r * 0.95, 3), Color.WHITE)
		_:
			draw_colored_polygon(_ring(at, r, 4), Color.WHITE if kind == SQUARE else Ui.ACCENT)


func _ring(at: Vector2, r: float, corners: int) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in corners:
		line.append(at + Vector2.UP.rotated(_turn + (TAU * i + (PI if corners == 4 else 0.0)) / corners) * r)
	return line


func _star(at: Vector2, r: float, points: int, inner: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in points * 2:
		line.append(at + Vector2.UP.rotated(_turn + PI * i / points) * r * (1.0 if i % 2 == 0 else inner))
	return line


func _text(at: Vector2, text: String, size: int, color: Color, flip := false) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	draw_set_transform(field.position + at * by, PI if flip else 0.0, Vector2(by, by))
	draw_string(font, Vector2(-wide / 2.0, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	draw_set_transform(field.position, 0.0, Vector2(by, by))
