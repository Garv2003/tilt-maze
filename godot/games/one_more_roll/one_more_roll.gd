extends Node2D
## Roll Again: every roll goes on your heap, and you may stop and keep it. A one
## takes the heap away. Somebody at 60 gives each of the others one last turn.
## Nothing is hidden, so the device just lies on the table.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Save := preload("res://shared/save.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Cards := preload("res://shared/cards.gd")
const People := preload("res://shared/people.gd")
const Table := preload("res://shared/bare_table.gd")
const Dice := preload("res://shared/dice.gd")

enum { LOBBY, CHOOSE, THINK, ROLL, SHOW, REST }

const SEATS := 4
const GOAL := 60
const SPIN := 0.5
const HURRY := 3.0  # times faster while a finger is held in a computer's turn
const ROW := 82.0
const DIE := 160.0
## When the three computers stop while they are new: too early, too late, anyhow.
const HABITS := [0, 5, 42, 8]

var rng := RandomNumberGenerator.new()
var phase := LOBBY
var points: Array[int] = [0, 0, 0, 0]
var turn := 0
var heap := 0
var rolled: Array[int] = []  # this turn
var die := 6
var closing := -1  # who reached the goal first
var turns := 0

var hud := Hud.new()
var people := People.new()
var table := Table.new()
var _ink := Node2D.new()
var _wait := 0.0
var _aim := 20  # where the computer means to stop
var _skill := 0.0
var _lost := 0  # the heap that has just gone
var _shown: Array[float] = [0.0, 0.0, 0.0, 0.0]  # the bars grow to the points
var _held := false
var _dirty := true


func _ready() -> void:
	hud.setup(self, "one_more_roll", "ROLL AGAIN", "")
	people.setup(hud, "Roll as often as you like, then keep it.\nBut a one takes the whole heap away.\nFirst to %d; then one last turn each." % GOAL, 1)
	people.started.connect(_begin)
	table.setup(self, hud, people)
	table.picked.connect(_on_pick)
	table.laid.connect(lay_out)
	Shapes.prepare(_ink)
	_ink.draw.connect(_draw_all)
	add_child(_ink)
	restart()


func restart() -> void:
	phase = LOBBY
	table.clear()
	table.visible = false
	people.lobby()
	_dirty = true


func _begin() -> void:
	points = [0, 0, 0, 0]
	_shown = [0.0, 0.0, 0.0, 0.0]
	closing = -1
	turns = 0
	_skill = 1.0 - exp(-Save.best("one_more_roll") / 8.0) if people.people == 1 else 0.4
	table.view = 0
	table.visible = true
	_begin_turn(rng.randi_range(0, SEATS - 1))


func is_person(seat: int) -> bool:
	return seat < people.people


func _name(seat: int) -> String:
	return "You" if seat == 0 and people.people == 1 else "Player %d" % (seat + 1)


func _begin_turn(seat: int) -> void:
	turn = seat
	turns += 1
	heap = 0
	_lost = 0
	rolled.clear()
	hud.title.text = "Last turn" if closing >= 0 else "First to %d" % GOAL
	hud.score("Your turn" if seat == 0 and people.people == 1 else _name(seat))
	if is_person(seat):
		if closing >= 0:
			hud.show_hint("You need %d or more" % (points.max() + 1 - points[seat]), 99.0)
		elif turns <= SEATS:
			hud.show_hint("Tap Roll. A one ends your turn", 99.0)
		else:
			hud.show_hint("")
		table.rest()
		_choose()
	else:
		if turns <= SEATS * 2:
			hud.show_hint("Hold to hurry the others", 99.0)
		_aim = aim(seat)
		phase = THINK
		_wait = 0.55
		lay_out()


func _choose() -> void:
	phase = CHOOSE
	lay_out()
	table.allow(["roll"] if heap == 0 else ["roll", "keep"])


func _on_pick(what: Variant) -> void:
	if phase == CHOOSE:
		if what == "keep":
			keep()
		else:
			roll()


func roll() -> void:
	die = rng.randi_range(1, 6)
	phase = ROLL
	_wait = SPIN
	table.open = []
	hud.play("whoosh", 1.0 + rolled.size() * 0.06)
	_dirty = true
	lay_out()


