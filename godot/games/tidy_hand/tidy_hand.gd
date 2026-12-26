extends Node2D
## Tidy Hand: draw a card and put one away until the hand is tidy. Three or more
## of the same number are a set, three or more in a row of one suit are a run.
## Knock when what is loose counts seven or less. The game sorts the hand itself.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")
const Duel := preload("res://shared/duel.gd")
const Cards := preload("res://shared/cards.gd")
const Table := preload("res://shared/card_table.gd")

enum { DRAW, DROP, THINK, SHOW, REST, OVER }

const HELD := 7
const LIMIT := 7  # loose points with which one may knock
const TIDY := 10  # extra for nothing loose at all
const CAUGHT := 5  # extra for the other one if they are tidier
const GOAL := 50
const GOAL_TWO := 30  # the phone changes hands every turn, which takes time
const MOST := 12  # rounds

var rng := RandomNumberGenerator.new()
var phase := DRAW
var turn := 0
var starter := 1
var rounds := 0
var turns := 0
var deck: Array[int] = []
var pile: Array[int] = []
var hands: Array = [[], []]
var tidy: Array = [[], []]  # groups of cards that belong together
var chosen := -1
var fresh := -1  # just drawn
var taken: Array[int] = []  # what side 0 took from the pile, which all have seen

var hud := Hud.new()
var duel := Duel.new()
var table := Table.new()
var _wait := 0.0
var _said := ""
var _knock := false
var _result := ""


func _ready() -> void:
	hud.setup(self, "tidy_hand", "TIDY HAND", "")
	duel.setup(self, hud, GOAL)
	duel.plain = true
	table.setup(self, hud)
	table.picked.connect(_on_pick)
	table.seen.connect(_on_seen)
	table.laid.connect(lay_out)
	restart()


func restart() -> void:
	duel.begin("")
	rounds = 0
	starter = 1
	table.alone = not duel.two
	_new_round()


func _new_round() -> void:
	table.clear()
	table.view = 0 if table.alone else -1
	rounds += 1
	turns = 0
	deck = Cards.deck(rng)
	for side in 2:
		hands[side] = deck.slice(0, HELD)
		deck = deck.slice(HELD)
		_sort(side)
	pile = [deck.pop_back()]
	taken.clear()
	chosen = -1
	fresh = -1
	_said = ""
	_result = ""
	_knock = false
	starter = 1 - starter
	hud.play("whoosh")
	_show_score()
	_begin_turn(starter)


func goal() -> int:
	return GOAL_TWO if duel.two else GOAL


static func value(card: int) -> int:
	return mini(Cards.rank(card) + 1, 10)


# --- Sorting a hand ---------------------------------------------------------

## The groups that leave the fewest points loose: [points, groups].
static func arrange(hand: Array) -> Array:
	var sorted := hand.duplicate()
	sorted.sort()
	return _arrange(sorted, _groups(sorted), 0)


static func _groups(hand: Array) -> Array:
	var found := []
	# Runs: cards of a suit are neighbours in number, so sorted they are in a row.
	for i in hand.size():
		var line := [hand[i]]
		for j in range(i + 1, hand.size()):
			if hand[j] != line[-1] + 1 or Cards.suit(hand[j]) != Cards.suit(hand[i]):
				break
			line.append(hand[j])
			if line.size() >= 3:
				found.append(line.duplicate())
	var ranks := {}
	for card: int in hand:
		if not ranks.has(Cards.rank(card)):
			ranks[Cards.rank(card)] = []
		ranks[Cards.rank(card)].append(card)
	for same: Array in ranks.values():
		if same.size() >= 3:
			found.append(same)
		if same.size() == 4:
			for without: int in same:
				found.append(same.filter(func(card: int) -> bool: return card != without))
	return found


