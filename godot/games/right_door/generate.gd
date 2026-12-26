extends SceneTree
## Makes the rooms of Right Door and writes levels.json. Run it again until it
## says done:
##   godot --headless --path godot -s games/right_door/generate.gd
## Each room is [wide, high, blocks, doors] and the solver's moves. The number
## of moves that only make room rises from level to level.

const Room := preload("res://games/right_door/room.gd")
const PATH := "res://games/right_door/levels.json"
const COUNT := 80


## How hard a level should be: [size, blocks, signs, big, least and most
## moves that do not lead out].
static func wish(level: int) -> Array:
	if level <= 3:
		return [Vector2i(4, 4), 1 + level, mini(1 + level / 2, 2), 0.0, 0, 0]
	if level <= 6:
		return [Vector2i(4, 5), 4, 2, 0.2, 0, 0]
	if level <= 10:
		return [Vector2i(5, 5), 5, 3, 0.4, 1, 1]
	if level <= 18:
		return [Vector2i(5, 6), 6, 3, 0.5, 1, 2]
	if level <= 30:
		return [Vector2i(5, 6), 7, 4, 0.6, 2, 3]
	if level <= 45:
		return [Vector2i(6, 6), 8, 4, 0.7, 3, 4]
	if level <= 60:
		return [Vector2i(6, 7), 9, 5, 0.7, 3, 5]
	return [Vector2i(6, 7), 10, 5, 0.7, 4, 9]


func _init() -> void:
	var began := Time.get_ticks_msec()
	var levels: Array = []
	if FileAccess.file_exists(PATH):
		levels = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var rng := RandomNumberGenerator.new()
	rng.seed = began + levels.size() * 97
	var tries := 0
	while levels.size() < COUNT and Time.get_ticks_msec() - began < 90000:
		var level := levels.size() + 1
		var want := wish(level)
		var room := Room.new()
		var places := room.scatter(rng, want[0], want[1], want[2], want[3])
		if places.is_empty():
			continue
		tries += 1
		var out := places.duplicate()
		var gone := room.let_out(out).size()
		# In the first rooms all can go at once, later ones need some thought.
		if level > 10 and gone > want[1] / 2:
			continue
		var moves := room.solve(places, 60 if level < 31 else 150)
		var extra: int = moves.size() - want[1]
		if moves.is_empty() or extra < want[4] or extra > want[5]:
			continue
		levels.append([room.to_list(places), moves])
		print(level, " extra ", extra, " free ", gone, " tries ", tries, " t ", (Time.get_ticks_msec() - began) / 1000)
		tries = 0
	if levels.size() == COUNT:
		levels.sort_custom(func(a: Array, b: Array) -> bool:
			return a[0][2].size() * 100 + a[1].size() < b[0][2].size() * 100 + b[1].size())
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(levels.map(func(one: Array) -> String: return JSON.stringify(one))) + "\n]\n")
	file.close()
	print("done" if levels.size() == COUNT else "run again")
	quit()
