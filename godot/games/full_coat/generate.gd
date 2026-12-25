extends SceneTree
## Makes levels.json. Takes some minutes. From godot/:
##   <godot> --headless --path . -s games/full_coat/generate.gd
## Rooms are drawn at random, half of them mirrored, and kept when they have no
## trap and need about as many swipes as the level asks for.

const FullCoat := preload("res://games/full_coat/full_coat.gd")
const Test := preload("res://games/full_coat/test.gd")
const COUNT := 80
const MOST_FLOOR := 62  # tiles are bits of one number while searching
const FIRST := [
	["S...", "###.", "....", ".###", "...."],
]

var rng := RandomNumberGenerator.new()


func _init() -> void:
	var made: Array = []
	var seen := {}
	for rows in FIRST:
		made.append({"path": _search(Test.plan_of(rows), 3000), "rows": rows})
	for number in range(made.size() + 1, COUNT + 1):
		rng.seed = number * 77
		var best := {}
		var top := -INF
		var found := 0
		var tries := 0
		while found < 40 and tries < 40000:
			tries += 1
			var rows := _draw_room(number)
			if rows.is_empty() or seen.has(rows):
				continue
			var plan := Test.plan_of(rows)
			if plan.count > MOST_FLOOR or not Test.has_no_trap(plan):
				continue
			found += 1
			var path := _search(plan, 60)
			var area: float = rows.size() * rows[0].length()
			var bits: int = plan.count
			var value: float = -absi(path.length() - _target(number)) + 6.0 * minf(bits / area, 0.75)
			if path != "" and value > top:
				top = value
				best = {"path": path, "rows": rows}
		best.path = _search(Test.plan_of(best.rows), 3000)
		seen[best.rows] = true
		made.append(best)
		print("%d swipes %d want %d tries %d\n%s" % [number, best.path.length(), _target(number), tries, "\n".join(best.rows)])
	var lines := made.map(func(item: Dictionary) -> String: return JSON.stringify(item))
	var file := FileAccess.open(FullCoat.FILE, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(lines) + "\n]\n")
	file.close()
	quit()


func _target(number: int) -> int:
	# Every fifth room is a breather.
	return roundi(4.0 + number * 0.27 - (4 if number % 5 == 0 and number > 5 else 0))


func _draw_room(number: int) -> Array:
	var size := Vector2i(4 + mini(number / 10, 4), 5 + mini(number / 9, 5))
	var walls := {}
	var mirrored := number % 2 == 0
	var share := rng.randf_range(0.14, 0.34)
	for y in size.y:
		for x in size.x:
			if rng.randf() < share:
				walls[Vector2i(x, y)] = true
				if mirrored:
					walls[Vector2i(size.x - 1 - x, y)] = true
	var open := []
	for y in size.y:
		for x in size.x:
			if not walls.has(Vector2i(x, y)):
				open.append(Vector2i(x, y))
	var start: Vector2i = open[rng.randi() % open.size()]
	# Floor that no slide ever crosses becomes wall, then empty edges are cut off.
	var coat := {start: true}
	var stops := {start: true}
	var queue: Array[Vector2i] = [start]
	var box := Rect2i(start, Vector2i.ONE)
	var room := Rect2i(Vector2i.ZERO, size)
	while not queue.is_empty():
		var from: Vector2i = queue.pop_back()
		for way in FullCoat.WAYS.values():
			var at := from
			while room.has_point(at + way) and not walls.has(at + way):
				at += way
				coat[at] = true
				box = box.merge(Rect2i(at, Vector2i.ONE))
			if not stops.has(at):
				stops[at] = true
				queue.append(at)
	if coat.size() < size.x * size.y * 0.55:
		return []
	var rows := []
	for y in range(box.position.y, box.end.y):
		var row := ""
		for x in range(box.position.x, box.end.x):
			var cell := Vector2i(x, y)
			row += "S" if cell == start else "." if coat.has(cell) else "#"
		rows.append(row)
	return rows


## The fewest swipes that coat the floor. Only the `width` most coated states
## are kept after each swipe, so for large rooms it is a very good answer rather
## than a proved shortest one.
func _search(plan: Dictionary, width: int) -> String:
	var layer := [[plan.start, 1 << plan.start, "", 1]]
	var seen := {}
	for swipe in 60:
		var next := []
		for state in layer:
			for i in 4:
				var slide: Array = plan.slides[state[0]][i]
				if slide[0] == state[0]:
					continue
				var coat: int = state[1] | slide[1]
				if coat == plan.all:
					return state[2] + "URDL"[i]
				var key := [slide[0], coat]
				if seen.has(key):
					continue
				seen[key] = true
				next.append([slide[0], coat, state[2] + "URDL"[i], _bits(coat)])
		if next.size() > width:
			next.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
			next.resize(width)
		layer = next
	return ""


static func _bits(x: int) -> int:
	x -= (x >> 1) & 0x5555555555555555
	x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
	x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
	return (x * 0x0101010101010101) >> 56
