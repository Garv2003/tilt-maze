extends RefCounted
## Makes crowds and knows who can walk out. First everybody leaves in some
## order that the crowd allows; then the signs are handed out so that this very
## order fills the buses with only a few people on the bench. So every board
## has at least one way to be solved, and it is kept as the answer.

const SEATS := 3  # in a bus
const BENCH := 5
const EMPTY := -1
const POST := -2
const WAYS := [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]


## {size, cells, buses, answer, need}: cells hold a sign, EMPTY or POST, and
## need is how many bench seats the answer uses.
static func make(level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 6007
	var size := Vector2i(mini(3 + level / 4, 6), mini(3 + (level + 1) / 5, 6))
	var signs := mini(2 + (level + 1) / 4, 6)
	var spare := clampi((level + 1) / 5, 0, 4 if level < 35 else BENCH)
	var area := size.x * size.y
	var cells := PackedInt32Array()
	cells.resize(area)
	cells.fill(0)
	# Posts from level 6, never in the front row, and no more than fit.
	var out := area % SEATS
	if level >= 6:
		out += SEATS * rng.randi_range(0, 1)
	var posts := out if level >= 6 else 0
	while out > 0:
		var cell := rng.randi_range(size.x, area - 1)
		if cells[cell] != 0:
			continue
		cells[cell] = POST if posts > 0 else EMPTY
		if posts > 0 and _shut_in(cells, size):
			cells[cell] = 0
			continue
		posts -= 1
		out -= 1
	var order: Array[int] = []
	var now := cells.duplicate()
	while true:
		var free := reachable(now, size)
		if free.is_empty():
			break
		var who: int = free[rng.randi_range(0, free.size() - 1)]
		order.append(who)
		now[who] = EMPTY
	var buses: Array[int] = []
	var bag: Array[int] = []
	for i in order.size() / SEATS:
		if bag.is_empty():
			bag.assign(range(signs))
		var pick := rng.randi_range(0, bag.size() - 1)
		if bag.size() > 1 and not buses.is_empty() and bag[pick] == buses[-1]:
			pick = (pick + 1) % bag.size()
		buses.append(bag.pop_at(pick))
	var given: Array[int] = []
	for i in order.size():
		given.append(buses[i / SEATS])
	# Swapping people in the line sends some to the bench for a while.
	for i in mini(12 + level * 4, 150) if spare > 0 else 0:
		var a := rng.randi_range(0, given.size() - 1)
		var b := mini(a + rng.randi_range(1, 6 + mini(level / 4, 12)), given.size() - 1)
		if given[a] != given[b]:
			_swap(given, a, b)
			if bench_need(given, buses) > spare:
				_swap(given, a, b)
	for i in order.size():
		cells[order[i]] = given[i]
	return {"size": size, "cells": cells, "buses": buses, "answer": order, "need": bench_need(given, buses)}


static func _swap(list: Array[int], a: int, b: int) -> void:
	var kept := list[a]
	list[a] = list[b]
	list[b] = kept


## Posts must not lock anybody in.
static func _shut_in(cells: PackedInt32Array, size: Vector2i) -> bool:
	var open := cells.duplicate()
	for i in open.size():
		if open[i] != POST:
			open[i] = EMPTY
	var seen := walkable(open, size)
	for i in open.size():
		if open[i] == EMPTY and not seen.has(i):
			return true
	return false


## The most people on the bench at once when they come in this order.
static func bench_need(line: Array[int], buses: Array[int]) -> int:
	var bench: Array[int] = []
	var bus := 0
	var aboard := 0
	var most := 0
	for sign in line:
		if sign == buses[bus]:
			aboard += 1
		else:
			bench.append(sign)
			most = maxi(most, bench.size())
		while aboard == SEATS and bus < buses.size() - 1:
			bus += 1
			aboard = 0
			while aboard < SEATS and buses[bus] in bench:
				bench.erase(buses[bus])
				aboard += 1
	return most


## Empty squares joined to the front: {square: the next one on the way out},
## with -1 for the front itself.
static func walkable(cells: PackedInt32Array, size: Vector2i) -> Dictionary:
	var next := {}
	var line: Array[int] = []
	for x in size.x:
		if cells[x] == EMPTY:
			next[x] = -1
			line.append(x)
	var at := 0
	while at < line.size():
		var here := Vector2i(line[at] % size.x, line[at] / size.x)
		at += 1
		for way: Vector2i in WAYS:
			var to := here + way
			var cell := to.y * size.x + to.x
			if to.x >= 0 and to.y >= 0 and to.x < size.x and to.y < size.y and cells[cell] == EMPTY and not next.has(cell):
				next[cell] = line[at - 1]
				line.append(cell)
	return next


## Everybody who can walk out now.
static func reachable(cells: PackedInt32Array, size: Vector2i) -> Array[int]:
	var open := walkable(cells, size)
	var found: Array[int] = []
	for i in cells.size():
		if cells[i] < 0:
			continue
		var x := i % size.x
		if i < size.x or open.has(i - size.x) or open.has(i + size.x) or x > 0 and open.has(i - 1) or x < size.x - 1 and open.has(i + 1):
			found.append(i)
	return found


## Squares from this person to the front, or nothing when there is no way.
static func way_out(from: int, open: Dictionary, size: Vector2i) -> Array[int]:
	var path: Array[int] = [from]
	if from < size.x:
		return path
	var best := -1
	var least := 999
	for way: Vector2i in WAYS:
		var to := Vector2i(from % size.x, from / size.x) + way
		var cell := to.y * size.x + to.x
		if to.x < 0 or to.x >= size.x or not open.has(cell):
			continue
		var steps := 0
		var at := cell
		while at >= 0:
			at = open[at]
			steps += 1
		if steps < least:
			least = steps
			best = cell
	if best < 0:
		return []
	while best >= 0:
		path.append(best)
		best = open[best]
	return path