static func _arrange(hand: Array, groups: Array, from: int) -> Array:
	var loose := 0
	for card: int in hand:
		loose += value(card)
	var best := [loose, []]
	for i in range(from, groups.size()):
		var group: Array = groups[i]
		if not group.all(func(card: int) -> bool: return card in hand):
			continue
		var rest := hand.filter(func(card: int) -> bool: return card not in group)
		var after := _arrange(rest, groups, i + 1)
		if after[0] < best[0]:
			best = [after[0], [group] + after[1]]
	return best


static func loose_without(hand: Array, card: int) -> int:
	return arrange(hand.filter(func(one: int) -> bool: return one != card))[0]


## Groups first, then the loose ones by number.
func _sort(side: int) -> void:
	var plan := arrange(hands[side])
	tidy[side] = plan[1]
	var line: Array = []
	for group: Array in plan[1]:
		line.append_array(group)
	var loose: Array = hands[side].filter(func(card: int) -> bool: return card not in line)
	loose.sort_custom(func(a: int, b: int) -> bool: return Cards.rank(a) < Cards.rank(b) if Cards.rank(a) != Cards.rank(b) else a < b)
	line.append_array(loose)
	hands[side] = line


# --- Turns ------------------------------------------------------------------

func _begin_turn(side: int) -> void:
	turn = side
	turns += 1
	chosen = -1
	fresh = -1
	if side == 1 and not duel.two:
		phase = THINK
		_wait = 0.6
		table.open = []
		lay_out()
		return
	phase = DRAW
	table.pass_to(side, _said if _said != "" else "Only you may look")


func _on_seen(_side: int) -> void:
	if phase != DRAW:
		return
	_show_score()
	hud.show_hint(_said + ". Take a card" if _said != "" else "Take a card: from the deck, or the open one", 99.0)
	table.allow(["draw", pile[-1]])
	lay_out()


func _show_score() -> void:
	hud.title.text = "First to %d" % goal()
	hud.score("%d - %d" % duel.points)


func _who(side: int) -> String:
	return "Player %d" % (side + 1) if duel.two else ["You", "They"][side]


func _on_pick(what: Variant) -> void:
	if phase == DRAW:
		draw_card(what is int)
	elif phase == DROP:
		if what is int:
			if what == chosen:
				drop(chosen, false)
				return
			chosen = what
			hud.play("tap")
			_offer()
		else:
			drop(chosen, what == "knock")
	elif phase == REST and what is String:
		_after_round()


func draw_card(open_one: bool) -> void:
	duel.hide_switch()
	fresh = pile.pop_back() if open_one else deck.pop_back()
	_said = "%s took the %s" % [_who(turn), _call(fresh)] if open_one else "%s drew from the deck" % _who(turn)
	if open_one and turn == 0:
		taken.append(fresh)
	hands[turn].append(fresh)
	_sort(turn)
	hud.play("tick", 1.1)
	if turn == 1 and not duel.two:
		return
	phase = DROP
	# The least useful card is offered first.
	chosen = _worst(hands[turn])
	hud.show_hint("Now put one away", 99.0)
	_offer()


## The card without which the least is loose; of equals the highest.
static func _worst(hand: Array) -> int:
	var best := -1
	var least := 999
	for card: int in hand:
		var loose := loose_without(hand, card)
		if loose < least or loose == least and value(card) > value(best):
			least = loose
			best = card
	return best


func _offer() -> void:
	table.allow(hands[turn])
	table.open.append("drop")
	if loose_without(hands[turn], chosen) <= LIMIT:
		table.open.append("knock")
	lay_out()


func _call(card: int) -> String:
	return "%s of %s" % [["ace", "2", "3", "4", "5", "6", "7", "8", "9", "10", "jack", "queen", "king"][Cards.rank(card)],
		["spades", "hearts", "clubs", "diamonds"][Cards.suit(card)]]


