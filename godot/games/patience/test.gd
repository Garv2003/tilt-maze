extends RefCounted

const Game := preload("res://games/patience/patience.gd")
const Cards := preload("res://shared/cards.gd")

var _wait := 0


## Plays the known way without hurrying; the end then plays itself.
func step(game: Node) -> void:
	_wait += 1
	if _wait % 14 == 0 and not game.done and not game.is_settled():
		var what: Vector3i = game.suggest()
		if what.x == Game.STOCK:
			game.draw()
		elif what.x != Game.NONE:
			game.move(what.x, what.y, what.z)
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	_deals(t)
	_rules(t)
	_undo(t)
	_stuck(t)
	_by_hand(t)
	# Through the finish, with turning one card and three.
	for number in [1, 24]:
		var game: Node = t.open("patience")
		game.deal(number)
		for frame in 60 * 120:
			if game.hud.is_open():
				break
			step(game)
		t.check(game.won() and game.hud.is_open(), "bot wins deal %d" % number)
		t.check(game.moves <= game.target, "in no more than the target")
		game.free()


## Every shipped way to win is replayed under the game's own rules.
func _deals(t: RefCounted) -> void:
	var all := Game.deals()
	t.check(all.size() >= 200, "enough deals, got %d" % all.size())
	var game: Node = t.open("patience")
	var seen := {}
	for number in range(1, all.size() + 1):
		var deck := Game.deck_of(number)
		var whole := {}
		for card in deck:
			whole[card] = true
		t.check(whole.size() == 52 and whole.has(0) and whole.has(51), "deal %d has 52 cards" % number)
		t.check(not seen.has(deck), "deal %d is new" % number)
		seen[deck] = true
	# All of them would take too long; each run takes other ones.
	var first := Time.get_ticks_usec() % 5
	for i in range(first, all.size(), 5):
		_replay(t, game, i + 1)
	for number in [1, 2, 3, all.size(), all.size() + 1, all.size() * 5 + 30, all.size() * 7 + 2, all.size() * 9 + 4]:
		_replay(t, game, number)
	t.check(Game.deck_of(1) != Game.deck_of(all.size() + 1), "later rounds look new")
	for number in range(1, 21):
		t.check(all[number - 1].turn == 1, "deal %d turns one card" % number)
	game.free()


func _replay(t: RefCounted, game: Node, number: int) -> void:
	game.deal(number)
	for step in game.path:
		var what := Game.read_step(step)
		if what.x == Game.STOCK:
			game._do_draw()
		elif game.can_move(what.x, what.y, what.z):
			game._do_move(what.x, what.y, what.z)
		else:
			t.check(false, "deal %d: step %s is allowed" % [number, step])
			return
	t.check(game.won(), "deal %d can be won" % number)


func _clear(game: Node) -> void:
	game.deal(1)
	game._known.clear()
	game.columns.assign([[], [], [], [], [], [], []])
	game.down.assign([0, 0, 0, 0, 0, 0, 0])
	game.stock.clear()
	game.pile.clear()


## Cards: suit * 13 + rank from 0. Suits: 0 spade, 1 heart, 2 club, 3 diamond.
func _rules(t: RefCounted) -> void:
	var game: Node = t.open("patience")
	t.check(game.columns[6].size() == 7 and game.down[6] == 6 and game.stock.size() == 24, "dealt as usual")
	_clear(game)
	game.down[0] = 1
	game.columns[0] = [40, 13 + 5, 4]  # hidden, red six, black five
	game.columns[1] = [6]  # black seven
	game.columns[2] = [13 + 6]  # red seven
	t.check(not game.can_move(0, 2, 2), "red does not go on red")
	t.check(not game.can_move(0, 3, 1), "hidden cards do not move")
	t.check(not game.can_move(0, 1, 1), "five does not go on seven")
	t.check(not game.can_move(0, 2, 3), "only a king goes on an empty column")
	t.check(game.move(0, 2, 1), "a run moves together")
	t.check(game.down[0] == 0 and game.columns[0] == [40], "the hidden card is turned over")
	t.check(not game.can_move(1, 1, Game.HOME), "homes start with the ace")
	game.pile.assign([26, 0])
	t.check(game.move(Game.PILE, 1, Game.HOME) and game.homes[0] == 1, "an ace goes home")
	game.columns[3] = [13 + 1]
	t.check(game.move(Game.HOME, 1, 3) and game.homes[0] == 0, "a card may come back from home")
	t.check(not game.move(Game.HOME, 1, 3), "an empty home gives nothing")
	game.columns[4] = [12]
	t.check(not game.send(4, 1), "a king is not sent from one empty column to another")

	_clear(game)
	game.turn = 3
	game.stock.assign([4, 3, 2, 1, 0])
	game.draw()
	t.check(str(game.pile) == str([0, 1, 2]), "three are turned, the third on top")
	game.draw()
	t.check(game.pile.size() == 5 and game.stock.is_empty(), "the rest is turned")
	game.draw()
	t.check(game.pile.is_empty() and str(game.stock) == str([4, 3, 2, 1, 0]), "the pile turns over in order")
	_clear(game)
	t.check(not game.draw(), "nothing to turn")
	game.free()


