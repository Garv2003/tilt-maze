extends RefCounted

const HandCricket := preload("res://games/hand_cricket/hand_cricket.gd")

var frame := 1.0 / 60  # longer to hurry through the pictures between balls
var how := "mixed"  # or "same": always six; "learn": bowls the rival's habit
var _noise := RandomNumberGenerator.new()
var _seen: Array[int] = [0, 0, 0, 0, 0, 0, 0]
var _noted := true


func step(game: Node) -> void:
	if game.opened and game.showing > 0.0 and not _noted:
		_noted = true
		if game.phase == HandCricket.Phase.PLAY:
			_seen[game.picks[1]] += 1
	for side in 2 if game.duel.two else 1:
		var all: Array = game.choices(side)
		if not all.is_empty():
			_noted = false
			game.press(side, all[_choose(game, all.size())][0])
	game.advance(frame)


## Two open hands for the menu picture.
func pose(game: Node) -> void:
	game.duel.two = true
	game.restart()
	game.press(0, 1)
	game.phase = HandCricket.Phase.PLAY
	game.press(0, 5)
	game.press(1, 2)
	game.advance(0.5)


func _choose(game: Node, count: int) -> int:
	if count < 6 or how == "mixed":
		return _noise.randi_range(0, count - 1)
	if how == "same":
		return 5
	var habit := _seen.find(_seen.max())
	if game.batting == 1:
		return maxi(habit, 1) - 1
	var number := _noise.randi_range(3, 6)
	return (number if number != habit else 2) - 1


func _match(t: RefCounted, game: Node, style: String, rival: int, number: int) -> int:
	game.rng.seed = number
	game.duel.rival = rival
	game.restart()
	var bot: RefCounted = get_script().new()
	bot.how = style
	bot.frame = 0.5
	bot._noise.seed = number
	var frames := 0
	while game.phase != HandCricket.Phase.OVER and frames < 600:
		bot.step(game)
		frames += 1
	t.check(game.phase == HandCricket.Phase.OVER, "a match ends")
	t.check(game.out[0] <= 3 and game.out[1] <= 3 and game.balls <= 30, "no innings runs over")
	return signi(game.runs[0] - game.runs[1])


func run(t: RefCounted) -> void:
	var tally := {}
	var game: Node = t.open("hand_cricket", 3)
	for plan in [["mixed", 1], ["learn", 1], ["same", 9], ["mixed", 9]]:
		var won := 0
		for number in 20:
			won += int(_match(t, game, plan[0], plan[1], number) > 0)
		tally[plan] = won
	t.check(tally[["mixed", 1]] >= 7, "guessing gives the first rival a fair match")
	t.check(tally[["learn", 1]] >= 13, "spotting the first rival's habit wins")
	t.check(tally[["same", 9]] <= 3, "always showing six loses to a good rival")
	t.check(tally[["mixed", 9]] >= 4, "a good rival can still be beaten")

	# The toss: every pair, both calls.
	game.duel.two = true
	for call in [1, 2]:
		for a in range(1, 7):
			for b in range(1, 7):
				game.restart()
				game.press(1, call)
				t.check(game.phase == HandCricket.Phase.CALL, "only the bottom player calls")
				game.press(0, call)
				game.press(1, b)
				t.check(game.showing <= 0.0, "nothing shows before both have chosen")
				game.press(0, a)
				game.press(0, 1 + a % 6)
				t.check(game.picks == [a, b], "a choice cannot be changed")
				_wait(t, game)
				t.check(game.chooser == (0 if ((a + b) % 2 == 1) == (call == 1) else 1), "the right side wins the toss")

	# Runs, wickets, and a chase that stops as soon as it is won.
	game.press(game.chooser, 1 if game.chooser == 0 else 2)
	t.check(game.batting == 0, "bat and bowl do what they say")
	_ball(t, game, 6, 2)
	t.check(game.runs == [6, 0] and game.out == [0, 0], "different numbers score the batter's")
	for i in 3:
		_ball(t, game, 4, 4)
	t.check(game.runs == [6, 0] and game.out == [3, 0], "the same number is out and scores nothing")
	t.check(game.innings == 2 and game.batting == 1, "then the sides change")
	_ball(t, game, 1, 5)
	t.check(game.phase == HandCricket.Phase.PLAY, "five does not beat six")
	_ball(t, game, 1, 2)
	t.check(game.phase == HandCricket.Phase.OVER and game.runs == [6, 7], "passing the score wins at once")

	# An innings also ends after thirty balls, and equal scores are a tie.
	game.restart()
	game.phase = HandCricket.Phase.CHOOSE
	game.chooser = 0
	game.press(0, 1)
	for i in 30:
		_ball(t, game, 1, 2)
	t.check(game.innings == 2 and game.runs[0] == 30, "thirty balls end an innings")
	for i in 30:
		_ball(t, game, 2, 1)
	t.check(game.phase == HandCricket.Phase.OVER and game.runs == [30, 30], "equal scores end in a tie")
	game.free()


func _wait(t: RefCounted, game: Node) -> void:
	while game.showing > 0.0:
		game.advance(0.5)


func _ball(t: RefCounted, game: Node, below: int, above: int) -> void:
	game.press(0, below)
	game.press(1, above)
	_wait(t, game)
