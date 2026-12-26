extends RefCounted
## The rules of the room, a solver, and the maker of rooms. A place is one
## number per block: y * WIDE_MAX + x of its corner, or GONE.
##
## A block that can leave never helps by staying, as its space only gets
## free. So the solver lets blocks out as soon as they can go and only searches
## for the moves between.

const GONE := -1
const ROW := 16
const UP := 0
const RIGHT := 1
const DOWN := 2
const LEFT := 3
const WAYS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SHAPES := [
	["#"], ["##"], ["#", "#"], ["###"], ["#", "#", "#"],
	["##", "##"], ["#.", "##"], [".#", "##"], ["##", "#."], ["##", ".#"],
	["#.", "#.", "##"], [".#", ".#", "##"], ["###", "#.."], ["#..", "###"],
	["###", ".#."], [".#.", "###"], ["##.", ".##"], ["###", "###"], ["##", "##", "##"],
	["#.#", "###"], [".#.", "###", ".#."],
]

var size := Vector2i(5, 6)
## Each {cells, size, sign}.
var blocks: Array = []
## Each {side, from, long, sign}: the first square of the gap along its wall.
var doors: Array = []


func add_block(shape: int, sign: int) -> void:
	var cells: Array[Vector2i] = []
	var rows: Array = SHAPES[shape]
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				cells.append(Vector2i(x, y))
	blocks.append({"cells": cells, "size": Vector2i(rows[0].length(), rows.size()), "sign": sign, "shape": shape})


static func spot(at: Vector2i) -> int:
	return at.y * ROW + at.x


static func corner(place: int) -> Vector2i:
	return Vector2i(place % ROW, place / ROW)


## Squares filled by all blocks but one.
func filled(places: PackedInt32Array, but: int) -> Dictionary:
	var full := {}
	for i in blocks.size():
		if i != but and places[i] != GONE:
			var at := corner(places[i])
			for cell: Vector2i in blocks[i].cells:
				full[at + cell] = i
	return full


func fits(block: int, at: Vector2i, full: Dictionary) -> bool:
	var far: Vector2i = at + blocks[block].size
	if at.x < 0 or at.y < 0 or far.x > size.x or far.y > size.y:
		return false
	for cell: Vector2i in blocks[block].cells:
		if full.has(at + cell):
			return false
	return true


## Every place a block can be slid to: {place: the place before it}.
func reach(places: PackedInt32Array, block: int) -> Dictionary:
	var full := filled(places, block)
	var from := {places[block]: GONE}
	var line: Array[int] = [places[block]]
	var i := 0
	while i < line.size():
		var here := corner(line[i])
		i += 1
		for way: Vector2i in WAYS:
			var to := here + way
			if to.x < 0 or to.y < 0 or from.has(spot(to)):
				continue
			if fits(block, to, full):
				from[spot(to)] = line[i - 1]
				line.append(spot(to))
	return from


## The door this block can leave by from a place, or -1. It must stand at the
## wall, no wider than the gap, with nothing between any part and the wall.
func door_for(block: int, place: int, full: Dictionary) -> int:
	var at := corner(place)
	var big: Vector2i = blocks[block].size
	for i in doors.size():
		var door: Dictionary = doors[i]
		if door.sign != blocks[block].sign:
			continue
		var side: int = door.side
		var flat := side in [UP, DOWN]
		var along := at.x if flat else at.y
		if along < door.from or along + (big.x if flat else big.y) > door.from + door.long:
			continue
		if (side == UP and at.y > 0) or (side == LEFT and at.x > 0) or (side == DOWN and at.y + big.y < size.y) or (side == RIGHT and at.x + big.x < size.x):
			continue
		var free := true
		for cell: Vector2i in blocks[block].cells:
			var to: Vector2i = at + cell + WAYS[side]
			while free and Rect2i(Vector2i.ZERO, size).has_point(to):
				free = not full.has(to)
				to += WAYS[side]
		if free:
			return i
	return -1


## Lets out whatever can go. Gives the moves as [block, place it left from].
func let_out(places: PackedInt32Array) -> Array:
	var moves := []
	var again := true
	while again:
		again = false
		for block in blocks.size():
			if places[block] == GONE:
				continue
			var way_out := exit_from(places, block)
			if way_out != GONE:
				moves.append([block, way_out])
				places[block] = GONE
				again = true
	return moves


