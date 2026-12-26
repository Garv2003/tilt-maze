extends Node2D
## Secret Nine: a prize card lies on the table. Both choose one of the same nine
## cards in secret; the higher one takes the prize, and both cards are gone. So
## it is all about guessing what the other one will do.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Cards := preload("res://shared/cards.gd")
const Table := preload("res://shared/card_table.gd")

enum { PLAY, THINK, SHOW, REST, OVER }

const NINE := 9  # cards from 2 to 10
const PRIZE := 3  # suit of the prizes; the sides have 0 and 1

var rng := RandomNumberGenerator.new()
var phase := PLAY
var turn := 0
var first := 0  # chooses first in this round
var rounds := 0
var prizes: Array[int] = []  # still to come
var pot: Array[int] = []  # to be won now; more than one after a tie
var hands: Array = [[], []]
var chosen: Array[int] = [-1, -1]
var habit := 0.5  # by how much the person went over the prize so far

var hud := Hud.new()
var duel := Duel.new()
var table := Table.new()
var _wait := 0.0
var _plan := -1
var _picked := -1


func _ready() -> void:
	hud.setup(self, "blind_bids", "SECRET NINE", "")
	duel.setup(self, hud, 1)
	duel.plain = true
	table.setup(self, hud)
	table.picked.connect(_on_pick)
	table.seen.connect(_on_seen)
	table.laid.connect(lay_out)
	restart()


static func number(card: int) -> int:
	return Cards.rank(card) + 1


static func card_of(suit: int, worth: int) -> int:
	return suit * 13 + worth - 1