func _undo(t: RefCounted) -> void:
	var game: Node = t.open("patience")
	for number in [1, 24, 90]:
		game.deal(number)
		var keys := []
		for i in 60:
			keys.append([game._key(), game.pile.duplicate(), game.stock.duplicate(), game.moves])
			t.check(game.play_step(game.path[i]), "step %d is played" % i)
		for i in range(59, -1, -1):
			game.undo()
			t.check([game._key(), game.pile, game.stock, game.moves] == keys[i], "undo gives back step %d" % i)
		game.undo()
		t.check(game.moves == 0, "undo stops at the start")
	game.free()


func _stuck(t: RefCounted) -> void:
	var game: Node = t.open("patience")
	_clear(game)
	# Seven red cards of equal rank and a stock that fits nowhere.
	for column in 7:
		game.columns[column] = [40, 13 + 8]
		game.down[column] = 1
	game.stock.assign([5, 13 + 3])
	t.check(game.suggest().x == Game.NONE, "a dead end is seen")
	game._changed()
	t.check(game._stuck, "and told")
	game.stock.assign([5, 7])
	t.check(game.suggest().x == Game.STOCK, "a card in the stock is still hope")
	game.turn = 3
	game.stock.assign([5, 7, 16])
	t.check(game.suggest().x == Game.NONE, "turning three hides cards")
	game.stock.assign([20, 7, 20])
	t.check(game.suggest().x == Game.NONE, "a covered card in the stock is no hope")
	game.free()


## Real presses: a tap sends a card, a drag puts it where it is dropped.
func _by_hand(t: RefCounted) -> void:
	var game: Node = t.open("patience")
	_clear(game)
	game.columns[0] = [6, 13 + 5]
	game.columns[5] = [26 + 6]
	game.columns[6] = [0]
	_send(game, game._slot(6, 0) + Vector2(30, 60), true)
	_send(game, game._slot(6, 0) + Vector2(30, 60), false)
	t.check(game.homes[0] == 1, "a tap sends the ace home")
	var from: Vector2 = game._slot(0, 1) + Vector2(20, 60)
	var to: Vector2 = game._slot(5, 0) + Vector2(24, 90)
	_send(game, from, true)
	var drag := InputEventScreenDrag.new()
	drag.position = to
	game._unhandled_input(drag)
	t.check(game._dragging, "a drag lifts the card")
	_send(game, to, false)
	t.check(game.columns[5] == [32, 18] and game.columns[0] == [6], "it lands where it is dropped")
	_send(game, game._slot(0, 0) + Vector2(20, 60), true)
	drag.position = game._slot(3, 0) + Vector2(20, 60)
	game._unhandled_input(drag)
	_send(game, drag.position, false)
	t.check(game.columns[0] == [6] and game._from == Game.NONE, "a wrong drop goes back")
	game.stock.assign([9])
	_send(game, game._place(Game.STOCK) + Vector2(30, 30), true)
	_send(game, game._place(Game.STOCK) + Vector2(30, 30), false)
	t.check(str(game.pile) == str([9]), "a tap on the stock turns a card")

	# The longest column there can be stays above the buttons.
	game.columns[2] = range(19)
	game.down[2] = 6
	t.check(game._slot(2, 18).y + game._card().y < game._buttons_top(), "a long column fits")
	t.check(game._steps(2).y >= game._card().x * 0.44, "and its ranks can be read")
	game.free()


func _send(game: Node, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = down
	game._unhandled_input(event)
