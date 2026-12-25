extends Node2D
## Copy of a Copy: one person sees a picture for a moment and draws it from
## memory, the next sees only that drawing, and so on. Then the whole chain is
## played back, and everyone picks the best mistake.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Sketch := preload("res://shared/sketch.gd")
const Pictures := preload("res://games/copy_of_copy/pictures.gd")
const Words := preload("res://shared/words.gd")

const LOOK := 4.0
const REPLAY := 1.8
const REST := 1.6  # seconds each finished drawing stays in the playback

enum Phase { NONE, LOOK, DRAW, SHOW, VOTE }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var order: Array[int] = []
var turn := 0
var original: Pictures
var drawings: Array = []  # lines of each player, in turn order

var hud := Hud.new()
var pass_round := Pass.new()
var sketch := Sketch.new()
var _deck: Array = []  # pictures not seen yet
var _shown := 0
var _drawn := -1  # the phase last painted
var _rest := 0.0
var _small: Array[ArrayMesh] = []


func _ready() -> void:
	hud.setup(self, "copy_of_copy", "COPY CHAIN", "LOOK, REMEMBER, DRAW, PASS IT ON")
	add_child(sketch)
	pass_round.setup(hud, "Look for 4 seconds\nDraw it from memory\nPass on only your drawing")
	pass_round.started.connect(_begin)
	pass_round.opened.connect(_opened)
	pass_round.time_up.connect(_time_up)
	restart()


func restart() -> void:
	phase = Phase.NONE
	sketch.clear()
	sketch.enabled = false
	pass_round.lobby()
	refresh()


## Less time each when there are many, so a round stays under five minutes.
func draw_time() -> float:
	return maxf(28.0 - (pass_round.people - 3) * 2.0, 14.0)


func _begin() -> void:
	if _deck.is_empty():
		_deck = range(Pictures.count())
		Words.shuffle(_deck, rng)
	original = Pictures.new(_deck.pop_back())
	order.assign(range(pass_round.people))
	Words.shuffle(order, rng)
	turn = 0
	drawings.clear()
	_hand()


func _hand() -> void:
	phase = Phase.NONE
	sketch.close()
	sketch.clear()
	pass_round.hand(order[turn], "Get ready to look for 4 seconds")


func _opened() -> void:
	phase = Phase.LOOK
	sketch.load_strokes(original.strokes if turn == 0 else drawings[-1])
	hud.message.text = "Remember this"
	pass_round.clock(LOOK)


func _time_up() -> void:
	if phase == Phase.LOOK:
		phase = Phase.DRAW
		sketch.clear()
		sketch.enabled = true
		hud.message.text = "Now draw it"
		hud.play("good")
		pass_round.offer("", [["Undo", sketch.undo], ["Done", keep, Ui.Kind.ACCENT]], 2)
		pass_round.clock(draw_time())
	elif phase == Phase.DRAW:
		hud.play("bad")
		keep()


func keep() -> void:
	sketch.close()
	drawings.append(sketch.strokes)
	turn += 1
	if turn < order.size():
		_hand()
		return
	pass_round.stop_clock()
	sketch.clear()
	phase = Phase.NONE
	hud.message.text = "All done"
	pass_round.say("Gather round", "See what became of the picture")
	pass_round.offer("", [["Show it", _show.bind(0), Ui.Kind.ACCENT]])


## Plays the chain back. Number 0 is the picture it began with.
func _show(number: int) -> void:
	pass_round.say("")
	if number > drawings.size():
		_vote()
		return
	phase = Phase.SHOW
	_shown = number
	_rest = REST
	if number == 0:
		hud.message.text = original.name
		sketch.load_strokes(original.strokes)
	else:
		hud.message.text = "Player %d drew" % (order[number - 1] + 1)
		sketch.replay(drawings[number - 1], REPLAY)
	hud.play("tick", 0.8 + number * 0.1)
	pass_round.offer("", [["Next", _show.bind(number + 1)]])


func _vote() -> void:
	phase = Phase.VOTE
	sketch.clear()
	_small.clear()
	_small.append(Sketch.picture(original.strokes, 18.0))
	for lines in drawings:
		_small.append(Sketch.picture(lines, 18.0))
	hud.message.text = "The whole chain"
	var players := order.map(func(who: int) -> Array: return [who, _win.bind(who)])
	pass_round.offer("Agree on the funniest mistake", players, Pass.columns_for(players.size()))
	hud.play("great")


func _win(who: int) -> void:
	pass_round.played()
	hud.finish_match("Player %d" % (who + 1), "Made the funniest mistake")


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	sketch.advance(delta)
	if phase == Phase.SHOW and not sketch.replaying:
		_rest -= delta
		if _rest <= 0.0:
			_show(_shown + 1)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	sketch.visible = phase in [Phase.LOOK, Phase.DRAW, Phase.SHOW] and not pass_round.covering
	sketch.place(pass_round.room())
	if _drawn != phase:
		_drawn = phase
		queue_redraw()


## The chain as small sheets, each with the mark of who drew it.
func _draw() -> void:
	if phase != Phase.VOTE or pass_round.covering:
		return
	var room := pass_round.room()
	var count := _small.size()
	var across := 1
	while room.size.x / across * ceili(float(count) / across) > room.size.y:
		across += 1
	var side := room.size.x / across
	var top := room.position.y + (room.size.y - side * ceili(float(count) / across)) / 2.0
	for i in count:
		var box := Rect2(room.position.x + i % across * side, top + i / across * side, side, side).grow(-6.0)
		draw_rect(box, Ui.ACCENT if i == 0 else Ui.DIM, false, 4.0)
		draw_mesh(_small[i], null, Transform2D(0.0, Vector2.ONE * box.size.x / 600.0, 0.0, box.position))
		if i > 0:
			Marks.draw(self, order[i - 1], box.position + Vector2(24, 24), 14.0)
