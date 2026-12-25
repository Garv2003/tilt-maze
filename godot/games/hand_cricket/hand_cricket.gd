extends Node2D
## Hand Cricket: both show one to six fingers at once. Different numbers, and
## the batter scores theirs. The same number, and the batter is out.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Hands := preload("res://shared/hands.gd")
const Shapes := preload("res://shared/shapes.gd")

enum Phase { CALL, TOSS, CHOOSE, PLAY, OVER }

const FIELD := Vector2(664, 980)
const WICKETS := 3
const BALLS := 30
const SHAKE := 0.45  # seconds of shaking fists before the hands open
const LOOK := 1.0  # and of looking at them
const TOP_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]

var rng := RandomNumberGenerator.new()
var phase := Phase.CALL
var odd := true  # what side 0 called
var chooser := 0  # who won the toss
var batting := 0
var innings := 1
var runs: Array[int] = [0, 0]
var out: Array[int] = [0, 0]
var balls := 0  # bowled in this innings
var picks: Array[int] = [0, 0]  # 0 until chosen
var showing := 0.0  # seconds left of the hands on show
var opened := false  # the hands have been counted
var favourite := 1  # the rival's habit, there to be noticed

var hud := Hud.new()
var duel := Duel.new()
var _past: Array[int] = []  # what side 0 showed, for the rival to learn from
var _story: Array[String] = []  # this innings, ball by ball
var _note := ""
var _cursor := -1  # for arrow keys; hidden until they are used
var _changed := true


func _ready() -> void:
	hud.setup(self, "hand_cricket", "HAND CRICKET", "")
	duel.setup(self, hud, WICKETS)
	duel.plain = true
	Shapes.prepare(self)
	get_viewport().size_changed.connect(refresh)
	restart()


func restart() -> void:
	phase = Phase.CALL
	innings = 1
	runs = [0, 0]
	out = [0, 0]
	balls = 0
	picks = [0, 0]
	showing = 0.0
	opened = false
	favourite = rng.randi_range(1, 6)
	_past.clear()
	_story.clear()
	_note = ""
	_cursor = -1
	duel.begin("")
	hud.score("Toss")
	hud.show_hint("CALL ODD OR EVEN", 99.0)
	_changed = true


## The buttons a side has now: [value, text]. Empty means wait.
func choices(side: int) -> Array:
	if phase == Phase.OVER or showing > 0.0 or picks[side] > 0:
		return []
	match phase:
		Phase.CALL:
			return [[1, "Odd"], [2, "Even"]] if side == 0 else []
		Phase.CHOOSE:
			return [[1, "Bat"], [2, "Bowl"]] if side == chooser else []
	return range(1, 7).map(func(number: int) -> Array: return [number, str(number)])


## Side 0 is you, or the player below.
func press(side: int, value: int) -> void:
	if not choices(side).any(func(choice: Array) -> bool: return choice[0] == value):
		return
	_changed = true
	duel.hide_switch()
	hud.play("tap", 1.0 if side == 0 else 0.9)
	match phase:
		Phase.CALL:
			odd = value == 1
			phase = Phase.TOSS
			hud.show_hint("NOW SHOW A NUMBER", 99.0)
		Phase.CHOOSE:
			_start_innings(side if value == 1 else 1 - side)
		_:
			picks[side] = value
			if side == 0 and not duel.two:
				# Chosen without looking at the number just pressed.
				picks[1] = _rival_pick()
				if phase == Phase.PLAY:
					_past.append(value)
			if picks[0] > 0 and picks[1] > 0:
				showing = SHAKE + LOOK
				opened = false
				_note = ""
				hud.play("whoosh")


func _start_innings(side: int) -> void:
	batting = side
	balls = 0
	_story.clear()
	_note = ""
	phase = Phase.PLAY
	_score()
	if innings == 1:
		hud.show_hint("SAME NUMBER: THE BATTER IS OUT", 99.0)


func advance(delta: float) -> void:
	if showing <= 0.0:
		return
	_changed = true
	showing -= delta
	if not opened and showing <= LOOK:
		opened = true
		_count()
	if showing <= 0.0:
		_go_on()


