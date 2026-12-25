extends Node2D
## One Line Each: everyone knows what to draw except one person. Each adds one
## line to the same picture, twice round, and then all vote on who was bluffing.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Sketch := preload("res://shared/sketch.gd")
const Shapes := preload("res://shared/shapes.gd")
const Words := preload("res://shared/words.gd")

const INK := 1100.0  # longest line, nearly twice across the sheet
const TURN := 20.0  # seconds for one line
const LAPS := 2
const SECRET_VOTE := 6  # with more people than this, everyone points instead
const CHOICES := 6

enum Phase { NONE, WORD, DRAW, VOTE, GUESS, END }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var word := ""
var kind := ""
var bluffer := 0
var order: Array[int] = []
var turn := 0
var played := 0  # rounds finished

var hud := Hud.new()
var pass_round := Pass.new()
var sketch := Sketch.new()
var _starts: Array[Vector2] = []  # where each line began, for its mark
var _owners: Array[int] = []
var _tags := Node2D.new()  # above the sheet


func _ready() -> void:
	hud.setup(self, "one_line_each", "ONE LINE", "ONE OF YOU DOES NOT KNOW THE WORD")
	add_child(sketch)
	Shapes.prepare(_tags)
	_tags.draw.connect(_draw_tags)
	add_child(_tags)
	sketch.longest = INK
	sketch.most_strokes = 1
	sketch.real_lines = true
	pass_round.setup(hud, "All but one see the word\nAdd one line each, twice\nWho was bluffing?")
	pass_round.started.connect(func() -> void:
		played = 0
		_begin())
	pass_round.opened.connect(_opened)
	pass_round.time_up.connect(_line_done)
	pass_round.voted.connect(func(votes: Array[int]) -> void: accuse(Pass.most_voted(votes)))
	sketch.ended.connect(_offer_done)
	restart()


func restart() -> void:
	phase = Phase.NONE
	word = ""
	sketch.close()
	sketch.clear()
	_forget_marks()
	pass_round.lobby()
	refresh()


## A match is a few rounds, fewer when each takes longer.
func rounds() -> int:
	return 3 if pass_round.people <= 4 else (2 if pass_round.people <= 6 else 1)


func _begin() -> void:
	var found := Words.pick(rng)
	word = found[0]
	kind = found[1]
	order.assign(range(pass_round.people))
	Words.shuffle(order, rng)
	bluffer = rng.randi_range(0, pass_round.people - 1)
	# Going first with nothing to go on is hopeless, so the bluffer rarely does.
	if order[0] == bluffer and rng.randf() < 0.8:
		order.append(order.pop_front())
	turn = 0
	sketch.close()
	sketch.clear()
	_forget_marks()
	phase = Phase.WORD
	pass_round.hand(0)


func _forget_marks() -> void:
	_starts.clear()
	_owners.clear()
	_tags.queue_redraw()


func _opened() -> void:
	if pass_round.player == bluffer:
		pass_round.say("You are the bluffer", "It is: %s\nPretend that you know" % kind.to_lower())
	else:
		pass_round.say(word, "One of you does not know this")
	pass_round.offer("", [["Hide it", _seen, Ui.Kind.ACCENT]])


func _seen() -> void:
	pass_round.say("")
	if pass_round.player + 1 < pass_round.people:
		pass_round.hand(pass_round.player + 1)
		return
	phase = Phase.NONE
	hud.message.text = kind
	pass_round.say("Put it in the middle", "Everyone may look now.\nPlayer %d starts" % (order[0] + 1))
	pass_round.offer("", [["Begin", _next_line, Ui.Kind.ACCENT]])


