extends Node2D
## How Many of Us: a gentle question. Everyone answers yes or no in secret and
## guesses how many say yes. Only the number is ever shown, never who.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Shapes := preload("res://shared/shapes.gd")
const Shuffle := preload("res://shared/words.gd")
const Questions := preload("res://games/how_many_of_us/questions.gd")
const Page := preload("res://shared/page.gd")

const EXACT := 3
const NEAR := 1  # one more or one fewer
const BEAT := 0.75  # seconds between two people standing up
const HUSH := 1.6  # and before it is sure that nobody else does
const LETTERS := 24  # in a line of a question

enum Phase { NONE, ASK, ANSWER, GUESS, GATHER, COUNT, TOLD }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var question := ""
var starter := 0
var turn := 0
var played := 0
var yes := 0  # how many said it; who did is not even kept
var guesses := {}
var up := 0  # how many stand in the count
var gains := {}

var hud := Hud.new()
var pass_round := Pass.new()
var _deck: Array = []
var _wait := 0.0


func _ready() -> void:
	hud.setup(self, "how_many_of_us", "HOW MANY?", "GUESS HOW MANY OF YOU SAY YES")
	Shapes.prepare(self)
	pass_round.setup(hud, "Say yes or no in secret\nGuess how many of you say yes\nNobody ever learns who did", 4)
	pass_round.started.connect(func() -> void:
		played = 0
		starter = rng.randi_range(0, pass_round.people - 1)
		_begin())
	pass_round.opened.connect(_opened)
	get_viewport().size_changed.connect(queue_redraw)
	restart()


func restart() -> void:
	_go(Phase.NONE)
	pass_round.lobby()


func _go(to: Phase) -> void:
	phase = to
	queue_redraw()


## Everyone holds the device once for each question, so many people get fewer.
func rounds() -> int:
	return 7 if pass_round.people == 4 else (6 if pass_round.people == 5 else (5 if pass_round.people <= 7 else 4))


func private() -> bool:
	return phase in [Phase.ANSWER, Phase.GUESS]


func _begin() -> void:
	if _deck.is_empty():
		_deck = Questions.LIST.duplicate()
		Shuffle.shuffle(_deck, rng)
	question = _deck.pop_back()
	_ask()


func _ask() -> void:
	yes = 0
	turn = 0
	guesses.clear()
	gains.clear()
	up = 0
	_go(Phase.ASK)
	hud.message.text = "Question %d of %d" % [played + 1, rounds()]
	pass_round.offer("Read it aloud", [["Another one", _begin], ["Answer", _hand, Ui.Kind.ACCENT]], 2)


func _hand() -> void:
	_go(Phase.ANSWER)
	pass_round.hand((starter + turn) % pass_round.people, "Answer in secret")


## Yes and no change places by chance, so a moving finger tells nothing.
func _opened() -> void:
	hud.message.text = "Be honest"
	var list := [["Yes", answer.bind(true)], ["No", answer.bind(false)]]
	if rng.randf() < 0.5:
		list.reverse()
	pass_round.offer("", list, 2)
	queue_redraw()


func answer(is_yes: bool) -> void:
	yes += int(is_yes)
	_go(Phase.GUESS)
	hud.message.text = "Your guess"
	pass_round.offer("How many say yes? You count too",
		range(pass_round.people + 1).map(func(number: int) -> Array: return [str(number), guess.bind(number)]), 4)


func guess(number: int) -> void:
	guesses[pass_round.player] = number
	turn += 1
	if turn < pass_round.people:
		_hand()
		return
	_go(Phase.GATHER)
	hud.message.text = "All answered"
	pass_round.offer("", [["Count the yes answers", _count, Ui.Kind.ACCENT]])


func _count() -> void:
	pass_round.offer("", [])
	hud.message.text = "How many?"
	_wait = HUSH
	_go(Phase.COUNT)


func _tell() -> void:
	for who: int in guesses:
		var off := absi(guesses[who] - yes)
		if off <= 1:
			gains[who] = EXACT if off == 0 else NEAR
			pass_round.score(who, gains[who])
	played += 1
	starter = (starter + 1) % pass_round.people
	var exact := gains.values().count(EXACT)
	hud.message.text = "Nobody!" if yes == 0 else ("All of you!" if yes == pass_round.people else "%d of %d" % [yes, pass_round.people])
	hud.play("great" if exact > 0 else "good")
	hud.burst(_crowd().get_center(), Ui.ACCENT, 20)
	_go(Phase.TOLD)
	var more := played < rounds()
	pass_round.offer("Exactly right: %d points. One away: %d" % [EXACT, NEAR],
		[["Next question" if more else "See the points", _begin if more else pass_round.finish, Ui.Kind.ACCENT]])


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	if phase != Phase.COUNT:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if up == yes:
		_tell()
		return
	up += 1
	# The wait after the last one is longer, but by then the count is known.
	_wait = HUSH if up == yes else BEAT
	hud.play("tick", 0.8 + up * 0.1)
	hud.buzz(15)
	queue_redraw()


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	pass


## Where the people stand.
func _crowd() -> Rect2:
	var room := Page.stage(hud, 1)
	return Rect2(room.position + Vector2(0, 170), Vector2(room.size.x, 320))


func _draw() -> void:
	if pass_round.covering or phase == Phase.NONE:
		return
	var all := Page.stage(hud, 1)
	match phase:
		Phase.ASK:
			Page.paragraph(self, all.get_center(), question, 54, 22)
		Phase.ANSWER:
			Page.paragraph(self, all.get_center(), question, 54, 22)
		Phase.GUESS:
			Page.paragraph(self, Page.stage(hud, 3).get_center(), question, 48, LETTERS)
		_:
			Page.paragraph(self, all.position + Vector2(all.size.x / 2.0, 70), question, 38, 32, Color(1, 1, 1, 0.85))
			_draw_crowd()
			if phase == Phase.TOLD:
				var from := _crowd().end.y + 10.0
				Page.scores(self, Rect2(all.position.x, from, all.size.x, all.end.y - from), pass_round.points, gains)


## One figure for each person, in no order: they fill up from the left.
func _draw_crowd() -> void:
	var room := _crowd()
	var count := pass_round.people
	var across := count if count <= 5 else ceili(count / 2.0)
	var rows := ceili(float(count) / across)
	var cell := Vector2(minf(room.size.x / across, 130.0), room.size.y / rows)
	var tall := minf(cell.y - 14.0, 200.0)
	for i in count:
		var line := i / across
		var here := mini(across, count - line * across)
		var at := Vector2(room.get_center().x + (i % across - (here - 1) / 2.0) * cell.x, room.position.y + (line + 0.5) * cell.y)
		var stands := i < up
		var ink := Ui.ACCENT if stands else Ui.DIM
		var r := tall * 0.17
		var top := at.y - tall / 2.0 + (0.0 if stands else tall * 0.2)
		Shapes.disc(self, Vector2(at.x, top + r), r, ink)
		var body := Rect2(at.x - r * 1.45, top + r * 2.3, r * 2.9, at.y + tall / 2.0 - top - r * 2.3)
		Shapes.bar(self, body, r, ink)
		if stands:
			for side in [-1.0, 1.0]:
				draw_line(Vector2(at.x + side * r * 1.1, top + r * 2.9), Vector2(at.x + side * r * 2.0, top + r * 0.6), ink, r * 0.6)
