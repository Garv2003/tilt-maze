extends Node2D
## Who Drew It?: everyone draws the same simple thing in eight seconds. Then the
## drawings come up in a random order, and each person says whose one of them is.
## The guesser may ask around, and the artist may lie.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Sketch := preload("res://shared/sketch.gd")
const Words := preload("res://shared/words.gd")

const DRAW := 8.0  # seconds, from the first touch
const WAITING := 10.0  # and at most this long before it
const GOOD_EYE := 2  # for the guesser
const KNOWN := 1  # for an artist who was recognised
const FOOLED := 2  # for one who was not

enum Phase { NONE, READY, DRAW, GUESS, TOLD, WALL }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var thing := ""
var order: Array[int] = []  # who draws when
var drawings := {}  # player -> lines
var line_up: Array[int] = []  # artists in the order their drawings are shown
var guessers: Array[int] = []  # who guesses each of them, never the artist
var turn := 0
var played := 0

var hud := Hud.new()
var pass_round := Pass.new()
var sketch := Sketch.new()
var _things: Array = []
var _wall: Array[ArrayMesh] = []
var _drawn := -1  # the phase last painted


func _ready() -> void:
	hud.setup(self, "who_drew_it", "WHO DREW IT?", "DRAW AS USUAL, OR FOOL EVERYONE")
	add_child(sketch)
	pass_round.setup(hud, "All draw the same thing\nWhose is whose?\nFool them, or be recognised")
	pass_round.started.connect(func() -> void:
		played = 0
		_begin())
	pass_round.opened.connect(_opened)
	pass_round.time_up.connect(_time_up)
	sketch.began.connect(_first_touch)
	restart()


func restart() -> void:
	phase = Phase.NONE
	sketch.close()
	sketch.clear()
	drawings.clear()
	pass_round.lobby()
	refresh()


func rounds() -> int:
	return 3 if pass_round.people <= 4 else (2 if pass_round.people <= 6 else 1)


func _begin() -> void:
	if _things.is_empty():
		_things = Words.EASY.duplicate()
		Words.shuffle(_things, rng)
	thing = _things.pop_back()
	order.assign(range(pass_round.people))
	Words.shuffle(order, rng)
	drawings.clear()
	turn = 0
	_hand()


func _hand() -> void:
	phase = Phase.NONE
	sketch.close()
	sketch.clear()
	pass_round.hand(order[turn], "Draw %s in 8 seconds" % thing)


func _opened() -> void:
	phase = Phase.READY
	sketch.enabled = true
	hud.message.text = "Draw %s" % thing
	pass_round.offer("The clock starts when you do", [["Done", keep]])
	pass_round.clock(WAITING)


func _first_touch() -> void:
	if phase == Phase.READY:
		phase = Phase.DRAW
		pass_round.clock(DRAW)


func _time_up() -> void:
	if phase in [Phase.READY, Phase.DRAW]:
		hud.play("bad")
		keep()


func keep() -> void:
	sketch.close()
	pass_round.stop_clock()
	drawings[order[turn]] = sketch.strokes
	turn += 1
	if turn < order.size():
		_hand()
		return
	sketch.clear()
	phase = Phase.NONE
	_line_up()
	turn = 0
	hud.message.text = "All drawn"
	pass_round.say("Gather round", "Keep a straight face")
	pass_round.offer("", [["Show the first", _show, Ui.Kind.ACCENT]])


## Everybody guesses once and nobody gets their own.
func _line_up() -> void:
	line_up.assign(range(pass_round.people))
	Words.shuffle(line_up, rng)
	guessers.assign(line_up)
	guessers.append(guessers.pop_front())
	# Mixed in pairs, or the next guesser would always be the last artist.
	for i in guessers.size():
		var j := rng.randi_range(0, guessers.size() - 1)
		if guessers[i] != line_up[j] and guessers[j] != line_up[i]:
			var kept := guessers[i]
			guessers[i] = guessers[j]
			guessers[j] = kept


func _show() -> void:
	pass_round.say("")
	phase = Phase.GUESS
	sketch.load_strokes(drawings[line_up[turn]])
	var guesser := guessers[turn]
	hud.message.text = "Player %d guesses" % (guesser + 1)
	hud.play("tick", 0.8 + turn * 0.08)
	var others := range(pass_round.people)
	others.erase(guesser)
	pass_round.offer("Who drew this one?",
		others.map(func(who: int) -> Array: return [who, guess.bind(who)]), Pass.columns_for(others.size()))


func guess(who: int) -> void:
	phase = Phase.TOLD
	var artist := line_up[turn]
	var right := who == artist
	hud.message.text = "Player %d drew it" % (artist + 1)
	if right:
		pass_round.score(guessers[turn], GOOD_EYE)
		pass_round.score(artist, KNOWN)
		hud.play("great")
	else:
		pass_round.score(artist, FOOLED)
		hud.play("bad")
	hud.burst(sketch.sheet().get_center(), Ui.ACCENT, 20 if right else 0)
	turn += 1
	var line := "Right! Player %d gets %d, the artist %d" % [guessers[turn - 1] + 1, GOOD_EYE, KNOWN] if right \
		else "Fooled! %d points for player %d" % [FOOLED, artist + 1]
	pass_round.offer(line, [["Next" if turn < line_up.size() else "See them all", _show if turn < line_up.size() else _hang, Ui.Kind.ACCENT]])


func _hang() -> void:
	phase = Phase.WALL
	played += 1
	sketch.clear()
	_wall.clear()
	for who in pass_round.people:
		_wall.append(Sketch.picture(drawings[who], 18.0))
	hud.message.text = "Seen as %s" % thing
	var last := played >= rounds()
	pass_round.offer("", [["See the points" if last else "Next round", pass_round.finish if last else _begin, Ui.Kind.ACCENT]])


func advance(delta: float) -> void:
	if not hud.is_open():
		pass_round.advance(delta)


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))
	refresh()


func refresh() -> void:
	sketch.visible = phase in [Phase.READY, Phase.DRAW, Phase.GUESS, Phase.TOLD] and not pass_round.covering
	sketch.place(pass_round.room())
	if _drawn != phase:
		_drawn = phase
		queue_redraw()


func _draw() -> void:
	if phase != Phase.WALL or pass_round.covering:
		return
	var room := pass_round.room()
	var count := _wall.size()
	var across := 1
	while room.size.x / across * ceili(float(count) / across) > room.size.y:
		across += 1
	var side := room.size.x / across
	var top := room.position.y + (room.size.y - side * ceili(float(count) / across)) / 2.0
	for i in count:
		var box := Rect2(room.position.x + i % across * side, top + i / across * side, side, side).grow(-6.0)
		draw_rect(box, Ui.DIM, false, 4.0)
		draw_mesh(_wall[i], null, Transform2D(0.0, Vector2.ONE * box.size.x / 600.0, 0.0, box.position))
		Marks.draw(self, i, box.position + Vector2(26, 26), 15.0)
