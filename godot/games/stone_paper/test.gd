extends RefCounted

const StonePaper := preload("res://games/stone_paper/stone_paper.gd")

var frame := 1.0 / 60
var how := "mixed"  # or "same": always stone; "learn": works out the habit
var _noise := RandomNumberGenerator.new()


func step(game: Node) -> void:
	for side in 2:
		if game.can_pick(side):
			game.press(side, _choose(game))
	game.advance(frame)


func pose(game: Node) -> void:
	game.duel.two = true
	game.restart()
	game.press(0, 1)
	game.press(1, 2)
	game.advance(1.0)


func _choose(game: Node) -> int:
	if how == "same":
		return 0
	if how == "learn" and game.story.size() > 1:
		# Tries every habit on the past and answers the one that fits best.
		var story: Array = game.story
		var fits := [0, 0, 0, 0, 0]
		var next := [0, 0, 0, 0, 0]
		for i in range(1, story.size() + 1):
			var mine: int = story[i - 1][1]
			var theirs: int = story[i - 1][0]
			var counts := [0, 0, 0]
			for j in i:
				counts[story[j][1]] += 1
			next = [counts.find(counts.max()), mine if StonePaper.beats(mine, theirs) == 1 else (mine + 1) % 3, (mine + 1) % 3, theirs, (theirs + 1) % 3]
			if i < story.size():
				for k in 5:
					fits[k] += int(next[k] == story[i][1])
		return (next[fits.find(fits.max())] + 1) % 3
	return _noise.randi_range(0, 2)


func match_of(t: RefCounted, game: Node, style: String, rival: int, number: int) -> bool:
	game.rng.seed = number
	game.duel.rival = rival
	game.restart()
	var bot: RefCounted = get_script().new()
	bot.how = style
	bot.frame = 0.5
	bot._noise.seed = number
	var frames := 0
	while not game.over and frames < 900:
		bot.step(game)
		frames += 1
	t.check(game.over and maxi(game.duel.points[0], game.duel.points[1]) == 3, "a match ends at three")
	return game.duel.points[0] == 3


func run(t: RefCounted) -> void:
	for a in 3:
		t.check(StonePaper.beats(a, a) == 0, "the same is a draw")
		t.check(StonePaper.beats((a + 1) % 3, a) == 1 and StonePaper.beats(a, (a + 1) % 3) == -1, "each beats one")
	t.check(StonePaper.beats(0, 2) == 1 and StonePaper.beats(1, 0) == 1 and StonePaper.beats(2, 1) == 1, "stone, paper, scissors")

	var game: Node = t.open("stone_paper", 3)
	var tally := {}
	for plan in [["mixed", 1], ["learn", 1], ["same", 12], ["mixed", 12]]:
		var won := 0
		for number in 40:
			won += int(match_of(t, game, plan[0], plan[1], number))
		tally[plan] = won
	t.check(tally[["mixed", 1]] in range(12, 29), "guessing is an even match, %s" % tally)
	t.check(tally[["learn", 1]] >= 24, "spotting the first rival's habit wins, %s" % tally)
	t.check(tally[["same", 12]] <= 10, "always stone loses to a good rival, %s" % tally)
	t.check(tally[["mixed", 12]] >= 12, "a good rival can still be beaten, %s" % tally)

	game.duel.two = true
	game.restart()
	game.press(0, 1)
	t.check(game.showing <= 0.0 and game.picks == [1, -1], "waits for the other player")
	game.press(0, 2)
	t.check(game.picks[0] == 1, "a choice cannot be changed")
	game.press(1, 0)
	game.advance(1.0)
	t.check(game.opened and game.duel.points == [1, 0], "paper beats stone")
	game.advance(2.0)
	t.check(game.can_pick(0) and game.can_pick(1), "and on to the next round")
	game.free()
