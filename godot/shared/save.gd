extends RefCounted
## Best result per game, kept on the phone.

static var path := "user://scores.cfg"


static func best(game: String) -> int:
	var file := ConfigFile.new()
	file.load(path)
	return file.get_value("best", game, 0)


## Every best at once, for the menu: {id: best}. Reads the file only once.
static func all() -> Dictionary:
	var file := ConfigFile.new()
	file.load(path)
	var found := {}
	for game in file.get_section_keys("best") if file.has_section("best") else PackedStringArray():
		found[game] = file.get_value("best", game, 0)
	return found


## Stores the score if it beats the best one. Returns the best score.
static func submit(game: String, score: int) -> int:
	var file := ConfigFile.new()
	file.load(path)
	var top: int = maxi(score, file.get_value("best", game, 0))
	file.set_value("best", game, top)
	file.save(path)
	return top
