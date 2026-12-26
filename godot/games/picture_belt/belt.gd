extends RefCounted
## The rules of the belt, and levels made by playing them: carts are made up
## one after another so that they fit what lies open, until the picture is
## gone. That order is the answer. The carts then stand in three lines that
## keep it possible.

const Pictures := preload("res://games/picture_belt/pictures.gd")
const SIDE := 10
const LINES := 3
const PLACES := 5

static var _levels: Array = []


## One trip round the picture: up to `room` pairs of [step on the belt, square].
## A cart starts at the lower left corner and goes round to the left. At
## every step it may take the first square it sees.
static func trip(cells: PackedInt32Array, sign: int, room: int) -> Array:
	var gone := {}
	var found := []
	for step in SIDE * 4:
		if found.size() == room:
			break
		var along := step % SIDE
		var at := 0
		var by := 0
		match step / SIDE:
			0:
				at = (SIDE - 1) * SIDE + along
				by = -SIDE
			1:
				at = (SIDE - 1 - along) * SIDE + SIDE - 1
				by = -1
			2:
				at = SIDE - 1 - along
				by = SIDE
			3:
				at = along * SIDE
				by = 1
		for i in SIDE:
			if cells[at] >= 0 and not gone.has(at):
				if cells[at] == sign:
					gone[at] = true
					found.append([step, at])
				break
			at += by
	return found


static func take(cells: PackedInt32Array, found: Array) -> void:
	for pair in found:
		cells[pair[1]] = -1


## {cells, lines: three lists of [sign, room, number], answer: numbers of carts in the
## order to send them, line_of: the line of each cart, need: places used}
static func make(level: int) -> Dictionary:
	if _levels.is_empty():
		_levels = JSON.parse_string(FileAccess.get_file_as_string("res://games/picture_belt/levels.json"))
	var index := level - 1
	# After the last one the harder half comes back under other signs.
	if index >= _levels.size():
		var half := _levels.size() / 2
		index = half + (index - _levels.size()) % half
	return build(_levels[index], level)


## `plan` is [picture, seed, spare, most, ground, greed, extra, bury], picked
## by generate.gd. `spare` places may be used by the answer, carts hold about
## `most`, `ground` is 1 to fill the empty places, and `greed` is how often a
## cart is given up to `extra` more room than it can fill in one trip. With
## `bury` near 1, carts needed one after another stand in one line, and the
## other fronts are bait. `look` only changes the signs.
static func build(plan: Array, look: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = look
	var signs := [0, 1, 2, 3, 4, 5]
	for i in range(5, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: int = signs[i]
		signs[i] = signs[j]
		signs[j] = kept
	rng.seed = int(plan[1])
	var spare := int(plan[2])
	var most := int(plan[3])
	var greed: float = plan[5]
	var extra := int(plan[6])
	var bury: float = plan[7]
	var picture := Pictures.get_picture(int(plan[0]))
	var ground: bool = plan[4] == 1 and picture.parts < 6
	var flip := rng.randf() < 0.5
	var cells := PackedInt32Array()
	cells.resize(SIDE * SIDE)
	for i in cells.size():
		var part: int = picture.cells[i / SIDE * SIDE + SIDE - 1 - i % SIDE if flip else i]
		cells[i] = signs[part] if part >= 0 else signs[picture.parts + (i / 2 + i / SIDE) % 2 * int(picture.parts < 5)] if ground else -1
	var carts := []
	var answer: Array[int] = []
	var waiting := {}  # cart -> room left
	var need := 0
	var left := PackedInt32Array([0, 0, 0, 0, 0, 0])  # squares no cart is meant for yet
	for sign in cells:
		if sign >= 0:
			left[sign] += 1
	var now := cells.duplicate()
	while Array(now).max() >= 0:
		var open := []
		for sign in 6:
			open.append(trip(now, sign, 999).size())
		var sent := -1
		for cart: int in waiting:
			if waiting[cart] <= open[carts[cart][0]] and (rng.randf() < 0.6 or waiting.size() >= spare):
				sent = cart
				break
		var choices := []
		for sign: int in signs:
			if open[sign] > 0 and left[sign] > 0:
				choices.append(sign)
		if sent < 0 and not choices.is_empty() and (waiting.size() < spare or spare == 0 or rng.randf() < 0.5):
			var sign: int = choices[rng.randi_range(0, choices.size() - 1)]
			var room := mini(mini(open[sign], left[sign]), most - rng.randi_range(0, 3))
			# No tiny carts: take the last few along.
			if left[sign] - room < 3:
				room = left[sign]
			if open[sign] <= most and waiting.size() < spare and rng.randf() < greed:
				room = maxi(room, mini(left[sign], open[sign] + rng.randi_range(2, extra)))
			if room <= open[sign] or waiting.size() < spare:
				left[sign] -= room
				sent = carts.size()
				carts.append([sign, room])
				waiting[sent] = room
			else:
				room = mini(open[sign], left[sign])
				left[sign] -= room
				sent = carts.size()
				carts.append([sign, room])
				waiting[sent] = room
		if sent < 0:
			for cart: int in waiting:
				if open[carts[cart][0]] > 0:
					sent = cart
					break
		if sent < 0:
			# Everybody waits for something under another sign: one more cart.
			var sign: int = choices[0]
			var room := mini(open[sign], left[sign])
			left[sign] -= room
			sent = carts.size()
			carts.append([sign, room])
			waiting[sent] = room
		var found := trip(now, carts[sent][0], waiting[sent])
		take(now, found)
		answer.append(sent)
		waiting[sent] -= found.size()
		if waiting[sent] == 0:
			waiting.erase(sent)
		need = maxi(need, waiting.size())
	var lines := [[], [], []]
	var line_of: Array[int] = []
	var line := 0
	for i in carts.size():
		if rng.randf() >= bury:
			line = rng.randi_range(0, LINES - 1)
		if lines[line].size() > carts.size() / 2:
			line = (line + 1) % LINES
		lines[line].append(carts[i] + [i])
		line_of.append(line)
	# No line stays empty: the last carts of the answer may stand anywhere.
	for i in LINES:
		if lines[i].is_empty():
			var last: int = carts.size() - 1
			while lines[line_of[last]].size() < 2 or lines[line_of[last]][-1][2] != last:
				last -= 1
			lines[i].append(lines[line_of[last]].pop_back())
			line_of[last] = i
	return {"cells": cells, "lines": lines, "answer": answer, "line_of": line_of, "need": need}