func _landed() -> void:
	hud.buzz(10)
	rolled.append(die)
	if die == 1:
		_lost = heap
		heap = 0
		hud.play("bad" if is_person(turn) else "hit")
		hud.shake(8 if _lost > 11 else 4)
		hud.show_hint("%s lost %d" % [_name(turn), _lost] if _lost > 0 else "A one: nothing this time", 4.0)
		_rest(1.3)
		return
	heap += die
	hud.play("good" if heap >= 20 else "tap", 0.85 + rolled.size() * 0.09)
	if is_person(turn):
		if turns <= SEATS:
			hud.show_hint("Keep it, or roll again?", 99.0)
		_choose()
	else:
		phase = THINK
		_wait = 0.5


func keep() -> void:
	points[turn] += heap
	hud.play("great" if heap >= 20 else "good", 1.0)
	hud.show_hint("%s kept %d" % [_name(turn), heap], 4.0)
	heap = 0
	if points[turn] >= GOAL and closing < 0:
		closing = turn
		hud.play("great", 1.3)
		hud.show_hint("%s reached %d: one last turn each" % [_name(turn), GOAL], 6.0)
	_rest(1.0)


func _rest(time: float) -> void:
	phase = SHOW
	_wait = time
	table.open = []
	_dirty = true
	lay_out()


func advance(delta: float) -> void:
	if phase == LOBBY:
		people.advance(delta)
		return
	if hud.is_open():
		return
	table.advance(delta)
	if _held and not is_person(turn):
		delta *= HURRY
	for seat in SEATS:
		if _shown[seat] != points[seat]:
			_shown[seat] = move_toward(_shown[seat], points[seat], delta * 40.0)
			_dirty = true
	if phase == CHOOSE:
		return
	_wait -= delta
	if phase == ROLL:
		_dirty = true
	if _wait > 0.0:
		return
	match phase:
		THINK:
			if heap > 0 and wants_to_stop():
				keep()
			else:
				roll()
		ROLL:
			_landed()
		SHOW:
			var next := (turn + 1) % SEATS
			if next == closing:
				phase = REST
				_wait = 0.4
			else:
				_begin_turn(next)
		REST:
			_finish()


func _finish() -> void:
	phase = LOBBY
	var best := []
	for seat in SEATS:
		if points[seat] == points.max():
			best.append(seat)
	var won: bool = best.any(is_person)
	if people.people == 1 and won:
		Save.submit("one_more_roll", Save.best("one_more_roll") + 1)
	var parts := []
	for seat in SEATS:
		parts.append("%s: %d" % [_name(seat), points[seat]])
	hud.finish_match("%s win%s" % [" and ".join(best.map(_name)), "" if best.size() > 1 or _name(best[0]) == "You" else "s"],
		"%s    %s\n%s    %s" % parts, people.people == 1 and not won)


# --- The computers ----------------------------------------------------------

## The heap at which a computer means to stop this turn. Stopping at 20 is right
## on average; a new one has a bad habit instead, which it loses with every win
## of yours, and learns to risk more when somebody is nearly home.
func aim(seat: int) -> int:
	var right := 20.0
	var top := 0
	for other in SEATS:
		if other != seat:
			top = maxi(top, points[other])
	if top >= 45:
		right = 20.0 + (top - 45) * 0.8 * _skill
	var habit: float = HABITS[seat] + rng.randfn() * 5.0
	return maxi(2, roundi(lerpf(habit, right, _skill)))


func wants_to_stop() -> bool:
	var now := points[turn] + heap
	if closing >= 0:
		return now > points.max()
	if now >= GOAL:
		# Somebody just behind will have a last turn, so a little more is safer.
		return now >= GOAL + 6 * _skill or heap > 12
	return heap >= _aim


# --- Screen -----------------------------------------------------------------

func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	if _dirty:
		_dirty = false
		_ink.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_held = event.pressed
	elif event.is_action("ui_accept"):
		_held = event.is_pressed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_held = false


