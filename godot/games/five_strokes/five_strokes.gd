extends Node2D
## Five Strokes: two teams, one word. Both artists see it and bid down: "I can do
## it in four". The lowest bidder has to, while their team guesses out loud.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Pass := preload("res://shared/pass.gd")
const Sketch := preload("res://shared/sketch.gd")
const Words := preload("res://shared/words.gd")

const FIRST_BID := 5
const TIME := 40.0
const GOAL := 3

enum Phase { NONE, WORD, BID, DRAW, END }

var rng := RandomNumberGenerator.new()
var phase := Phase.NONE
var word := ""
var kind := ""
var bid := FIRST_BID
var side := 0  # the team that holds the bid, then the one that draws
var played := 0
var artists: Array[int] = [0, 1]
var got_it := false

var hud := Hud.new()
var pass_round := Pass.new()
var sketch := Sketch.new()
var _seen_words := {}
var _pips := -1


func _ready() -> void:
	hud.setup(self, "five_strokes", "FIVE STROKES", "DRAW IT IN FEWER STROKES THAN THEM")
	add_child(sketch)
	sketch.real_lines = true
	pass_round.setup(hud, "Two artists see one word\nWho needs fewer strokes?\nThat team has to guess it", 4, 4)
	pass_round.started.connect(func() -> void:
		played = 0
		_seen_words.clear()
		_begin())
	pass_round.opened.connect(_opened)
	pass_round.time_up.connect(_fail)
	restart()


func restart() -> void:
	phase = Phase.NONE
	word = ""
	sketch.close()
	sketch.clear()
	pass_round.lobby()
	refresh()


## The next artist of each team, in turn.
func _artist(team: int) -> int:
	var size := (pass_round.people + 1 - team) / 2
	return played % size * 2 + team


func _begin() -> void:
	sketch.clear()
	while word == "" or _seen_words.has(word):
		var found := Words.pick(rng)
		word = found[0]
		kind = found[1]
	_seen_words[word] = true
	artists = [_artist(0), _artist(1)]
	bid = FIRST_BID
	side = played % 2
	phase = Phase.WORD
	pass_round.hand(artists[side], "Both look at the word. Nobody else", artists[1 - side])


func _opened() -> void:
	pass_round.say(word, "Do not say it")
	pass_round.offer("", [["Hide it", _bidding, Ui.Kind.ACCENT]])


## The team on turn has said it can do it in `bid` strokes. The other one goes
## lower or lets them try.
func _bidding() -> void:
	phase = Phase.BID
	var other := 1 - side
	hud.message.text = "%d - %d" % pass_round.points
	pass_round.say("%s:\n%d stroke%s" % [Pass.TEAMS[side], bid, "" if bid == 1 else "s"],
		"Player %d, can you do better?" % (artists[other] + 1), artists[other])
	var list := []
	if bid > 1:
		list.append(["I can do it in %d" % (bid - 1), _lower, Ui.Kind.ACCENT])
	list.append(["Let them try", _settle])
	pass_round.offer("", list)


func _lower() -> void:
	bid -= 1
	side = 1 - side
	hud.play("good", 1.6 - bid * 0.12)
	if bid == 1:
		_settle()
	else:
		_bidding()


func _settle() -> void:
	phase = Phase.NONE
	pass_round.say("%d stroke%s" % [bid, "" if bid == 1 else "s"],
		"Player %d draws.\n%s guess out loud" % [artists[side] + 1, Pass.TEAMS[side]], artists[side])
	pass_round.offer("", [["Start", _start, Ui.Kind.ACCENT]])


func _start() -> void:
	pass_round.say("")
	phase = Phase.DRAW
	sketch.clear()
	sketch.most_strokes = bid
	sketch.enabled = true
	hud.message.text = Pass.TEAMS[side]
	pass_round.offer("%s, in %d stroke%s" % [kind, bid, "" if bid == 1 else "s"],
		[["Give up", _fail], ["They got it", _guessed, Ui.Kind.ACCENT]], 2)
	pass_round.clock(TIME)
	queue_redraw()


func _guessed() -> void:
	_finish_round(true)


func _fail() -> void:
	if phase == Phase.DRAW:
		_finish_round(false)


func _finish_round(right: bool) -> void:
	got_it = right
	phase = Phase.END
	sketch.close()
	pass_round.stop_clock()
	played += 1
	var team := side if right else 1 - side
	pass_round.score(team, 1)
	hud.play("great" if right else "bad")
	if right:
		hud.burst(sketch.sheet().get_center(), Ui.ACCENT, 24)
	hud.message.text = "%d - %d" % pass_round.points
	pass_round.offer("It was: %s. Point for %s" % [word, Pass.TEAMS[team].to_lower()], [
		["Next word" if pass_round.points.max() < GOAL else "Finish", _go_on, Ui.Kind.ACCENT]])


func _go_on() -> void:
	if pass_round.points.max() < GOAL:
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
	sketch.visible = phase in [Phase.DRAW, Phase.END] and not pass_round.covering
	sketch.place(pass_round.room().grow_individual(0, -44, 0, 0))
	var pips := sketch.strokes.size() if phase == Phase.DRAW else -1
	if pips != _pips:
		_pips = pips
		queue_redraw()


## Strokes left, as short bars above the sheet.
func _draw() -> void:
	if phase != Phase.DRAW or pass_round.covering:
		return
	var sheet := sketch.sheet()
	var wide := 64.0
	for i in bid:
		var at := Vector2(sheet.get_center().x + (i - (bid - 1) / 2.0) * (wide + 16.0), sheet.position.y - 24.0)
		var left := i < bid - sketch.strokes.size()
		var bar := Rect2(at - Vector2(wide / 2.0, 7), Vector2(wide, 14))
		draw_rect(bar, Ui.ACCENT if left else Ui.DIM, left, -1.0 if left else 3.0)