func restart() -> void:
	table.clear()
	duel.begin("")
	table.alone = not duel.two
	table.view = 0 if table.alone else -1
	rounds = 0
	habit = 0.5
	pot.clear()
	hands = [[], []]
	prizes.clear()
	for worth in range(2, NINE + 2):
		hands[0].append(card_of(0, worth))
		hands[1].append(card_of(1, worth))
		prizes.append(card_of(PRIZE, worth))
	for i in range(prizes.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept := prizes[i]
		prizes[i] = prizes[j]
		prizes[j] = kept
	first = 0
	_new_round()


func _new_round() -> void:
	rounds += 1
	pot.append(prizes.pop_back())
	chosen = [-1, -1]
	_picked = -1
	# The computer makes up its mind before you have chosen anything.
	if not duel.two:
		_plan = think(hands[1], hands[0], worth(), habit, duel.skill())
	_begin_turn(first)


func worth() -> int:
	var sum := 0
	for card in pot:
		sum += number(card)
	return sum


func _begin_turn(side: int) -> void:
	turn = side
	phase = PLAY
	table.pass_to(side, "Prize: %d. Choose in secret" % worth())


func _on_seen(_side: int) -> void:
	_show_score()
	hud.show_hint("The higher card takes the %d" % worth() if pot.size() == 1 else "A tie before: now %d for the higher card" % worth(), 99.0)
	_offer()


func _show_score() -> void:
	hud.title.text = "Round %d of %d" % [rounds, NINE]
	hud.score("%d - %d" % duel.points)


func _offer() -> void:
	table.allow(hands[turn])
	if _picked >= 0:
		table.open.append("go")
	lay_out()


func _on_pick(what: Variant) -> void:
	if phase != PLAY:
		return
	if what is String or what == _picked:
		choose(_picked)
	else:
		_picked = what
		hud.play("tap")
		_offer()


## This side has decided. Nobody else learns what it was yet.
func choose(card: int) -> void:
	chosen[turn] = card
	_picked = -1
	table.open = []
	duel.hide_switch()
	hud.play("tick")
	if not duel.two:
		chosen[1] = _plan
		phase = THINK
		_wait = 0.5
		lay_out()
	elif chosen[1 - turn] < 0:
		_begin_turn(1 - turn)
	else:
		phase = THINK
		_wait = 0.4
		lay_out()


func advance(delta: float) -> void:
	if table.advance(delta):
		return
	if phase == PLAY or phase == OVER:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	match phase:
		THINK:
			_reveal()
		SHOW:
			for side in 2:
				table.take(chosen[side])
			if pot.is_empty():
				for card in table.cards.keys():
					if Cards.suit(card) == PRIZE:
						table.take(card)
			chosen = [-1, -1]
			if prizes.is_empty():
				phase = REST
				_wait = 0.3
				lay_out()
			else:
				# Whoever chose last still has the phone, so they go on.
				first = 1 - first if duel.two else 0
				_new_round()
		REST:
			phase = OVER
			_finish()


func _reveal() -> void:
	phase = SHOW
	_wait = 1.9
	for side in 2:
		hands[side].erase(chosen[side])
	var by := number(chosen[0]) - number(chosen[1])
	habit = lerpf(habit, clampf(number(chosen[0]) - worth(), -4.0, 4.0), 0.3)
	if by == 0:
		hud.show_hint("The same! The prize stays for the next round" if not prizes.is_empty() else "The same: nobody gets it", 3.0)
		hud.play("tick", 0.6)
	else:
		var side := 0 if by > 0 else 1
		duel.points[side] += worth()
		var who: String = "Player %d takes" % (side + 1) if duel.two else ["You take", "They take"][side]
		hud.show_hint("%s %d" % [who, worth()], 3.0)
		hud.play("good" if side == 0 or duel.two else "bad")
		hud.buzz(20)
		_won = side
		lay_out()
		pot.clear()
		_show_score()
		return
	_won = -1
	lay_out()


var _won := -1  # who took the prize that is on show


func _finish() -> void:
	if duel.points[0] == duel.points[1]:
		hud.finish_match("A draw", "%d - %d" % duel.points)
	elif duel.two:
		hud.finish_match("Player %d wins" % (1 if duel.points[0] > duel.points[1] else 2), "%d - %d" % duel.points)
	else:
		duel.finish()


# --- The computer -----------------------------------------------------------

## Both sides' cards are known to both, because all start with the same nine.
## What the other one chooses it can only guess, from the prize and from what
## they did before.
func think(mine: Array, theirs: Array, prize: int, over: float, skill: float) -> int:
	var best: int = mine[0]
	var most := -INF
	var likely := []
	var all := 0.0
	for card: int in theirs:
		var chance := exp(-absf(number(card) - (prize + over)) / 1.7)
		likely.append(chance)
		all += chance
	for card: int in mine:
		var mark := 0.0
		if skill < 0.05:
			mark = -absf(number(card) - prize) * 1.2
		else:
			for i in theirs.size():
				var by := signi(number(card) - number(theirs[i]))
				mark += likely[i] / all * prize * by * 0.5
			# A high card is missed later on.
			mark -= number(card) * lerpf(0.25, 0.62, skill)
		mark += rng.randfn() * lerpf(3.4, 0.7, skill)
		if mark > most:
			most = mark
			best = card
	return best


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _spot(side: int, mine: int) -> Rect2:
	var middle := _middle()
	return Rect2(middle + Vector2(-300 if side == mine else 164, -97), Vector2(136, 193))


func _middle() -> Vector2:
	var room := hud.area()
	return Vector2(room.get_center().x, room.position.y + 330)


## The cards somebody still has are no secret. What they chose now is: until
## both have chosen it stays among the others here, and only a back is shown.
func lay_out() -> void:
	var room := hud.area()
	var mine: int = table.view if table.view in [0, 1] else 0
	var other := 1 - mine
	table.marks.clear()
	table.buttons.clear()
	var row := Table.places(Rect2(room.position + Vector2(0, 38), Vector2(room.size.x, 100)), hands[other].size(), 66.0, 7.0)
	for i in row.size():
		table.lay(hands[other][i], row[i], true)
	var low := Rect2(room.position.x, room.end.y - 420, room.size.x, 415)
	var held := Table.places(low, hands[mine].size(), 124.0, 10.0)
	for i in held.size():
		table.lay(hands[mine][i], held[i], true)
	var step := minf(58.0, 170.0 / maxi(1, pot.size() - 1))
	for i in pot.size():
		table.origin = Vector2(room.get_center().x, room.position.y - 200)
		table.lay(pot[i], Rect2(_middle() + Vector2(-70 + (i - (pot.size() - 1) / 2.0) * step, -100), Vector2(140, 199)), true)
	if phase == SHOW:
		for side in 2:
			table.lay(chosen[side], _spot(side, mine), true)
			if _won == side:
				table.marks[chosen[side]] = "pick"
	elif phase == PLAY and table.view == turn and _picked >= 0:
		table.marks[_picked] = "up"
		table.buttons["go"] = ["Choose the %d" % number(_picked), Rect2(room.get_center().x - 170, room.end.y - 530, 340, 96)]
	refresh()


func _draw() -> void:
	if table.cover.covering or phase == OVER:
		return
	var room := hud.area()
	var mine: int = table.view if table.view in [0, 1] else 0
	var names := ["Player 1", "Player 2"] if duel.two else ["You", "Rival %d" % duel._facing]
	Cards.text_at(self, Vector2(room.get_center().x, room.position.y + 14), "%s can still play" % names[1 - mine], 28, Color(1, 1, 1, 0.8))
	for side in 2:
		var spot := _spot(side, mine)
		# In one's own turn the other place shows only whether they have chosen.
		var ready: bool = chosen[side] >= 0 or side == 1 and not duel.two
		if phase != SHOW and ready:
			Cards.back(self, spot)
		else:
			Cards.slot(self, spot, 0.3)
		Cards.text_at(self, spot.get_center() + Vector2(0, 120), names[side], 28, Ui.ACCENT if side == mine else Color.WHITE)
	Cards.text_at(self, _middle() + Vector2(0, -126), "Prize", 32, Color.WHITE)
