extends SceneTree
## Makes levels.json. Takes some minutes. From godot/:
##   <godot> --headless --path . -s games/tip_over/generate.gd
## Each board starts as a random one and is changed tile by tile until its
## shortest answer is as long as the level asks for.

const TipOver := preload("res://games/tip_over/tip_over.gd")
const Test := preload("res://games/tip_over/test.gd")
const COUNT := 80
const FIRST := [
	["###", "#O#", "###", "###", "#S#"],
	["####", "S##.", ".##.", "O##."],
	["#####", "###O#", "#####", "#S###"],
]

var rng := RandomNumberGenerator.new()


func _init() -> void:
	var made: Array = []
	var seen := {}
	for rows in FIRST:
		made.append({"par": Test.solve(TipOver.read(rows)).size(), "rows": rows})
	var number := made.size() + 1
	var turn := 0
	while number <= COUNT:
		turn += 1
		rng.seed = number * 1000 + turn
		var best := _climb(number)
		if best.is_empty() or seen.has(best.rows):
			continue
		seen[best.rows] = true
		made.append(best)
		print("%d par %d want %d try %d\n%s" % [number, best.par, _target(number), turn, "\n".join(best.rows)])
		number += 1
		turn = 0
	var lines := made.map(func(item: Dictionary) -> String: return JSON.stringify(item))
	var file := FileAccess.open(TipOver.FILE, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(lines) + "\n]\n")
	file.close()
	quit()


func _target(number: int) -> int:
	# Every fifth board is a breather.
	return maxi(4, roundi(3.0 + number * 0.36 - (4 if number % 5 == 0 and number > 10 else 0)))


## What a level may contain: weak tiles, pads a, pads b.
func _parts(number: int) -> Array:
	if number < 10: return [0, 0]
	if number < 19: return [3 + number / 6, 0]
	if number < 28: return [0, 1]
	if number < 45: return [[5, 0], [0, 1], [5, 1]][number % 3]
	return [[8, 0], [0, 2], [5, 1], [6, 2]][number % 4]


func _climb(number: int) -> Dictionary:
	var room := Vector2i(4 + mini(number / 9, 3), 4 + mini(number / 7, 5))
	var parts := _parts(number)
	var cells := {}
	for y in room.y:
		for x in room.x:
			if rng.randf() < 0.75:
				cells[Vector2i(x, y)] = "#"
	cells[Vector2i(rng.randi() % room.x, room.y - 1 - rng.randi() % 2)] = "S"
	cells[Vector2i(rng.randi() % room.x, rng.randi() % 2)] = "O"
	var want := _target(number)
	for i in parts[0]:
		_put(cells, room, "w")
	for i in parts[1]:
		_put(cells, room, "ab"[i])
		_put(cells, room, "AB"[i])
		_put(cells, room, "AB"[i])
	if cells.find_key("S") == null or cells.find_key("O") == null:
		return {}
	var score := _judge(cells, want, parts)
	for i in 1600:
		var other := cells.duplicate()
		for change in rng.randi_range(1, 3):
			_change(other, room)
		var now := _judge(other, want, parts)
		if now >= score:
			cells = other
			score = now
	var answer := Test.solve(cells)
	if absi(answer.size() - want) > (1 + number / 25) or not _parts_matter(cells, answer.size(), parts):
		return {}
	var touched := _reached(cells)
	for cell in cells.keys():
		if not touched.has(cell):
			cells.erase(cell)
	for cell in cells.keys():
		if cells[cell] == "#" and not cells.has(cell + Vector2i.UP) and not cells.has(cell + Vector2i.DOWN) \
				and not cells.has(cell + Vector2i.LEFT) and not cells.has(cell + Vector2i.RIGHT):
			return {}
	return {"par": answer.size(), "rows": _rows(cells)}


func _any(cells: Dictionary, room: Vector2i, plain: bool) -> Vector2i:
	while true:
		var at := Vector2i(rng.randi() % room.x, rng.randi() % room.y)
		if not plain or cells.get(at, "#") == "#":
			return at
	return Vector2i.ZERO


func _put(cells: Dictionary, room: Vector2i, letter: String) -> void:
	cells[_any(cells, room, true)] = letter


func _change(cells: Dictionary, room: Vector2i) -> void:
	var at := _any(cells, room, false)
	var letter: String = cells.get(at, ".")
	if letter == ".":
		cells[at] = "#"
	elif letter == "#" and rng.randf() < 0.7:
		cells.erase(at)
	else:
		# Swap with another place, which keeps the number of special tiles.
		var to := _any(cells, room, false)
		var there: String = cells.get(to, ".")
		cells[to] = letter
		if there == ".":
			cells.erase(at)
		else:
			cells[at] = there


## Every tile the block can ever rest on, over all play.
func _reached(cells: Dictionary) -> Dictionary:
	var start := TipOver.start_of(cells)
	var queue: Array[Vector4i] = [Vector4i(start.x, start.y, start.z, 0)]
	var seen := {queue[0]: true}
	var touched := {}
	var next := 0
	while next < queue.size():
		var at := queue[next]
		next += 1
		var lying := Vector3i(at.x, at.y, at.z)
		touched[Vector2i(at.x, at.y)] = true
		touched[TipOver.second_cell(lying)] = true
		if TipOver.is_home(cells, lying):
			continue
		for way in TipOver.WAYS:
			var to := TipOver.rolled(lying, way)
			if TipOver.holds(cells, to, at.w):
				var key := Vector4i(to.x, to.y, to.z, TipOver.pressed(cells, to, at.w))
				if not seen.has(key):
					seen[key] = true
					queue.append(key)
	return touched


func _judge(cells: Dictionary, want: int, parts: Array) -> float:
	var answer := Test.solve(cells)
	if answer.is_empty():
		return -1000.0
	var at := TipOver.start_of(cells)
	var used := {}
	for way in answer:
		at = TipOver.rolled(at, way)
		used[Vector2i(at.x, at.y)] = true
		used[TipOver.second_cell(at)] = true
	var touched := _reached(cells)
	var spare := touched.size() - used.size()
	# A few false trails make a puzzle, a big empty floor makes a mess, and
	# tiles nobody can reach are litter.
	var score := -6.0 * absi(answer.size() - want) - 0.6 * absf(spare - (4 + want / 5.0))
	score -= 0.5 * (cells.size() - touched.size())
	if parts != [0, 0] and not _parts_matter(cells, answer.size(), parts):
		score -= 12.0
	return score


## Weak tiles must make the way longer and pads must be needed.
func _parts_matter(cells: Dictionary, par: int, parts: Array) -> bool:
	if parts[0] > 0:
		var strong := cells.duplicate()
		for cell in strong:
			if strong[cell] == "w":
				strong[cell] = "#"
		if Test.solve(strong).size() >= par:
			return false
	for i in parts[1]:
		var dead := cells.duplicate()
		dead[dead.find_key("ab"[i])] = "#"
		if not Test.solve(dead).is_empty():
			return false
	return true


func _rows(cells: Dictionary) -> Array:
	var box := Rect2i(cells.keys()[0], Vector2i.ONE)
	for cell in cells:
		box = box.merge(Rect2i(cell, Vector2i.ONE))
	var rows := []
	for y in range(box.position.y, box.end.y):
		var row := ""
		for x in range(box.position.x, box.end.x):
			row += cells.get(Vector2i(x, y), ".")
		rows.append(row)
	return rows
