extends RefCounted

const Game := preload("res://games/word_search/word_search.gd")
const Maker := preload("res://games/word_search/maker.gd")
const Themes := preload("res://games/word_search/themes.gd")

var _wait := 0


## Drags along the next word, letter by letter.
func step(game: Node) -> void:
	_wait += 1
	for word: String in game.spots:
		if word in game.found:
			continue
		var spot: Array = game.spots[word]
		if _wait >= 60 and _wait % 6 == 0:
			game.from = spot[0]
			game.to = game.straight(spot[0], Vector2(spot[0]).move_toward(Vector2(spot[1]), (_wait - 60) / 6.0))
			game._changed = true
		if _wait >= 130:
			_wait = 0
			game.choose(spot[0], spot[1])
		break
	game.advance(1.0 / 60)


## Three words found and a finger on the fourth.
func pose(game: Node) -> void:
	game.deal(6)
	var words: Array = game.spots.keys()
	for i in 3:
		game.choose(game.spots[words[i]][0], game.spots[words[i]][1])
	game._shine = 0.0
	game.from = game.spots[words[3]][0]
	game.to = game.spots[words[3]][1]


func run(t: RefCounted) -> void:
	_check_words(t)
	_check_boards(t)
	_check_play(t)


func _check_words(t: RefCounted) -> void:
	for theme: String in Themes.ALL:
		var words: Array = Themes.ALL[theme]
		var seen := {}
		for word: String in words:
			seen[word] = true
			t.check(word.length() >= 3 and word.length() <= 9 and word == word.to_upper(), "%s has a good length" % word)
			t.check(word != word.reverse(), "%s has one direction" % word)
		t.check(seen.size() == words.size(), "no word twice in %s" % theme)
		t.check(words.filter(func(word: String) -> bool: return word.length() >= 4).size() >= 12, "%s is long enough" % theme)


func _check_boards(t: RefCounted) -> void:
	var longest := 0
	for level in range(1, 121):
		var began := Time.get_ticks_usec()
		var made := Maker.build(level)
		longest = maxi(longest, Time.get_ticks_usec() - began)
		var rule := Maker.plan(level)
		t.check(made.spots.size() == rule[3], "level %d has all its words" % level)
		t.check(made.letters.size() == rule[1] * rule[2], "level %d is full" % level)
		_check_clean(t, made, level)
		for word: String in made.spots:
			var by: Vector2i = made.spots[word][1] - made.spots[word][0]
			t.check(by.sign() in Maker.WAYS.slice(0, rule[4]), "level %d keeps to its directions" % level)
	print("      slowest board %.1f ms" % (longest / 1000.0))
	t.check(longest < 120000, "boards are made quickly")
	t.check(Maker.build(9) == Maker.build(9), "a level is always the same")


## Reads every line of the board both ways, in a plainer way than the maker does.
func _check_clean(t: RefCounted, made: Dictionary, level: int) -> void:
	var size: Vector2i = made.size
	var times := {}
	for y in size.y:
		for x in size.x:
			for way: Vector2i in Maker.WAYS:
				if Rect2i(Vector2i.ZERO, size).has_point(Vector2i(x, y) - way):
					continue  # not the start of a line
				var cells: Array[Vector2i] = []
				var at := Vector2i(x, y)
				while made.letters.has(at):
					cells.append(at)
					at += way
				var line := "".join(cells.map(func(cell: Vector2i) -> String: return made.letters[cell]))
				for word: String in made.spots:
					times[word] = times.get(word, 0) + line.count(word)
				for rude: String in Themes.RUDE:
					var i := line.find(rude)
					if i >= 0:
						t.check(_within(made, cells[i], cells[i + rude.length() - 1]), "level %d: %s" % [level, rude])
	for word: String in made.spots:
		t.check(times[word] == 1, "level %d has %s once" % [level, word])


## Part of one hidden word, as in GRAPE.
func _within(made: Dictionary, first: Vector2i, last: Vector2i) -> bool:
	for spot: Array in made.spots.values():
		var way: Vector2i = (spot[1] - spot[0]).sign()
		var cells: Array = range(10).map(func(i: int) -> Vector2i: return spot[0] + way * i)
		cells = cells.slice(0, cells.find(spot[1]) + 1)
		if first in cells and last in cells:
			return true
	return false


func _check_play(t: RefCounted) -> void:
	var game: Node = t.open("word_search", 1)
	t.check(game.straight(Vector2i(0, 0), Vector2(4.2, 0.6)) == Vector2i(4, 0), "a shaky line is straightened")
	t.check(game.straight(Vector2i(1, 1), Vector2(3.4, 2.8)) == Vector2i(3, 3), "slanting too")
	t.check(game.straight(Vector2i(0, 0), Vector2(20, 0)) == Vector2i(5, 0), "and stays on the board")
	var words: Array = game.spots.keys()
	var spot: Array = game.spots[words[0]]
	t.check(not game.choose(spot[0], spot[0]) and game.found.is_empty(), "one letter is not a word")
	t.check(game.choose(spot[1], spot[0]), "a word can be drawn from its end")
	t.check(not game.choose(spot[0], spot[1]), "but only once")
	game.give_hint()
	t.check(game.hints == 1 and game._show_at in game.spots.values().map(func(s: Array) -> Vector2i: return s[0]), "a hint shows a first letter")
	var time := 0.0
	while not game.over() and time < 60.0:
		step(game)
		time += t.DT
	t.check(game.over(), "all found ends the level")
	for level in [1, 4, 13, 24]:
		game.deal(level)
		var low: float = game._corner().y + game.size.y * game._cell() + 30.0 + ceilf(game.spots.size() / 3.0) * Game.LINE
		t.check(low <= Game.FIELD.y, "board and list fit at level %d" % level)
	game.free()
