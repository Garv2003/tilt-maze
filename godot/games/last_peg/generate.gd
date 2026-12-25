extends SceneTree
## Makes levels.json in a minute or two. From godot/:
##   <godot> --headless --path . -s games/last_peg/generate.gd
## Makes several boards for each level and keeps the one that random jumping
## solves about as often as the level should allow.

const Game := preload("res://games/last_peg/last_peg.gd")
const Test := preload("res://games/last_peg/test.gd")
const TRIES := 10
const RUNS := 40
const SQUARE3 := ["ooo", "ooo", "ooo"]
const SQUARE4 := ["oooo", "oooo", "oooo", "oooo"]
const PLUS := ["#ooo#", "ooooo", "ooooo", "ooooo", "#ooo#"]
## The full cross with only its middle empty, and one way to end there.
const LAST := [
	26, 24, 23, 25, 21, 23, 38, 24, 17, 31, 15, 17, 30, 16, 44, 30, 46, 44, 17, 15, 14, 16, 9, 23, 23, 37, 19, 17, 4, 18, 25,
	11, 2, 4, 4, 18, 17, 19, 39, 25, 34, 32, 20, 34, 28, 30, 31, 29, 44, 30, 29, 31, 31, 33, 34, 32, 32, 18, 19, 17, 10, 24,
]
const COUNTS := [
	2, 3, 4, 4, 5, 5, 6, 6, 7, 6, 7, 8, 7, 8, 9, 8, 9, 9, 10, 8,
	10, 10, 11, 10, 11, 12, 10, 11, 12, 13, 11, 12, 13, 12, 14, 12, 13, 14, 15, 13,
	14, 15, 16, 14, 16, 17, 15, 17, 18, 16, 18, 19, 17, 20, 18, 20, 21, 19, 22,
]


func _init() -> void:
	var made := []
	var rng := RandomNumberGenerator.new()
	for number in range(1, COUNTS.size() + 1):
		rng.seed = number * 17
		var shapes: Array = [SQUARE3] if number <= 4 else [SQUARE4, PLUS] if number <= 14 else [PLUS] + Game.SHAPES.slice(1, 3) if number <= 30 else Game.SHAPES
		var shape: Array = shapes[number % shapes.size()]
		var wish := 0.9 * exp(-number * 0.11)
		var best := {}
		var top := INF
		var luck := 0.0
		var tried := 0
		# Large boards often run into a dead end on the way back.
		while tried < TRIES or best.is_empty():
			tried += 1
			var board := Game.make(rng, shape, COUNTS[number - 1])
			if board.is_empty() or board in made:
				continue
			var share := Test.luck(board, rng, RUNS)
			if absf(share - wish) < top:
				top = absf(share - wish)
				best = board
				luck = share
		made.append(best)
		print("%d: %d pegs, random wins %.2f, wish %.2f" % [number, COUNTS[number - 1], luck, wish])
	var full: Array = Game.SHAPES[0].map(func(row: String) -> String: return row.replace("o", "*"))
	full[3] = "***o***"
	made.append({"rows": full, "path": LAST})
	var file := FileAccess.open(Game.FILE, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(made.map(func(board: Dictionary) -> String: return JSON.stringify(board))) + "\n]\n")
	file.close()
	quit()