func lay_out() -> void:
	_dirty = true
	if phase == LOBBY:
		return
	var room := hud.area()
	var wide := (room.size.x - 20.0) / 2.0
	table.buttons.clear()
	table.buttons["keep"] = ["Keep %d" % heap if heap > 0 and is_person(turn) else "Keep", Rect2(room.position.x, room.end.y - 130, wide, 130)]
	table.buttons["roll"] = ["Roll", Rect2(room.position.x + wide + 20, room.end.y - 130, wide, 130)]
	table.queue_redraw()


func _draw_all() -> void:
	if phase == LOBBY and not hud.is_open():
		return
	var room := hud.area()
	for seat in SEATS:
		_draw_row(seat, Rect2(room.position + Vector2(0, seat * ROW), Vector2(room.size.x, ROW - 8.0)))
	# The die in the middle of what is left, with the heap below it.
	var free := Rect2(room.position.x, room.position.y + SEATS * ROW, room.size.x, room.size.y - SEATS * ROW - 150.0)
	var trail := 78.0
	var middle := free.get_center() - Vector2(0, trail * 0.8)
	var side := minf(DIE, free.size.y - trail * 2.6)
	if phase == ROLL:
		Dice.thrown(_ink, middle + Vector2(330.0 if rolled.size() % 2 else -330.0, 120), middle, side, die, 1.0 - _wait / SPIN, rolled.size())
	elif rolled.is_empty():
		Dice.face(_ink, middle, side, die, Color(0.45, 0.45, 0.45))
	else:
		Dice.face(_ink, middle, side, die)
		if die == 1:
			Cards.outline(_ink, Rect2(middle - Vector2(side, side) / 2.0, Vector2(side, side)), Color.WHITE)
	var below := middle.y + side / 2.0 + 40.0
	var line := "Heap: %d" % heap
	if phase != ROLL and not rolled.is_empty() and die == 1:
		line = "A one! %d gone" % _lost if _lost > 0 else "A one!"
	Cards.text_at(_ink, Vector2(middle.x, below), line, 44, Color.WHITE)
	var small := 50.0
	var step := minf(small + 8.0, (room.size.x - small) / maxi(1, rolled.size() - 1))
	for i in rolled.size():
		var gone := die == 1 and phase != ROLL
		Dice.face(_ink, Vector2(middle.x + (i - (rolled.size() - 1) / 2.0) * step, below + 62.0), small, rolled[i], Color(0.4, 0.4, 0.4) if gone and rolled[i] != 1 else Color.WHITE)


func _draw_row(seat: int, box: Rect2) -> void:
	var on := seat == turn and phase != REST
	if on:
		Cards.plate(_ink, box, Color(0.17, 0.17, 0.17), Ui.ACCENT, 4)
	var y := box.get_center().y
	Marks.draw(_ink, seat, Vector2(box.position.x + 40, y), 20.0, Color.WHITE, Color(0.17, 0.17, 0.17) if on else Color.BLACK)
	var font := ThemeDB.fallback_font
	_ink.draw_string(font, Vector2(box.position.x + 76, y + 10), _name(seat), HORIZONTAL_ALIGNMENT_LEFT, 130, 29, Color.WHITE)
	var track := Rect2(box.position.x + 208, y - 15, box.size.x - 300, 30)
	Shapes.bar(_ink, track, 10, Color(0.36, 0.36, 0.36))
	var full := track.size.x / GOAL
	var kept := minf(_shown[seat], GOAL) * full
	if on and heap > 0:
		# What would be added now, as an outline: it is not safe yet.
		var more := minf(points[seat] + heap, GOAL) * full
		_ink.draw_rect(Rect2(track.position + Vector2(2, 2), Vector2(maxf(4.0, more - 4.0), track.size.y - 4.0)), Color.BLACK)
		_ink.draw_rect(Rect2(track.position + Vector2(2, 2), Vector2(maxf(4.0, more - 4.0), track.size.y - 4.0)), Ui.ACCENT, false, 4.0)
	if kept > 1.0:
		Shapes.bar(_ink, Rect2(track.position, Vector2(kept, track.size.y)), 10, Color.WHITE)
	_ink.draw_string(font, Vector2(box.end.x - 84, y + 13), str(points[seat]), HORIZONTAL_ALIGNMENT_RIGHT, 68, 38, Color.WHITE)
