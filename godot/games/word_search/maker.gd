extends RefCounted
## Makes the board of a level: hides the words, fills the rest, and checks that
## no word is there twice and nothing rude can be read in any direction.

const Themes := preload("res://games/word_search/themes.gd")
const WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 1)]
const COMMON := "EEEAAAIIOOOUTTNNRRSSLLDDHHCMMPPGGBBFYWKV"

## From level: columns, rows, words, how many of WAYS, shortest and longest word.
const PLAN := [
	[1, 6, 6, 4, 2, 3, 5], [2, 6, 6, 5, 2, 3, 6], [3, 7, 7, 5, 2, 3, 6], [4, 7, 8, 6, 3, 3, 7],
	[6, 8, 9, 7, 4, 3, 8], [9, 9, 10, 8, 6, 3, 8], [13, 10, 11, 9, 8, 3, 9], [20, 10, 11, 10, 8, 4, 9],
]


static func plan(level: int) -> Array:
	var found: Array = PLAN[0]
	for line: Array in PLAN:
		if level >= line[0]:
			found = line
	return found


## {theme, size, letters: {cell: letter}, spots: {word: [first cell, last cell]}}
static func build(level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	var tries := 0
	while true:
		rng.seed = hash("words %d %d" % [level, tries])
		tries += 1
		var made := _try(level, rng)
		if not made.is_empty():
			return made
	return {}


static func theme_of(level: int) -> String:
	# Every theme once, then the same round in another order.
	var names: Array = Themes.ALL.keys()
	var step: int = [1, 5, 7, 11][floori((level - 1) / float(names.size())) % 4]
	return names[((level - 1) * step) % names.size()]


static func _try(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var rule := plan(level)
	var size := Vector2i(rule[1], rule[2])
	var theme := theme_of(level)
	var words := _choose(Themes.ALL[theme], rule[3], rule[5], rule[6], rng)
	words.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length() or a.length() == b.length() and a < b)
	var letters := {}
	var owner := {}  # cell -> words lying on it
	var spots := {}
	for word: String in words:
		var best: Array = []
		var most := -1.0
		for go in 40:
			var way := WAYS[rng.randi_range(0, rule[4] - 1)]
			var from := Vector2i(rng.randi_range(0, size.x - 1), rng.randi_range(0, size.y - 1))
			var to := from + way * (word.length() - 1)
			if not Rect2i(Vector2i.ZERO, size).has_point(to):
				continue
			var shared := 0
			for i in word.length():
				var there: String = letters.get(from + way * i, word[i])
				if there != word[i]:
					shared = -1
					break
				shared += int(letters.has(from + way * i))
			if shared < 0 or shared == word.length():
				continue
			# Crossing is nice, and so are the slanting ways when allowed.
			var worth := shared * 0.6 + rng.randf()
			if worth > most:
				most = worth
				best = [from, to, way]
		if best.is_empty():
			return {}
		spots[word] = [best[0], best[1]]
		for i in word.length():
			var cell: Vector2i = best[0] + best[2] * i
			letters[cell] = word[i]
			owner[cell] = owner.get(cell, []) + [word]
	var pool := COMMON
	if level >= 20:
		# Letters of the words themselves make false starts.
		for word: String in words:
			pool += word + word
	var filler := {}
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			if not letters.has(cell):
				letters[cell] = pool[rng.randi_range(0, pool.length() - 1)]
				filler[cell] = true
	for go in 60:
		var wrong := unwanted(letters, spots, owner)
		if wrong.is_empty():
			return {"theme": theme, "size": size, "letters": letters, "spots": spots}
		var loose: Array = wrong.filter(func(cell: Vector2i) -> bool: return filler.has(cell))
		if loose.is_empty():
			return {}
		letters[loose[rng.randi_range(0, loose.size() - 1)]] = COMMON[rng.randi_range(0, COMMON.length() - 1)]
	return {}


## Words of the right length, none inside another.
static func _choose(all: Array, count: int, short: int, long: int, rng: RandomNumberGenerator) -> Array:
	var pool := all.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: String = pool[i]
		pool[i] = pool[j]
		pool[j] = kept
	var chosen: Array = []
	for word: String in pool:
		if chosen.size() == count:
			break
		if word.length() < short or word.length() > long:
			continue
		var back := word.reverse()
		if not chosen.any(func(other: String) -> bool:
			return word in other or other in word or back in other or other in back):
			chosen.append(word)
	return chosen


## The cells of the first thing that should not be there: a listed word a second
## time, or something rude that is not simply part of one hidden word.
static func unwanted(letters: Dictionary, spots: Dictionary, owner: Dictionary) -> Array:
	var starts := {}  # first letter -> what to look for
	for word: String in Themes.RUDE + spots.keys():
		if not starts.has(word[0]):
			starts[word[0]] = []
		starts[word[0]].append(word)
	for cell: Vector2i in letters:
		if not starts.has(letters[cell]):
			continue
		for way in WAYS:
			var second: String = letters.get(cell + way, "")
			if second == "":
				continue
			for word: String in starts[letters[cell]]:
				if word[1] != second:
					continue
				var i := 2
				while i < word.length() and letters.get(cell + way * i, "") == word[i]:
					i += 1
				if i < word.length():
					continue
				var cells := range(word.length()).map(func(n: int) -> Vector2i: return cell + way * n)
				if spots.has(word):
					if spots[word][0] != cell or spots[word][1] != cells[-1]:
						return cells
				elif not owner.get(cell, []).any(func(one: String) -> bool:
					return cells.all(func(c: Vector2i) -> bool: return one in owner.get(c, []))):
					return cells
	return []
