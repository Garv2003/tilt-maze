extends Node2D
## Blank One: everyone looks at the same word except one person, whose card is
## blank. Each says one clue word aloud, all point at once, and the card of the
## one with the most fingers is turned over.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Marks := preload("res://shared/marks.gd")
const Shapes := preload("res://shared/shapes.gd")
const Shuffle := preload("res://shared/words.gd")
const Words := preload("res://games/blank_one/words.gd")
const Page := preload("res://shared/page.gd")

const GOT_AWAY := 3
const CAUGHT := 1  # for each of the others
const STOLEN := 2
const CHOICES := 8
const BEAT := 0.8  # seconds between three, two, one
const FLIP := 1.9  # seconds until a card has turned over
const TURN := 0.4  # of which it really turns this long
const REST := 1.5  # an innocent card is seen this long before the blank one

enum Phase { NONE, LOOK, GATHER, TALK, ARGUE, COUNT, PICK, FLIP, TOLD, GUESS, END }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var word := ""
var kind := ""
var blank := 0
var order: Array[int] = []
var turn := 0
var played := 0
var accused := -1

var hud := Hud.new()
var pass_round := Pass.new()
var _deck: Array = []  # words not used yet
var _time := 0.0


func _ready() -> void:
	hud.setup(self, "blank_one", "BLANK ONE", "ONE OF YOU HAS A BLANK CARD")
	Shapes.prepare(self)
	pass_round.setup(hud, "All get the same word, one gets a blank\nSay one clue word each\nPoint at the blank one")
	pass_round.started.connect(func() -> void:
		played = 0
		_begin())
	pass_round.opened.connect(_opened)
	get_viewport().size_changed.connect(queue_redraw)
	restart()


func restart() -> void:
	word = ""
	_go(Phase.NONE)
	pass_round.lobby()


func _go(to: Phase) -> void:
	phase = to
	_time = 0.0
	queue_redraw()


func rounds() -> int:
	return 3 if pass_round.people <= 6 else 2


## Few people give two clues each, or there would be little to go on.
func laps() -> int:
	return 2 if pass_round.people <= 4 else 1


func _begin() -> void:
	if _deck.is_empty():
		for name: String in Words.KINDS:
			for one: String in Words.KINDS[name]:
				_deck.append([one, name])
		Shuffle.shuffle(_deck, rng)
	var card: Array = _deck.pop_back()
	word = card[0]
	kind = card[1]
	order.assign(range(pass_round.people))
	Shuffle.shuffle(order, rng)
	blank = rng.randi_range(0, pass_round.people - 1)
	# Going first with nothing to go on is hard, so it happens half as often.
	if order[0] == blank and rng.randf() < 0.5:
		order.append(order.pop_front())
	turn = 0
	accused = -1
	_go(Phase.LOOK)
	pass_round.hand(0)


## Whether only the person holding the device may look.
func private() -> bool:
	return phase == Phase.LOOK


func _opened() -> void:
	hud.message.text = "Your card"
	pass_round.offer("%s. %s" % [kind, "Act as if you know!" if pass_round.player == blank else "One card is blank."],
		[["Hide it", _seen, Ui.Kind.ACCENT]])
	queue_redraw()


func _seen() -> void:
	if pass_round.player + 1 < pass_round.people:
		pass_round.hand(pass_round.player + 1)
		return
	_go(Phase.GATHER)
	hud.message.text = kind
	pass_round.say("Put it in the middle", "One of you has a blank card.\nPlayer %d says the first clue" % (order[0] + 1))
	pass_round.offer("", [["Begin", _next_clue, Ui.Kind.ACCENT]])


func _next_clue() -> void:
	if turn == order.size() * laps():
		_go(Phase.ARGUE)
		pass_round.say("Who has the blank?", "Talk about it. When you are ready,\nall point at the same moment")
		pass_round.offer("", [["Count to three", _count, Ui.Kind.ACCENT]])
		return
	_go(Phase.TALK)
	var who := order[turn % order.size()]
	turn += 1
	hud.play("tick", 0.8 + turn * 0.05)
	pass_round.say("Player %d" % (who + 1), "Say one clue word aloud,\nbut never the word on your card", who)
	pass_round.offer("", [["Next", _next_clue]])


func _count() -> void:
	_go(Phase.COUNT)
	pass_round.say("")
	pass_round.offer("", [])
	hud.play("tick", 0.8)


func _point() -> void:
	_go(Phase.PICK)
	hud.message.text = "Point now!"
	hud.play("great")
	hud.buzz(30)
	var list := range(pass_round.people).map(func(who: int) -> Array: return [who, accuse.bind(who)])
	list.append(["A tie", accuse.bind(-1)])
	pass_round.offer("Who has the most fingers?", list, Pass.columns_for(list.size()))


## -1 when two have as many fingers, which lets the blank one go.
func accuse(who: int) -> void:
	accused = who
	hud.message.text = kind
	pass_round.offer("", [])
	if who < 0:
		_got_away("Nobody is caught.")
		return
	_go(Phase.FLIP)
	hud.message.text = "Turn it over"
	hud.play("tick", 0.7)


func _flipped() -> void:
	if accused != blank:
		_go(Phase.TOLD)
		hud.play("bad")
		hud.message.text = "Not blank!"
		return
	_go(Phase.GUESS)
	hud.play("great")
	hud.message.text = "Caught!"
	hud.burst(_middle(), Ui.ACCENT, 20)
	pass_round.offer("Player %d: guess the word for %d points" % [blank + 1, STOLEN],
		_among().map(func(one: String) -> Array: return [one, _guess.bind(one)]), 2)