func _count() -> void:
	if phase == Phase.TOSS:
		var total := picks[0] + picks[1]
		chooser = 0 if (total % 2 == 1) == odd else 1
		_note = "%d is %s" % [total, "odd" if total % 2 == 1 else "even"]
		hud.score(_note)
		hud.play("good" if chooser == 0 or duel.two else "tick")
		return
	balls += 1
	var mine := batting == 0 or duel.two
	if picks[0] == picks[1]:
		out[batting] += 1
		_note = "Out!"
		_story.append("W")
		hud.play("hit" if mine else "great")
		hud.buzz(50)
		hud.shake(9)
		hud.burst(to_screen(_hand(1 - batting)), Ui.ACCENT if batting == 1 else Color.WHITE, 24)
	else:
		var made := picks[batting]
		runs[batting] += made
		_note = "+%d" % made
		_story.append(str(made))
		hud.play("great" if made == 6 else "good" if made >= 4 else "tick", 0.9 + made * 0.05)
		if made == 6:
			hud.buzz(20)
			hud.burst(to_screen(_hand(batting)), Ui.ACCENT if batting == 0 else Color.WHITE, 18)
	_score()


func _score() -> void:
	hud.score("%d/%d" % [runs[batting], out[batting]])
	if innings == 2:
		var need := maxi(0, runs[1 - batting] + 1 - runs[batting])
		hud.show_hint("%d to win, %d balls left" % [need, BALLS - balls], 99.0)
	elif balls > 0:
		hud.show_hint("%d wickets and %d balls left" % [WICKETS - out[batting], BALLS - balls], 99.0)


func _go_on() -> void:
	showing = 0.0
	picks = [0, 0]
	if phase == Phase.TOSS:
		phase = Phase.CHOOSE
		hud.score("Toss")
		hud.show_hint("BAT OR BOWL FIRST?", 99.0)
		if chooser == 1 and not duel.two:
			_start_innings(rng.randi_range(0, 1))
			hud.show_hint("They won the toss. You %s" % ("bat" if batting == 0 else "bowl"), 99.0)
		return
	var passed := innings == 2 and runs[batting] > runs[1 - batting]
	if out[batting] < WICKETS and balls < BALLS and not passed:
		return
	if innings == 1:
		innings = 2
		_start_innings(1 - batting)
		hud.play("open")
	else:
		_end()


func _end() -> void:
	phase = Phase.OVER
	if runs[0] == runs[1]:
		hud.finish_match("It is a tie", "%d runs each" % runs[0])
		return
	duel.points = [runs[0], runs[1]]
	duel.finish()


## How likely side 0 is to show each number, from what they showed before:
## recent balls count more, and so does what followed the same number last time.
func _guess() -> Array[float]:
	var chance: Array[float] = [0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
	var weight := 1.0
	for i in range(_past.size() - 1, -1, -1):
		chance[_past[i]] += weight
		if i > 0 and _past[i - 1] == _past[-1]:
			chance[_past[i]] += weight
		weight *= 0.85
	var total: float = chance.reduce(func(sum: float, part: float) -> float: return sum + part, 0.0)
	for i in 7:
		chance[i] /= total
	return chance


func _rival_pick() -> int:
	var skill := duel.skill()
	if phase == Phase.TOSS:
		return rng.randi_range(1, 6)
	if rng.randf() < 0.1 + skill * 0.75:
		var chance := _guess()
		var best := 1
		var most := -INF
		for number in range(1, 7):
			# Bowling, match you. Batting, score without being matched.
			var worth := chance[number] if batting == 0 else number * (1.0 - chance[number]) - 16.0 * chance[number]
			worth += rng.randf() * (0.08 if batting == 0 else 1.6)
			if worth > most:
				most = worth
				best = number
		return best
	if rng.randf() < 0.4 * (1.0 - skill):
		return favourite
	return rng.randi_range(1, 6)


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
		var all := choices(side)
		for i in all.size():
			if _button(i, all.size()).grow(6.0).has_point(at):
				press(side, all[i][0])
				return
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event)
	elif event.is_action_pressed("ui_accept"):
		_accept()


func _key(event: InputEventKey) -> void:
	var number: int = event.physical_keycode - KEY_0
	if number < 1 or number > 6:
		number = event.physical_keycode - KEY_KP_0
	if number >= 1 and number <= 6:
		press(0, number)
	elif duel.two and event.physical_keycode in TOP_KEYS:
		press(1, TOP_KEYS.find(event.physical_keycode) + 1)
	elif event.is_action("ui_accept"):
		_accept()
	else:
		var count := choices(0).size()
		var by := Vector2i(
			int(event.is_action("ui_right")) - int(event.is_action("ui_left")),
			int(event.is_action("ui_down")) - int(event.is_action("ui_up")))
		if count > 0 and by != Vector2i.ZERO:
			_cursor = 0 if _cursor < 0 else posmod(mini(_cursor, count - 1) + by.x + by.y * 3, count)
			_changed = true


func _accept() -> void:
	var all := choices(0)
	if _cursor >= 0 and not all.is_empty():
		press(0, all[mini(_cursor, all.size() - 1)][0])
	elif not all.is_empty():
		_cursor = 0
		_changed = true


