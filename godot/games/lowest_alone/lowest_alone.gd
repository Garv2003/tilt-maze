extends Node2D
## Lowest Alone: everyone secretly picks a number from 1 to 12. The lowest one
## that nobody else picked wins the round and scores itself.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Page := preload("res://shared/page.gd")

const TOP := 12
const EMPTY := 0.4  # seconds to climb past a number nobody picked
const TAKEN := 1.2  # and one that somebody did
const QUICK := 0.15  # and each one above the winner

enum Phase { NONE, PICK, GATHER, CLIMB, END }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var starter := 0
var turn := 0
var played := 0
var picks := {}  # player -> number
var step_now := 0  # how far the climb has come
var winner := -1

var hud := Hud.new()
var pass_round := Pass.new()
var _wait := 0.0


func _ready() -> void:
	hud.setup(self, "lowest_alone", "LOWEST ALONE", "THE LOWEST NUMBER NOBODY ELSE PICKED WINS")
	Shapes.prepare(self)
	pass_round.setup(hud, "Pick a number in secret\nThe lowest one nobody else picked wins\nThe winner scores that number")
	pass_round.started.connect(func() -> void:
		played = 0
		starter = rng.randi_range(0, pass_round.people - 1)
		_begin())
	pass_round.opened.connect(_opened)
	get_viewport().size_changed.connect(queue_redraw)
	restart()


func restart() -> void:
	picks.clear()
	_go(Phase.NONE)
	pass_round.lobby()


func _go(to: Phase) -> void:
	phase = to
	queue_redraw()


## Fewer when each takes longer, so a match stays near five minutes.
func rounds() -> int:
	return 7 if pass_round.people <= 4 else (6 if pass_round.people <= 6 else (5 if pass_round.people <= 8 else 4))


## The last round counts twice, so nobody is beaten before it.
func worth() -> int:
	return 2 if played == rounds() - 1 else 1


func private() -> bool:
	return phase == Phase.PICK


func _begin() -> void:
	picks.clear()
	winner = -1
	step_now = 0
	turn = 0
	_go(Phase.PICK)
	_hand()


func _hand() -> void:
	pass_round.hand((starter + turn) % pass_round.people, "Pick a number in secret" if worth() == 1 else "Last round: double points!")


func _opened() -> void:
	hud.message.text = "Pick a number"
	pass_round.offer("The lowest one nobody else picks wins",
		range(1, TOP + 1).map(func(number: int) -> Array: return [str(number), choose.bind(number)]), 4)
	queue_redraw()


func choose(number: int) -> void:
	picks[pass_round.player] = number
	turn += 1
	if turn < pass_round.people:
		_hand()
		return
	_go(Phase.GATHER)
	hud.message.text = "All picked"
	pass_round.say("Gather round", "We climb up from 1.\nWho is alone on a number?")
	pass_round.offer("", [["Climb", _climb, Ui.Kind.ACCENT]])


func _climb() -> void:
	pass_round.say("")
	pass_round.offer("", [])
	hud.message.text = "Who is alone?"
	_wait = EMPTY
	_go(Phase.CLIMB)


func on(number: int) -> Array:
	return range(pass_round.people).filter(func(who: int) -> bool: return picks.get(who, 0) == number)


func _step() -> void:
	step_now += 1
	queue_redraw()
	var there := on(step_now)
	if winner >= 0:
		_wait = QUICK
		hud.play("tick", 0.7)
	elif there.is_empty():
		_wait = EMPTY
		hud.play("tick", 0.7 + step_now * 0.06)
	elif there.size() > 1:
		_wait = TAKEN
		hud.message.text = "Not alone!"
		hud.play("bad", 1.2)
		hud.shake(5.0)
	else:
		_wait = TAKEN
		winner = there[0]
		hud.message.text = "Player %d wins!" % (winner + 1)
		hud.play("great", 1.0 + step_now * 0.03)
		hud.buzz(30)
		hud.burst(row(step_now).get_center(), Ui.ACCENT, 20)


func _finish_round() -> void:
	var line := "Nobody was alone. No points"
	if winner >= 0:
		var points: int = picks[winner] * worth()
		pass_round.score(winner, points)
		line = "%d point%s for player %d" % [points, "" if points == 1 else "s", winner + 1]
	else:
		hud.message.text = "Nobody wins"
	played += 1
	starter = (starter + 1) % pass_round.people
	var more := played < rounds()
	_go(Phase.END)
	pass_round.offer(line, [["Next round" if more else "See the points", _begin if more else pass_round.finish, Ui.Kind.ACCENT]])


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	if phase != Phase.CLIMB:
		return
	_wait -= delta
	if _wait <= 0.0:
		if step_now == TOP:
			_finish_round()
		else:
			_step()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	pass


## The line of a number on the ladder; 1 is at the bottom.
func row(number: int) -> Rect2:
	var room := Page.stage(hud, 1)
	var tall := room.size.y / TOP
	return Rect2(room.position.x, room.end.y - number * tall, room.size.x, tall).grow_individual(0, -4, 0, -4)


func _draw() -> void:
	if pass_round.covering or pass_round.waiting:
		return
	if phase == Phase.PICK:
		var room := Page.stage(hud, 3)
		Page.words(self, room.position + Vector2(room.size.x / 2.0, 30), "Round %d of %d" % [played + 1, rounds()]
			+ (": double points" if worth() == 2 else ""), 36)
		Page.scores(self, room.grow_individual(0, -110, 0, 0), pass_round.points)
	elif phase in [Phase.CLIMB, Phase.END]:
		for number in range(1, TOP + 1):
			_draw_row(number)


func _draw_row(number: int) -> void:
	var box := row(number)
	var reached := number <= step_now
	var there := on(number) if reached else []
	var won: bool = winner >= 0 and reached and picks[winner] == number
	var ink := Ui.ACCENT if won else Color.WHITE
	draw_rect(box.grow(-2.0), Ui.ACCENT if won else (Color.WHITE if number == step_now else Ui.DIM), false, 4.0)
	Page.words(self, box.position + Vector2(50, box.size.y / 2.0), str(number), 38, ink if reached else Color(1, 1, 1, 0.6))
	var shared := there.size() > 1
	var step := minf((box.size.x - 170.0) / maxi(1, there.size()), 104.0)
	for i in there.size():
		var at := box.position + Vector2(100 + step * (i + 0.5), box.size.y / 2.0)
		if step > 80.0:
			Page.player(self, there[i], at, 19.0, ink)
		else:
			Marks.draw(self, there[i], at, 18.0, ink)
	if shared:  # a cross at the end of the line: this number is out
		var at := Vector2(box.end.x - 38.0, box.get_center().y)
		for way in [Vector2(13, 13), Vector2(13, -13)]:
			draw_line(at - way, at + way, Color.WHITE, 6.0)