## The word among others of its kind.
func _among() -> Array:
	var rest: Array = Words.KINDS[kind].duplicate()
	rest.erase(word)
	Shuffle.shuffle(rest, rng)
	rest = rest.slice(0, CHOICES - 1)
	rest.insert(rng.randi_range(0, rest.size()), word)
	return rest


func _guess(one: String) -> void:
	if one == word:
		pass_round.score(blank, STOLEN)
		_reveal("Right!", "Player %d gets %d points" % [blank + 1, STOLEN], "great")
	else:
		for who in pass_round.people:
			if who != blank:
				pass_round.score(who, CAUGHT)
		_reveal("Wrong!", "Not %s. %d point for all the others" % [one.to_lower(), CAUGHT], "good")


func _got_away(why: String) -> void:
	pass_round.score(blank, GOT_AWAY)
	_reveal("Got away!", "%s %d points for player %d" % [why, GOT_AWAY, blank + 1], "good")


func _reveal(headline: String, detail: String, cue: String) -> void:
	_go(Phase.END)
	played += 1
	hud.message.text = headline
	hud.play(cue)
	var more := played < rounds()
	pass_round.offer(detail, [["Next round" if more else "See the points", _begin if more else pass_round.finish, Ui.Kind.ACCENT]])


func advance(delta: float) -> void:
	if hud.is_open():
		return
	pass_round.advance(delta)
	var before := _time
	_time += delta
	match phase:
		Phase.COUNT:
			if _time >= BEAT * 3.0:
				_point()
			elif int(before / BEAT) != int(_time / BEAT):
				hud.play("tick", 0.8 + 0.2 * int(_time / BEAT))
				queue_redraw()
		Phase.FLIP:
			if _time >= FLIP:
				_flipped()
			elif _time >= FLIP - TURN:
				queue_redraw()
			elif int(before / 0.5) != int(_time / 0.5):
				hud.play("tick", 0.7 + 0.15 * int(_time / 0.5))
		Phase.TOLD:
			if _time >= REST:
				_got_away("Player %d had the word." % (accused + 1))


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	pass


func _middle() -> Vector2:
	return Page.stage(hud, 4 if phase in [Phase.FLIP, Phase.TOLD, Phase.GUESS] else 1).get_center()


func _draw() -> void:
	if pass_round.covering or pass_round.waiting:
		return
	var middle := _middle()
	match phase:
		Phase.LOOK:
			_card(middle, Vector2(560, 360), "" if pass_round.player == blank else word)
		Phase.TALK:
			_queue()
		Phase.COUNT:
			Page.words(self, middle, str(3 - int(_time / BEAT)), 300)
		Phase.FLIP:
			var part := clampf((_time - FLIP + TURN) / TURN, 0.0, 1.0)
			_card(middle, Vector2(460, 300), "" if accused == blank else word, accused, part)
		Phase.TOLD, Phase.GUESS:
			_card(middle, Vector2(460, 300), "" if accused == blank else word, accused)
		Phase.PICK:
			Page.words(self, Page.stage(hud, 3).get_center(), "Point!", 170)
		Phase.END:
			Page.words(self, middle - Vector2(0, 330), "The word was", 34)
			_card(middle - Vector2(0, 160), Vector2(460, 250), word)
			_card(middle + Vector2(0, 180), Vector2(460, 250), "", blank)


## Who has spoken, who speaks and who comes next.
func _queue() -> void:
	var room: Rect2 = hud.area()
	var step := minf(room.size.x / order.size(), 100.0)
	var left := room.get_center().x - step * (order.size() - 1) / 2.0
	var now := (turn - 1) % order.size()
	for i in order.size():
		var at := Vector2(left + i * step, room.position.y + 50)
		Marks.draw(self, order[i], at, 20.0, Ui.ACCENT if i == now else (Ui.DIM if i < now else Color.WHITE))
		if i == now:
			draw_rect(Rect2(at + Vector2(-20, 34), Vector2(40, 6)), Ui.ACCENT)
	if laps() > 1:
		Page.words(self, Vector2(room.get_center().x, room.position.y + 130), "Clue %d of %d" % [(turn - 1) / order.size() + 1, laps()], 30, Color(1, 1, 1, 0.75))


## A card, seen from the back until half of the turn is done. The name of its
## owner stands below, if there is one.
func _card(at: Vector2, size: Vector2, text: String, owner_of := -1, part := 1.0) -> void:
	var wide := size.x * absf(cos(part * PI))
	var box := Rect2(at - Vector2(wide, size.y) / 2.0, Vector2(wide, size.y))
	if wide > 60.0:
		Shapes.bar(self, box, 30.0, Color.WHITE)
	if part < 0.5:
		if wide > 60.0:
			Shapes.bar(self, box.grow(-6.0), 25.0, Color.BLACK)
		if part < 0.1:
			Page.player(self, owner_of, at, 60.0)
	elif part >= 1.0:
		Page.words(self, at, text, 92, Color.BLACK, size.x - 50.0)
	if owner_of >= 0:
		Page.words(self, at + Vector2(0, size.y / 2.0 + 38), "Player %d" % (owner_of + 1), 36)
