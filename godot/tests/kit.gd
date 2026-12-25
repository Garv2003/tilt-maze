extends RefCounted
## Handed to every games/<id>/test.gd as `t`.

const Registry := preload("res://games/registry.gd")
const Sheet := preload("res://shared/sheet.gd")
const DT := 1.0 / 60

var failed := 0
var tree: SceneTree
var where := ""


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("FAIL  %s: %s" % [where, what])


## A running game that only moves when the test calls it.
func open(id: String, number := 1) -> Node:
	Sheet.hurry = true
	var game: Node = load(Registry.script_path(id)).new()
	if "rng" in game:
		game.rng.seed = number
	tree.root.add_child(game)
	game.set_process(false)
	return game


## Lets the bot in test.gd play until the run ends or time is up.
func play(id: String, number := 1, seconds := 60.0) -> Node:
	var game := open(id, number)
	var bot: RefCounted = load(Registry.test_path(id)).new()
	for frame in int(seconds / DT):
		if game.hud.is_open():
			break
		bot.step(game)
	return game
