extends RefCounted
## Bridge logic: the links a map allows, and a solver that only uses steps a
## person could take. If it finishes, the map has exactly one answer.

var spots: Array[Vector2i] = []
var needs: Array[int] = []
var ends: Array[Vector2i] = []  # link -> its two islands, by number
var links: Array = []  # island -> its links
var crosses: Array = []  # link -> links it cannot stand together with
## Times the solver had to ask "what if": the measure of difficulty.
var guesses := 0


func setup(islands: Array[Vector2i], numbers: Array[int]) -> void:
	spots = islands
	needs = numbers
	ends.clear()
	links.clear()
	crosses.clear()
	var at := {}
	for i in spots.size():
		at[spots[i]] = i
		links.append([])
	for i in spots.size():
		for way in [Vector2i.RIGHT, Vector2i.DOWN]:
			for far in range(1, 12):
				var other: int = at.get(spots[i] + way * far, -1)
				if other >= 0:
					links[i].append(ends.size())
					links[other].append(ends.size())
					ends.append(Vector2i(i, other))
					break
	for a in ends.size():
		crosses.append([])
		for b in ends.size():
			if a != b and _cross(a, b):
				crosses[a].append(b)


func _cross(a: int, b: int) -> bool:
	var from := spots[ends[a].x]
	var to := spots[ends[a].y]
	var from2 := spots[ends[b].x]
	var to2 := spots[ends[b].y]
	if from.y == to.y and from2.x == to2.x:
		return from.x < from2.x and from2.x < to.x and from2.y < from.y and from.y < to2.y
	if from.x == to.x and from2.y == to2.y:
		return from2.x < from.x and from.x < to2.x and from.y < from2.y and from2.y < to.y
	return false


## The least and most bridges each link can have. Returns [least, most], or []
## if the numbers cannot work out. `start` holds bridges already sure.
func solve(what_if := true, start: Array = []) -> Array:
	guesses = 0
	var least := PackedInt32Array()
	var most := PackedInt32Array()
	least.resize(ends.size())
	most.resize(ends.size())
	most.fill(2)
	for link in start.size():
		least[link] = start[link]
	if not _settle(least, most):
		return []
	var grew := what_if
	while grew:
		grew = false
		for link in ends.size():
			if least[link] == most[link]:
				continue
			for low in [true, false]:
				var a := least.duplicate()
				var b := most.duplicate()
				if low:
					b[link] = least[link]
				else:
					a[link] = most[link]
				if _settle(a, b):
					continue
				guesses += 1
				if low:
					least[link] += 1
				else:
					most[link] -= 1
				if not _settle(least, most):
					return []
				grew = true
				break
	return [least, most]


## Counts round every island until nothing changes. False if it cannot be.
func _settle(least: PackedInt32Array, most: PackedInt32Array) -> bool:
	var grew := true
	while grew:
		grew = false
		for i in spots.size():
			var low := 0
			var high := 0
			for link in links[i]:
				low += least[link]
				high += most[link]
			if low > needs[i] or high < needs[i]:
				return false
			if low == high:
				continue
			for link in links[i]:
				var a := maxi(least[link], needs[i] - high + most[link])
				var b := mini(most[link], needs[i] - low + least[link])
				if a > b:
					return false
				if a != least[link] or b != most[link]:
					low += a - least[link]
					high += b - most[link]
					least[link] = a
					most[link] = b
					grew = true
		for link in ends.size():
			if least[link] > 0:
				for other in crosses[link]:
					if least[other] > 0:
						return false
					if most[other] > 0:
						most[other] = 0
						grew = true
	return joined(most)


## True when every island can be reached over links with a count above zero.
func joined(counts: PackedInt32Array) -> bool:
	return group(counts, 0).size() == spots.size()


func group(counts: PackedInt32Array, from: int) -> Dictionary:
	var seen := {from: true}
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var at: int = queue.pop_back()
		for link in links[at]:
			if counts[link] > 0:
				var to := ends[link].x + ends[link].y - at
				if not seen.has(to):
					seen[to] = true
					queue.append(to)
	return seen
