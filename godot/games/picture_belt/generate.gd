extends SceneTree
## Picks the levels of Picture Belt and writes levels.json. Takes minutes, so
## it works on what is missing and can be run again until it says done:
##   godot --headless --path godot -s games/picture_belt/generate.gd
## Many made-up players try every level. Early levels are kept when nearly all
## of them win, late ones when few win who never plan ahead.

const Belt := preload("res://games/picture_belt/belt.gd")
const Test := preload("res://games/picture_belt/test.gd")
const PATH := "res://games/picture_belt/levels.json"
const COUNT := 80
const PICTURES := 20
const TRIES := 8


func _init() -> void:
	var began := Time.get_ticks_msec()
	var levels: Array = []
	if FileAccess.file_exists(PATH):
		levels = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var rng := RandomNumberGenerator.new()
	while levels.size() < COUNT and Time.get_ticks_msec() - began < 90000:
		var level := levels.size() + 1
		var least := 8 if level <= 6 else 6 if level <= 12 else 4 if level <= 20 else 2 if level <= 34 else 0
		var most := 8 if level <= 12 else 7 if level <= 20 else 5 if level <= 34 else 3
		var picture := level - 1 if level <= PICTURES else level * 7 % PICTURES
		var tries := 0
		while true:
			tries += 1
			var number := level * 1000 + tries
			var plan := [picture, number, 0, 14, 0, 0.0, 2, 0.0]
			if level > 3:
				plan = [picture, number, 1 + level / 8, 10, 0, 0.6, 4, 0.3]
			if level > 12:
				plan = [picture, number, mini(level / 6, 4), 8, int(level % 3 != 0), 0.7, 5, 0.7]
			if level > 26:
				plan = [picture, number, 5, 5 + level % 3, int(level % 5 != 0), 0.9, 4, 0.85]
			var won := 0
			for i in TRIES:
				rng.seed = i
				won += int(Test.new().play_made(Belt.build(plan, level), rng, 0.4 if level <= 6 else 0.85))
				if won > most or won + TRIES - 1 - i < least:
					won = -1
					break
			if won >= least:
				levels.append(plan)
				print(level, " ", plan, " won ", won, " after ", tries)
				break
			if tries % 40 == 0:
				picture = (picture + 1) % PICTURES
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(levels.map(func(plan: Array) -> String: return JSON.stringify(plan))) + "\n]\n")
	file.close()
	print("done" if levels.size() == COUNT else "run again")
	quit()