func drop(card: int, knock: bool) -> void:
	hands[turn].erase(card)
	pile.append(card)
	_sort(turn)
	chosen = -1
	fresh = -1
	table.open = []
	hud.play("tap", 0.9)
	hud.buzz(10)
	_knock = knock and arrange(hands[turn])[0] <= LIMIT
	phase = SHOW
	_wait = 0.5
	if turn == 1 and not duel.two:
		hud.show_hint(_said, 5.0)
	lay_out()


func advance(delta: float) -> void:
	if table.advance(delta):
		return
	match phase:
		THINK:
			_wait -= delta
			if _wait <= 0.0:
				var skill := duel.skill()
				draw_card(wants(hands[1], pile[-1], skill))
				var plan := think(hands[1], taken, turns, skill)
				drop(plan[0], plan[1])
		SHOW:
			_wait -= delta
			if _wait <= 0.0:
				if _knock:
					_end_round()
				elif deck.size() <= 2:
					_nobody()
				else:
					_begin_turn(1 - turn)


func _nobody() -> void:
	_result = "No cards left: nobody scores"
	_show_hands()


func _end_round() -> void:
	var mine: int = arrange(hands[turn])[0]
	var theirs: int = arrange(hands[1 - turn])[0]
	var side := turn
	var worth := theirs - mine
	if mine == 0:
		worth = theirs + TIDY
		_result = "%s: all tidy! +%d" % [_who(turn), worth]
	elif mine < theirs:
		_result = "%s knocked: +%d" % [_who(turn), worth]
	else:
		side = 1 - turn
		worth = mine - theirs + CAUGHT
		_result = "%s caught %s: +%d" % [_who(side), "them" if side == 0 or duel.two else "you", worth]
	duel.points[side] += worth
	hud.play("great" if side == 0 or duel.two else "bad")
	hud.shake(5)
	_show_hands()


func _show_hands() -> void:
	phase = REST
	_show_score()
	hud.show_hint(_result, 99.0)
	table.everybody()
	table.allow(["next"])
	lay_out()


func _after_round() -> void:
	if duel.points.max() >= goal() or rounds >= MOST:
		phase = OVER
		table.open = []
		if duel.points[0] == duel.points[1]:
			hud.finish_match("A draw", "%d - %d" % duel.points)
		elif duel.two:
			hud.finish_match("Player %d wins" % (1 if duel.points[0] > duel.points[1] else 2), "%d - %d" % duel.points)
		else:
			duel.finish()
	else:
		_new_round()


# --- The computer -----------------------------------------------------------

## Would the open card make this hand tidier?
func wants(hand: Array, top: int, skill: float) -> bool:
	var now: int = arrange(hand)[0]
	var more := hand + [top]
	var after := loose_without(more, _worst(more))
	if rng.randf() < 0.25 * (1.0 - skill):
		return rng.randf() < 0.5
	return after <= now - lerpf(1.0, 4.0, skill) and _worst(more) != top


## Which card to put away and whether to knock. It knows its own hand and what
## the other one took from the pile, and nothing else.
func think(hand: Array, they_took: Array, turn_number: int, skill: float) -> Array:
	var best: int = hand[0]
	var most := -INF
	for card: int in hand:
		var rest := hand.filter(func(one: int) -> bool: return one != card)
		var mark := -float(arrange(rest)[0])
		# Pairs and neighbours may still become something.
		for one: int in rest:
			if Cards.rank(one) == Cards.rank(card) or Cards.suit(one) == Cards.suit(card) and absi(one - card) <= 2:
				mark -= 3.0 * skill
		for one: int in they_took:
			if Cards.rank(one) == Cards.rank(card) or Cards.suit(one) == Cards.suit(card) and absi(one - card) <= 2:
				mark -= 2.5 * skill
		mark += rng.randfn() * lerpf(6.0, 0.3, sqrt(skill))
		if mark > most:
			most = mark
			best = card
	var loose := loose_without(hand, best)
	var knock := loose <= LIMIT and (loose == 0 or loose <= 3 or turn_number <= 12 or rng.randf() < 0.4)
	if skill < 0.3 and loose > 0 and rng.randf() < 0.5:
		knock = false  # a beginner waits too long
	return [best, knock]