## A place this block can slide to and leave from, or GONE.
func exit_from(places: PackedInt32Array, block: int) -> int:
	var full := filled(places, block)
	for place: int in reach(places, block):
		if door_for(block, place, full) >= 0:
			return place
	return GONE


## Moves [block, place] that empty the room; a place with a door means leaving.
## Empty when none was found within `most` looks. The fewest moves between two
## blocks leaving, so close to the fewest of all.
func solve(start: PackedInt32Array, most := 4000) -> Array:
	var places := start.duplicate()
	var moves := let_out(places)
	var looks := 0
	while places.count(GONE) < places.size():
		var seen := {places: []}
		var line := [places]
		var i := 0
		var found := false
		while i < line.size() and not found:
			var here: PackedInt32Array = line[i]
			i += 1
			looks += 1
			if looks > most:
				return []
			for block in blocks.size():
				if here[block] == GONE or found:
					continue
				for place: int in reach(here, block):
					if place == here[block]:
						continue
					var to := here.duplicate()
					to[block] = place
					if seen.has(to):
						continue
					seen[to] = [here, block, place]
					line.append(to)
					# Only blocks that this one may have made room for.
					var after := to.duplicate()
					var out := let_out(after)
					if not out.is_empty():
						var steps := []
						var at := to
						while not seen[at].is_empty():
							steps.push_front([seen[at][1], seen[at][2]])
							at = seen[at][0]
						moves.append_array(steps)
						moves.append_array(out)
						places = after
						found = true
						break
		if not found:
			return []
	return moves


func to_list(places: PackedInt32Array) -> Array:
	var made := [size.x, size.y, [], []]
	for i in blocks.size():
		made[2].append([blocks[i].shape, blocks[i].sign, places[i]])
	for door in doors:
		made[3].append([door.side, door.from, door.long, door.sign])
	return made


## Reads a stored room into this one and gives the places at the start. JSON
## numbers come back as floats.
func read(list: Array) -> PackedInt32Array:
	size = Vector2i(int(list[0]), int(list[1]))
	blocks.clear()
	doors.clear()
	var places := PackedInt32Array()
	for entry in list[2]:
		add_block(int(entry[0]), int(entry[1]))
		places.append(int(entry[2]))
	for entry in list[3]:
		doors.append({"side": int(entry[0]), "from": int(entry[1]), "long": int(entry[2]), "sign": int(entry[3])})
	return places


## A crowded room, not yet known to be solvable. Gives the places, or nothing.
func scatter(rng: RandomNumberGenerator, wide: Vector2i, count: int, signs: int, big: float) -> PackedInt32Array:
	size = wide
	blocks.clear()
	doors.clear()
	for sign in signs:
		for attempt in 30:
			var side := rng.randi_range(0, 3)
			var wall := size.x if side in [UP, DOWN] else size.y
			var long := mini(rng.randi_range(1, 3) if sign else 2, wall)
			var from := rng.randi_range(0, wall - long)
			var clear := true
			for door in doors:
				if door.side == side and from <= door.from + door.long and door.from <= from + long:
					clear = false
			if clear:
				doors.append({"side": side, "from": from, "long": long, "sign": sign})
				break
	if doors.size() < signs:
		return PackedInt32Array()
	var places := PackedInt32Array()
	var full := {}
	for i in count:
		var sign := i % signs
		var door: Dictionary = doors[sign]
		var placed := false
		for attempt in 60:
			var shape := rng.randi_range(3 if rng.randf() < big else 0, SHAPES.size() - 1 if rng.randf() < big else 9)
			add_block(shape, sign)
			var box: Vector2i = blocks[-1].size
			var at := Vector2i(rng.randi_range(0, maxi(0, size.x - box.x)), rng.randi_range(0, maxi(0, size.y - box.y)))
			if (box.x if door.side in [UP, DOWN] else box.y) <= door.long and fits(blocks.size() - 1, at, full):
				for cell: Vector2i in blocks[-1].cells:
					full[at + cell] = i
				places.append(spot(at))
				placed = true
				break
			blocks.pop_back()
		if not placed:
			return PackedInt32Array()
	return places