## Everything of one side is laid out as if it sat at the bottom.
func _button(i: int, count: int) -> Rect2:
	var high := 112.0 if duel.two else 132.0
	var top := FIELD.y - high * 2.0 - 12.0
	if count == 2:
		return Rect2(i * 338.0, top + 40.0, 326.0, high * 2.0 - 80.0)
	return Rect2((i % 3) * 225.0, top + floorf(i / 3.0) * (high + 12.0), 214.0, high)


## Where a side's hand is, as seen from below.
func _hand(side: int) -> Vector2:
	if duel.two:
		return Vector2(332, 612) if side == 0 else Vector2(332, 368)
	return Vector2(332, 540) if side == 0 else Vector2(332, 262)


func to_screen(at: Vector2) -> Vector2:
	var field := hud.fit(FIELD)
	return field.position + at * field.size.x / FIELD.x


func _face(side: int) -> void:
	var field := hud.fit(FIELD)
	var by := field.size.x / FIELD.x
	var turned := side == 1 and duel.two
	draw_set_transform(field.end if turned else field.position, PI if turned else 0.0, Vector2(by, by))


func _draw() -> void:
	for side in 2:
		_face(0)
		var tone := Ui.ACCENT if side == 0 else Color.WHITE
		var open := opened and showing > 0.0
		var at := _hand(side)
		if showing > 0.0 and not opened:
			at.y -= absf(sin((showing - LOOK) / SHAKE * PI * 2.0)) * 26.0 * (1.0 if side == 0 else -1.0)
		Hands.draw(self, at, Hands.COUNT[picks[side] if open else 0], tone, 1.05, side == 1)
		_face(side)
		_beside(side, tone, open)
		if side == 0 or duel.two:
			_pad(side, tone)
	_face(0)
	if not duel.two and phase == Phase.PLAY:
		_line_of_balls()
	draw_set_transform(Vector2.ZERO)


## What the side is doing, left of its hand, and the number it showed, right.
func _beside(side: int, tone: Color, open: bool) -> void:
	var y := _hand(0).y if duel.two or side == 0 else _hand(1).y
	var who := ("You" if side == 0 else "Rival %d" % duel._facing) if not duel.two else ""
	if phase == Phase.PLAY:
		var job := "Bat" if batting == side else "Bowl"
		_text(Vector2(98, y - 16.0), who if who != "" else job, 34, tone)
		if who != "":
			_text(Vector2(98, y + 26.0), job.to_lower() + ("s" if side == 1 else ""), 34, Color.WHITE)
		if open and batting == side:
			_text(Vector2(98, y + 84.0), _note, 54, tone)
	elif phase == Phase.TOSS and side == 0:
		_text(Vector2(98, y + 14.0), "Odd" if odd else "Even", 44, tone)
	elif phase == Phase.TOSS:
		_text(Vector2(98, y + 14.0), "Even" if odd else "Odd", 44, tone)
	if open:
		_text(Vector2(560, y + 40.0), str(picks[side]), 120, tone)
	elif picks[side] > 0 and showing <= 0.0:
		_text(Vector2(560, y + 14.0), "Ready", 40, tone)


func _pad(side: int, tone: Color) -> void:
	var all := choices(side)
	# Nothing gives away which button was pressed: the other player can see.
	var waiting := all.is_empty()
	if waiting and phase in [Phase.CALL, Phase.CHOOSE]:
		_text(Vector2(332, FIELD.y - 110.0), "They choose", 36, Color(1, 1, 1, 0.7))
		return
	if waiting:
		all = range(1, 7).map(func(number: int) -> Array: return [number, str(number)])
	for i in all.size():
		var box := _button(i, all.size())
		var marked := side == 0 and i == _cursor and not waiting
		if marked:
			draw_rect(box, tone)
		draw_rect(box.grow(-3.0), Ui.DIM if waiting else tone, false, 5.0)
		var ink := Color.BLACK if marked else Ui.DIM if waiting else Color.WHITE
		_text(box.get_center() + Vector2(0, 20 if all.size() == 6 else 16), all[i][1], 60 if all.size() == 6 else 48, ink)


## The last balls of the innings, so habits can be seen.
func _line_of_balls() -> void:
	var last := _story.slice(-10)
	for i in last.size():
		var at := Vector2(332.0 + (i - (last.size() - 1) / 2.0) * 62.0, 66)
		var wicket: bool = last[i] == "W"
		if wicket:
			Shapes.disc(self, at, 26.0, Color.WHITE)
		else:
			Shapes.ring(self, at, 26.0, 0.1, Ui.DIM)
		_text(at + Vector2(0, 11), last[i], 30, Color.BLACK if wicket else Color.WHITE)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, at - Vector2(300, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 600, size, color)
