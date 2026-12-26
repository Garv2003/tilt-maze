extends Node2D
## Stone Paper Scissors: both choose in secret and show at once. Stone blunts
## scissors, scissors cut paper, paper wraps stone. Three wins take the match.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Hands := preload("res://shared/hands.gd")
const Shapes := preload("res://shared/shapes.gd")

const FIELD := Vector2(664, 980)
const NAMES := ["Stone", "Paper", "Scissors"]
## Fingers up for each, thumb last.
const FINGERS := [
	[false, false, false, false, false],
	[true, true, true, true, true],
	[true, true, false, false, false],
]
const VERBS := ["Stone blunts scissors", "Paper wraps stone", "Scissors cut paper"]
const GOAL := 3
const SHAKE := 0.9  # seconds: three shakes, then the hands open
const LOOK := 1.3
const TOP_KEYS := [KEY_Q, KEY_W, KEY_E]
const NONE := -1

## What a rival does without thinking, there to be noticed.
enum Habit { FAVOURITE, REPEAT, CYCLE, COPY, BEAT_LAST }

var rng := RandomNumberGenerator.new()
var picks: Array[int] = [NONE, NONE]
var showing := 0.0
var opened := false
var over := false
var habit := Habit.FAVOURITE
var favourite := 0
var story: Array = []  # [pick of side 0, pick of side 1] of every round

var hud := Hud.new()
var duel := Duel.new()
var _cursor := -1
var _changed := true
var _shakes := 0


func _ready() -> void:
	hud.setup(self, "stone_paper", "STONE PAPER SCISSORS", "")
	duel.setup(self, hud, GOAL)
	Shapes.prepare(self)
	get_viewport().size_changed.connect(refresh)
	restart()


func restart() -> void:
	picks = [NONE, NONE]
	showing = 0.0
	opened = false
	over = false
	story.clear()
	_cursor = -1
	habit = rng.randi_range(0, 4) as Habit
	favourite = rng.randi_range(0, 2)
	duel.begin("Choose one, first to three wins")
	_changed = true


## 0 for a draw, 1 if a beats b, -1 if b beats a.
static func beats(a: int, b: int) -> int:
	return [0, 1, -1][posmod(a - b, 3)]


func can_pick(side: int) -> bool:
	return not over and showing <= 0.0 and picks[side] == NONE and (side == 0 or duel.two)


func press(side: int, what: int) -> void:
	if not can_pick(side):
		return
	_changed = true
	picks[side] = what
	hud.play("tap", 1.0 if side == 0 else 0.9)
	if not duel.two:
		# Chosen without looking at what was just pressed.
		picks[1] = _rival_pick()
	if picks[0] != NONE and picks[1] != NONE:
		showing = SHAKE + LOOK
		opened = false
		_shakes = 0
		hud.show_hint("", 0.1)
		duel.hide_switch()


func advance(delta: float) -> void:
	if showing <= 0.0:
		return
	_changed = true
	showing -= delta
	if not opened:
		var count := int((SHAKE + LOOK - showing) / SHAKE * 3.0)
		if count > _shakes and count < 3:
			hud.play("tick", 0.9 + count * 0.1)
		_shakes = count
		if showing <= LOOK:
			opened = true
			_judge()
	if showing <= 0.0:
		picks = [NONE, NONE]
		if duel.done():
			over = true
			duel.finish()
		else:
			hud.show_hint("", 0.1)


func _judge() -> void:
	story.append(picks.duplicate())
	var how := beats(picks[0], picks[1])
	if how == 0:
		hud.message.text = "Same. Again!"
		hud.play("tick")
		return
	var side := 0 if how == 1 else 1
	duel.point(side)
	hud.show_hint(VERBS[picks[side]], 9.0)
	hud.play("great" if side == 0 or duel.two else "hit")
	hud.buzz(30)
	hud.burst(to_screen(_hand(side)), Ui.ACCENT if side == 0 else Color.WHITE, 20)


## The habit, worked out from what both showed last.
func _by_habit() -> int:
	if story.is_empty():
		return favourite
	var mine: int = story[-1][1]
	match habit:
		Habit.REPEAT:
			# Stays with what won, and moves on from what did not.
			return mine if beats(mine, story[-1][0]) == 1 else (mine + 1) % 3
		Habit.CYCLE:
			return (mine + 1) % 3
		Habit.COPY:
			return story[-1][0]
		Habit.BEAT_LAST:
			return (story[-1][0] + 1) % 3
	return favourite


## What side 0 is likely to show, from what followed the same thing before.
func _read() -> int:
	var chance := [1.0, 1.0, 1.0]
	for i in story.size():
		chance[story[i][0]] += 0.5
		if i > 0 and story[i - 1][0] == story[-1][0]:
			chance[story[i][0]] += 1.5
	return chance.find(chance.max())


