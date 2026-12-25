extends SceneTree
## Checks pictures.txt and makes patterns.txt, the boards after the pictures.
## From godot/:  godot --headless --path . -s games/inkling/generate.gd

const Logic := preload("res://games/inkling/logic.gd")
const SIZE := 10
const COUNT := 60


func _init() -> void:
	var number := 0
	for picture in Logic.read(FileAccess.get_file_as_string("res://games/inkling/pictures.txt")):
		number += 1
		var rows: Array[int] = picture[1]
		var most := 0
		for i in rows.size():
			most = maxi(most, maxi(Logic.clue(rows[i], rows.size()).size(), Logic.clue(Logic.column(rows, i), rows.size()).size()))
		print("%2d %-10s size %d  passes %d  most clues %d" % [number, picture[0], rows.size(), Logic.passes(rows, rows.size()), most])
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var found := []
	var tried := 0
	while found.size() < COUNT * 4:
		tried += 1
		var rows := _pattern(rng)
		var most := 0
		for i in SIZE:
			most = maxi(most, maxi(Logic.clue(rows[i], SIZE).size(), Logic.clue(Logic.column(rows, i), SIZE).size()))
		if most > 4:
			continue
		var passes := Logic.passes(rows, SIZE)
		if passes >= 2:
			found.append([passes, rows])
	print("tried ", tried)
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var text := ""
	for i in COUNT:
		text += "Pattern %d\n" % (i + 1)
		for row in found[i * found.size() / COUNT][1]:
			for x in SIZE:
				text += "#" if row >> x & 1 else "."
			text += "\n"
		text += "\n"
	FileAccess.open("res://games/inkling/patterns.txt", FileAccess.WRITE).store_string(text)
	quit()


## Mirrored left to right, and grown in clumps so it looks like a thing.
func _pattern(rng: RandomNumberGenerator) -> Array[int]:
	var on := {}
	for y in SIZE:
		for x in SIZE / 2:
			on[Vector2i(x, y)] = rng.randf() < 0.5
	var next := on.duplicate()
	for cell in on:
		var near := 0
		var seen := 0
		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var to: Vector2i = cell + step
			to.x = mini(to.x, SIZE / 2 - 1)
			if on.has(to):
				seen += 1
				near += int(on[to])
		if near == seen:
			next[cell] = true
		elif near == 0:
			next[cell] = false
	var rows: Array[int] = []
	for y in SIZE:
		var row := 0
		for x in SIZE / 2:
			if next[Vector2i(x, y)]:
				row |= 1 << x | 1 << (SIZE - 1 - x)
		rows.append(row)
	return rows
