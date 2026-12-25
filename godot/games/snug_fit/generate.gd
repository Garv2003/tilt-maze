extends SceneTree
## Makes levels.json in under a minute. From godot/:
##   <godot> --headless --path . -s games/snug_fit/generate.gd
## Cuts many boxes for each level and keeps the one with the most varied pieces.
## Early boxes may be filled in many ways, late ones in very few.

const SnugFit := preload("res://games/snug_fit/snug_fit.gd")
const Test := preload("res://games/snug_fit/test.gd")
const COUNT := 80
const TRIES := 80


func _init() -> void:
	var made := []
	var rng := RandomNumberGenerator.new()
	for number in range(1, COUNT + 1):
		rng.seed = number * 13
		var best := []
		var top := -INF
		for i in TRIES:
			var rows := SnugFit.cut(rng, number)
			if rows in made:
				continue
			var value := _judge(rows, number)
			if value > top:
				top = value
				best = rows
		made.append(best)
		print("%d ways %d score %.1f\n%s" % [number, Test.ways(SnugFit.read(best), 40), top, "\n".join(best)])
	var file := FileAccess.open(SnugFit.FILE, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(made.map(func(rows: Array) -> String: return JSON.stringify(rows))) + "\n]\n")
	file.close()
	quit()


func _judge(rows: Array, number: int) -> float:
	var board := SnugFit.read(rows)
	var shapes := {}
	var value := 0.0
	for piece in board.pieces:
		shapes[piece] = true
		var far := Vector2i.ZERO
		for cell in piece:
			far = far.max(cell + Vector2i.ONE)
		if far.x == 1 or far.y == 1 or far.x * far.y == piece.size():
			value -= 1.0  # plain bars and blocks are dull
	value += shapes.size() * 2.0
	var ways := Test.ways(board, 12)
	return value + (ways * 0.2 if number <= 8 else -ways * 0.35)
