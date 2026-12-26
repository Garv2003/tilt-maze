extends SceneTree
## Makes the boards of One Crown Each and writes boards.txt, a line each:
## score, then the areas as letters. Run it again until it says done:
##   godot --headless --path godot -s games/one_crown/generate.gd

const Logic := preload("res://games/one_crown/logic.gd")
const PATH := "res://games/one_crown/boards.txt"
const WANTED := {5: 8, 6: 14, 7: 20, 8: 20, 9: 18}
const LEAST := {5: 0, 6: 8, 7: 13, 8: 22, 9: 30}  # score, so larger boards are not easier


func _init() -> void:
	var began := Time.get_ticks_msec()
	var boards := []  # [wide, score, text]
	if FileAccess.file_exists(PATH):
		for line in FileAccess.get_file_as_string(PATH).split("\n", false):
			var parts := line.split(" ")
			boards.append([int(sqrt(parts[1].length())), int(parts[0]), parts[1]])
	var rng := RandomNumberGenerator.new()
	rng.seed = began + boards.size() * 31
	var missing := true
	while missing and Time.get_ticks_msec() - began < 90000:
		missing = false
		for wide: int in WANTED:
			var have := boards.filter(func(one: Array) -> bool: return one[0] == wide)
			if have.size() >= WANTED[wide]:
				continue
			missing = true
			var areas := Logic.make(wide, rng)
			if areas.is_empty():
				continue
			var uses := Logic.rate(areas, wide)
			if uses.is_empty():
				continue
			# The first boards need only the two simplest thoughts, and only
			# large ones the three areas at once.
			if wide == 5 and uses[Logic.KILL] + uses[Logic.PAIR] + uses[Logic.TRIO] > 0 or wide < 8 and uses[Logic.TRIO] > 0 or Logic.score(uses) < LEAST[wide]:
				continue
			var text := ""
			for area in areas:
				text += char(97 + area)
			if not have.any(func(one: Array) -> bool: return one[2] == text):
				boards.append([wide, Logic.score(uses), text])
	boards.sort_custom(func(a: Array, b: Array) -> bool: return a[0] * 1000 + a[1] < b[0] * 1000 + b[1])
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	for one in boards:
		file.store_line("%d %s" % [one[1], one[2]])
	file.close()
	for wide: int in WANTED:
		var have := boards.filter(func(one: Array) -> bool: return one[0] == wide)
		print(wide, ": ", have.size(), " scores ", have.map(func(one: Array) -> int: return one[1]))
	print("run again" if missing else "done")
	quit()
