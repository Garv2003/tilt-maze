extends SceneTree
## Plays every action game as four ages and prints how long first runs last.
##   godot --headless --path godot -s tests/ages.gd -- [ids] [--part=1/4] [--age=10]
## A bot takes part when its test.gd has `var person`.

const Kit := preload("res://tests/kit.gd")
const Person := preload("res://tests/person.gd")
const Registry := preload("res://games/registry.gd")
const Save := preload("res://shared/save.gd")
const RUNS := 24
const LONGEST := 120.0


var _ages: Array[String] = []


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	Save.path = "user://ages_%d.cfg" % OS.get_process_id()
	var t := Kit.new()
	t.tree = self
	var ids: Array[String] = []
	_ages.assign(Person.AGES.keys())
	var part := PackedStringArray(["1", "1"])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=").split("/")
		elif arg.begins_with("--age="):
			_ages = [arg.trim_prefix("--age=")]
		else:
			ids.append(arg)
	if ids.is_empty():
		ids = Registry.ids()
	for i in ids.size():
		if i % int(part[1]) == int(part[0]) - 1:
			_game(t, ids[i])
	DirAccess.remove_absolute(Save.path)
	quit()


## A run stopped by the clock has saved nothing, so ask the game.
func _score(game: Node, id: String) -> int:
	if game.hud.is_open() or not "score" in game and not game.has_method("score"):
		return Save.best(id)
	return game.call("score") if game.has_method("score") else game.get("score")


func _game(t: Kit, id: String) -> void:
	if not "person" in load(Registry.test_path(id)).new():
		print("%-12s no human-like bot" % id)
		return
	for age in _ages:
		var times: Array[float] = []
		var scores: Array[int] = []
		var early := 0
		for number in RUNS:
			DirAccess.remove_absolute(Save.path)
			var game := t.open(id, number)
			var bot: RefCounted = load(Registry.test_path(id)).new()
			bot.person = Person.new(age, number)
			var played := 0.0
			while played < LONGEST and not game.hud.is_open():
				bot.step(game)
				played += Kit.DT
			times.append(played)
			scores.append(_score(game, id))
			if played < 20.0:
				early += 1
			game.free()
		times.sort()
		scores.sort()
		print("%-12s age %s  run: worst %5.1fs  middle %5.1fs  best %5.1fs | score: %d / %d / %d | under 20s: %d of %d" % [
			id, age, times[0], times[RUNS / 2], times[-1],
			scores[0], scores[RUNS / 2], scores[-1], early, RUNS])
