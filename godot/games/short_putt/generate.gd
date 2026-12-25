extends SceneTree
## Makes holes for holes.txt. A hole is kept only if a plain player gets round
## it and a bank shot with room for error goes in at once.
##   godot --headless --path godot -s games/short_putt/generate.gd -- --group=0 --count=14 --out=<file>

const Golf := preload("res://games/short_putt/short_putt.gd")
const Bot := preload("res://games/short_putt/test.gd")

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var group := 0
	var count := 14
	var out := "user://holes.txt"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--group="):
			group = int(arg.trim_prefix("--group="))
		elif arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var game: Node = Golf.new()
	root.add_child(game)
	game.set_process(false)
	var file := FileAccess.open(out, FileAccess.WRITE)
	var made := 0
	var tries := 0
	var failed := 0  # a layout that keeps failing gives way to the next
	while made < count and tries < 400:
		tries += 1
		_rng.seed = group * 1000 + tries
		var hole := _shape(group, made + failed / 30)
		if _prove(game, hole, group):
			file.store_line(JSON.stringify(hole))
			file.flush()
			made += 1
		else:
			failed += 1
	print("group %d: %d holes from %d tries" % [group, made, tries])
	game.free()
	quit()


func _r(low: float, high: float) -> float:
	return snappedf(_rng.randf_range(low, high), 0.05)


func _shape(group: int, number: int) -> Dictionary:
	var hole := {"start": [_r(2.0, 7.0), 12.0], "cup": [_r(1.5, 7.5), _r(1.8, 2.8)]}
	match group * 10 + number % [3, 4, 5][group]:
		0:  # one block in the way
			var wide := _r(2.0, 3.6)
			hole.cup[0] = _r(3.0, 6.0)
			hole.start[0] = _r(3.5, 5.5)
			hole.walls = [[4.5 - wide / 2.0 + _r(-0.8, 0.8), _r(5.5, 7.5), wide, 0.7]]
		1:  # a strip of sand with a clear side
			hole.sand = [[0.0, _r(5.0, 6.0), _r(5.0, 6.2), 2.2]]
			hole.walls = [[_r(3.0, 4.5), _r(8.5, 9.5), 1.6, 0.6]]
		2:  # two posts
			hole.walls = [[_r(1.5, 3.0), _r(6.0, 8.5), 1.2, 1.2], [_r(5.0, 6.5), _r(4.0, 7.0), 1.2, 1.2]]
		10:  # two shelves
			hole.start[0] = _r(1.5, 4.0)
			hole.walls = [[0.0, _r(8.0, 9.0), _r(4.8, 5.8), 0.6]]
			var wide := _r(4.8, 5.8)
			hole.walls.append([9.0 - wide, _r(4.0, 5.2), wide, 0.6])
		11:  # posts
			hole.walls = []
			for i in 5:
				hole.walls.append([_r(0.8, 7.0), 3.8 + i * 1.35, 1.1, 0.8])
		12:  # a slope beside a block
			var push := 2.2 * (1.0 if _rng.randf() < 0.5 else -1.0)
			hole.slopes = [[0.0, 4.5, 9.0, 4.0, push, 0.0]]
			hole.walls = [[_r(2.5, 4.5), _r(5.5, 7.0), 2.2, 0.7]]
		13:  # a corner round the cup
			hole.cup = [_r(5.8, 7.2), _r(1.6, 2.4)]
			hole.start[0] = _r(5.0, 7.5)
			hole.walls = [[4.3, 4.2, 4.7, 0.6], [_r(1.4, 2.4), _r(7.2, 8.6), 2.4, 0.7]]
			hole.sand = [[0.0, 3.0, 2.0, 2.5]]
		20:  # a gate in a gap
			var y := _r(5.5, 7.0)
			hole.walls = [[0.0, y, 2.6, 0.7], [6.4, y, 2.6, 0.7]]
			hole.gates = [[3.7, y + 0.1, 1.6, 0.5, 1.1, _r(0.16, 0.24)]]
			hole.walls.append([_r(2.0, 5.5), _r(3.4, 4.0), 1.6, 0.6])
		21:  # three shelves
			hole.start[0] = _r(1.5, 3.0)
			hole.walls = [[0.0, 9.2, _r(4.6, 5.6), 0.6], [3.6, 6.5, 5.4, 0.6], [0.0, 3.8, _r(4.6, 5.6), 0.6]]
			hole.cup = [_r(1.5, 4.0), _r(1.5, 2.2)]
		22:  # two gates across open ground
			hole.gates = [[3.2, _r(8.0, 8.8), 2.6, 0.5, 3.0, _r(0.1, 0.16)], [3.2, _r(4.4, 5.2), 2.6, 0.5, -3.0, _r(0.12, 0.18)]]
			hole.walls = [[_r(2.5, 4.5), 6.3, 2.0, 0.7]]
		23:  # a boxed cup
			hole.cup = [4.5, 3.0]
			hole.walls = [[2.9, 4.0, 3.2, 0.5], [2.9 if _rng.randf() < 0.5 else 5.6, 1.6, 0.5, 2.4]]
			hole.sand = [[_r(0.0, 1.0), 6.0, 5.0, 1.8]]
			hole.walls.append([_r(4.5, 6.5), _r(8.0, 9.0), 2.0, 0.6])
		24:  # a slope, a shelf and a gate
			hole.slopes = [[0.0, 7.6, 9.0, 3.0, -2.2, 0.0]]
			hole.walls = [[0.0, 6.4, _r(4.0, 5.0), 0.6]]
			hole.gates = [[5.6, 4.2, 1.8, 0.5, 1.6, _r(0.14, 0.2)]]
	if _rng.randf() < 0.5:
		_mirror(hole)
	return hole


func _mirror(hole: Dictionary) -> void:
	hole.start[0] = 9.0 - hole.start[0]
	hole.cup[0] = 9.0 - hole.cup[0]
	for kind in ["walls", "sand", "slopes", "gates"]:
		for item in hole.get(kind, []):
			item[0] = 9.0 - item[0] - item[2]
			if kind != "walls" and item.size() > 4:
				item[4] = -item[4]


func _prove(game: Node, hole: Dictionary, group: int) -> bool:
	hole.par = 3
	game.load_hole(hole)
	for wall in game.walls:
		if wall.grow(0.75).has_point(game.cup) or wall.grow(0.5).has_point(game.ball):
			return false
	var bot := Bot.new()
	if group > 0 and bot.clear_line(game, game.ball, game.cup) and not hole.has("gates"):
		return false
	# The par: a careful player who only uses plain shots.
	var plain := bot.play_hole(game)
	if plain < 1 or plain > 5:
		return false
	hole.par = clampi(plain, 2, 5)
	# The hole in one with the most room around it.
	game.load_hole(hole)
	var best := []
	var most := 5
	for step in 180:
		for power in [0.34, 0.46, 0.58, 0.7, 0.85, 1.0]:
			var angle := step * TAU / 180.0
			if not game.foresee(Vector2.from_angle(angle) * power).sunk:
				continue
			var room := 0
			for a in [-0.012, 0.0, 0.012]:
				for p in [-0.03, 0.0, 0.03]:
					room += int(game.foresee(Vector2.from_angle(angle + a) * minf(power + p, 1.0)).sunk)
			if room > most:
				most = room
				best = [snappedf(angle, 0.0001), power]
	if best.is_empty():
		return false
	hole.ace = best
	return true