func _process(delta: float) -> void:
	advance(minf(delta, 0.033))


func refresh() -> void:
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _middle() -> Vector2:
	var room := hud.area()
	return Vector2(room.get_center().x, room.position.y + 290)


func lay_out() -> void:
	var room := hud.area()
	var mine: int = table.view if table.view in [0, 1] else 0
	var other := 1 - mine
	table.marks.clear()
	table.buttons.clear()
	table.origin = _middle() + Vector2(-110, 0)
	var shown := phase == REST and table.view == 9
	var row := Table.places(Rect2(room.position + Vector2(0, 34), Vector2(room.size.x, 126)), hands[other].size(), 84.0 if shown else 60.0, 8.0)
	for i in row.size():
		table.lay(hands[other][i], row[i], shown)
	for card in table.cards.keys():
		if card in pile and card != pile[-1] and (pile.size() < 2 or card != pile[-2]):
			table.take(card)
	for i in range(maxi(0, pile.size() - 2), pile.size()):
		table.lay(pile[i], Rect2(_middle() + Vector2(24, -100), Vector2(141, 200)), true)
	var low := Rect2(room.position.x, room.end.y - 448, room.size.x, 440)
	var held := Table.places(low, hands[mine].size(), 146.0, 13.0)
	var up := table.view == mine or shown
	for i in held.size():
		table.lay(hands[mine][i], held[i], up)
	if up:
		var groups: Array = tidy[mine]
		if phase == DROP and chosen >= 0:
			groups = arrange(hands[mine].filter(func(card: int) -> bool: return card != chosen))[1]
		for group: Array in groups:
			for card: int in group:
				table.marks[card] = "tidy"
	if shown:
		for group: Array in tidy[other]:
			for card: int in group:
				table.marks[card] = "tidy"
	if phase == DRAW and table.view == turn:
		table.buttons["draw"] = ["Draw", Rect2(_middle() + Vector2(-226, -48), Vector2(200, 96))]
	elif phase == DROP and table.view == turn:
		if chosen >= 0:
			table.marks[chosen] = "up"
		table.buttons["drop"] = ["Put away", Rect2(_middle() + Vector2(-316, 116 - 96), Vector2(300, 96))]
		if "knock" in table.open:
			table.buttons["knock"] = ["Knock", Rect2(_middle() + Vector2(-316, -96), Vector2(300, 96))]
	elif phase == REST:
		table.buttons["next"] = ["Go on", Rect2(_middle() + Vector2(-226, -48), Vector2(200, 96))]
	refresh()


func _draw() -> void:
	if table.cover.covering or phase == OVER:
		return
	var room := hud.area()
	var mine: int = table.view if table.view in [0, 1] else 0
	var names := ["Player 1", "Player 2"] if duel.two else ["You", "Rival %d" % duel._facing]
	var text: String = names[1 - mine]
	if phase == REST:
		text += ": %d loose" % arrange(hands[1 - mine])[0]
	Cards.text_at(self, Vector2(room.get_center().x, room.position.y + 12), text, 28, Color.WHITE)
	if table.buttons.is_empty() and not deck.is_empty():
		Cards.back(self, Rect2(_middle() + Vector2(-166, -92), Vector2(130, 184)))
	if table.view == mine or phase == REST:
		var hand: Array = hands[mine]
		var loose: int = arrange(hand)[0] if phase != DROP or chosen < 0 else loose_without(hand, chosen)
		Cards.text_at(self, Vector2(room.get_center().x, room.end.y - 478), "Loose: %d%s" % [loose, "" if loose <= LIMIT else "   Knock at %d or less" % LIMIT],
			30, Color.WHITE)