## Nothing here is secret, so the device just moves along without a cover.
func _next_line() -> void:
	pass_round.say("")
	if turn == order.size() * LAPS:
		_vote()
		return
	phase = Phase.DRAW
	var who := order[turn % order.size()]
	hud.message.text = "Player %d" % (who + 1)
	hud.play("tick", 0.8 + who * 0.06)
	_tags.queue_redraw()
	sketch.most_strokes = _starts.size() + 1
	sketch.enabled = true
	pass_round.player = who
	pass_round.offer("%s. Add one line" % kind, [["Pass", _line_done]])
	pass_round.clock(TURN)
	_tags.queue_redraw()


func _offer_done() -> void:
	if phase == Phase.DRAW:
		hud.play("tap")
		pass_round.offer("%s. Happy with it?" % kind, [["Undo", _undo], ["Done", _line_done, Ui.Kind.ACCENT]], 2)


func _undo() -> void:
	sketch.undo()
	pass_round.offer("%s. Add one line" % kind, [["Pass", _line_done]])


func _line_done() -> void:
	if phase != Phase.DRAW:
		return
	phase = Phase.NONE
	sketch.close()
	pass_round.stop_clock()
	if sketch.strokes.size() > _starts.size():
		_starts.append(sketch.strokes[-1][0])
		_owners.append(order[turn % order.size()])
	turn += 1
	_next_line()


func _vote() -> void:
	phase = Phase.VOTE
	hud.message.text = "Who was bluffing?"
	var all := range(pass_round.people)
	if pass_round.people <= SECRET_VOTE:
		pass_round.offer("Look and talk, then vote in secret", [["Vote", pass_round.vote.bind("Who did not know?", all, all), Ui.Kind.ACCENT]])
	else:
		pass_round.offer("Count to three and point. Who got the most?",
			all.map(func(who: int) -> Array: return [who, accuse.bind(who)]), Pass.columns_for(all.size()))
	_tags.queue_redraw()


## -1 when the votes are tied, which lets the bluffer go.
func accuse(who: int) -> void:
	if who == bluffer:
		phase = Phase.GUESS
		hud.play("great")
		hud.message.text = "Caught: player %d" % (bluffer + 1)
		pass_round.offer("Player %d, what was it? Guess to steal the win" % (bluffer + 1),
			Words.among(word, kind, CHOICES, rng).map(func(one: String) -> Array: return [one, _guess.bind(one)]), 2)
		return
	pass_round.score(bluffer, 3)
	_reveal("Player %d got away" % (bluffer + 1), "Nobody was sure" if who < 0 else "Player %d knew the word" % (who + 1))


func _guess(one: String) -> void:
	if one == word:
		pass_round.score(bluffer, 2)
		_reveal("Stolen!", "Player %d guessed it" % (bluffer + 1))
	else:
		for who in pass_round.people:
			if who != bluffer:
				pass_round.score(who, 1)
		_reveal("Bluffer beaten", "It was not %s" % one.to_lower())


func _reveal(headline: String, detail: String) -> void:
	phase = Phase.END
	played += 1
	hud.message.text = headline
	hud.play("good")
	pass_round.offer("%s. The word was: %s" % [detail, word], [
		["Next round" if played < rounds() else "See the points", _go_on, Ui.Kind.ACCENT]])


func _go_on() -> void:
	if played < rounds():
		_begin()
	else:
		pass_round.finish()


func advance(delta: float) -> void:
	if not hud.is_open():
		pass_round.advance(delta)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	sketch.visible = not _starts.is_empty() or phase == Phase.DRAW
	if pass_round.covering or phase == Phase.WORD:
		sketch.visible = false
	var before := sketch.sheet()
	sketch.place(pass_round.room())
	_tags.visible = sketch.visible
	if before != sketch.sheet():
		_tags.queue_redraw()


## The mark of who drew it, where each line begins.
func _draw_tags() -> void:
	var sheet := sketch.sheet()
	for i in _starts.size():
		var at := sheet.position + _starts[i] * sketch.scale.x
		Shapes.disc(_tags, at, 23.0, Color.BLACK)
		Marks.draw(_tags, _owners[i], at, 15.0, Ui.ACCENT)
