extends RefCounted
## Best result per game, kept on the phone.

static var path := "user://scores.cfg"


static func best(game: String) -> int:
	var file := ConfigFile.new()
	file.load(path)
	return file.get_value("best", game, 0)


## Stores the score if it beats the best one. Returns the best score.
static func submit(game: String, score: int) -> int:
	var file := ConfigFile.new()
	file.load(path)
	var top: int = maxi(score, file.get_value("best", game, 0))
	file.set_value("best", game, top)
	file.save(path)
	return top
