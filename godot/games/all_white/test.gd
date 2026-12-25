extends RefCounted

const Save := preload("res://shared/save.gd")

var _wait := 0


func step(game: Node) -> void:
	_wait += 1
	if _wait % 40 == 0:
		game.tap(game.answer[game.taps])


func run(t: RefCounted) -> void:
	var game: Node = t.open("all_white")
	for number in range(1, 101):
		game.deal(number)
		t.check(not game.solved(), "board %d starts unsolved" % number)
		for tile in game.answer.duplicate():
			game.tap(tile)
		t.check(game.solved(), "board %d can be solved" % number)
	t.check(Save.best("all_white") == 100, "solved boards are saved")
	game.free()