## Early rivals mostly follow a habit; later ones watch yours instead.
func _rival_pick() -> int:
	var skill := duel.skill()
	var luck := rng.randf()
	if luck < 0.62 * (1.0 - skill):
		return _by_habit()
	if luck > 1.0 - skill * 0.6 and story.size() > 1:
		return (_read() + 1) % 3
	return rng.randi_range(0, 2)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	if _changed:
		_changed = false
		refresh()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		var side := duel.side_at(event.position)
		var field := hud.fit(FIELD)
		var at: Vector2 = (event.position - field.position) * FIELD.x / field.size.x
		if side == 1:
			at = FIELD - at
		for what in 3:
			if _button(what).grow(6.0).has_point(at):
				press(side, what)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_1, KEY_2, KEY_3]:
		press(0, event.physical_keycode - KEY_1)
	elif event is InputEventKey and event.pressed and not event.echo and duel.two and event.physical_keycode in TOP_KEYS:
		press(1, TOP_KEYS.find(event.physical_keycode))
	elif event.is_action_pressed("ui_accept"):
		if _cursor >= 0:
			press(0, _cursor)
		_cursor = maxi(_cursor, 0)
		_changed = true
	else:
		var by := int(event.is_action_pressed("ui_right")) - int(event.is_action_pressed("ui_left"))
		if by != 0:
			_cursor = 0 if _cursor < 0 else posmod(_cursor + by, 3)
			_changed = true


## Everything of one side is laid out as if it sat at the bottom.
func _button(what: int) -> Rect2:
	var high := 196.0 if duel.two else 236.0
	return Rect2(what * 225.0, FIELD.y - high, 214.0, high)


func _hand(side: int) -> Vector2:
	if duel.two:
		return Vector2(332, 614) if side == 0 else Vector2(332, 366)
	return Vector2(332, 580) if side == 0 else Vector2(332, 240)


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + at * field.size.x / FIELD.x


func _face(side: int) -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var turned := side == 1 and duel.two
	draw_set_transform(field.end if turned else field.position, PI if turned else 0.0, Vector2(by, by))


func _draw() -> void:
	var open := opened and showing > 0.0
	for side in 2:
		_face(0)
		var tone := Ui.ACCENT if side == 0 else Color.WHITE
		var at := _hand(side)
		if showing > 0.0 and not opened:
			at.y -= absf(sin((showing - LOOK) / SHAKE * PI * 3.0)) * 34.0 * (1.0 if side == 0 else -1.0)
		_show_hand(at, picks[side] if open else 0, tone, 1.05 if duel.two else 1.35, side == 1)
		_face(side)
		_beside(side, tone, open)
		if side == 0 or duel.two:
			_pad(side, tone)
	_face(0)
	if not duel.two:
		_line_of_rounds()
	draw_set_transform(Vector2.ZERO)


## The two fingers of the scissors need a clear gap to read as two.
func _show_hand(at: Vector2, what: int, ink: Color, size: float, down := false) -> void:
	Hands.draw(self, at, FINGERS[what], ink, size, down)
	if what == 2:
		var way := Vector2(size, -size if down else size)
		draw_line(at + Vector2(-24, -98) * way, at + Vector2(-24, -4) * way, Color.BLACK, maxf(5.0, 8.0 * size))


func _beside(side: int, tone: Color, open: bool) -> void:
	var y := _hand(0).y if duel.two or side == 0 else _hand(1).y
	if open:
		_text(Vector2(102, y + 14.0), NAMES[picks[side]], 38, tone)
		if beats(picks[side], picks[1 - side]) == 1:
			_text(Vector2(560, y + 24.0), "+1", 72, tone)
	elif picks[side] != NONE and showing <= 0.0:
		_text(Vector2(560, y + 14.0), "Ready", 40, tone)


func _pad(side: int, tone: Color) -> void:
	# Nothing gives away which button was pressed: the other player can see.
	var waiting := not can_pick(side)
	for what in 3:
		var box := _button(what)
		var marked := side == 0 and what == _cursor and not waiting
		if marked:
			draw_rect(box, tone)
		draw_rect(box.grow(-3.0), Ui.DIM if waiting else tone, false, 5.0)
		var ink := Color.BLACK if marked else Ui.DIM if waiting else Color.WHITE
		_show_hand(box.position + Vector2(107, box.size.y * 0.5 + 2.0), what, ink, 0.66)
		_text(Vector2(box.get_center().x, box.end.y - 18.0), NAMES[what], 30, ink)


## What the rival showed before, so habits can be seen.
func _line_of_rounds() -> void:
	var seen := story.slice(-7)
	if seen.is_empty():
		return
	for i in seen.size():
		var at := Vector2(332.0 + (i - (seen.size() - 1) / 2.0) * 84.0, 60)
		var how := beats(seen[i][1], seen[i][0])
		_show_hand(at, seen[i][1], Color.WHITE if how == 1 else Color(0.55, 0.55, 0.55), 0.38)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, at - Vector2(300, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 600, size, color)
