extends "res://shared/pass.gd"
## The lobby and the cover for one to four people. It keeps its own number of
## people, so that a card game does not change it for the party games.

const TABLE := 4


func change(by: int) -> void:
	var before := people
	people = clampi(people + by, 1, TABLE)
	_hud.play("tick" if people != before else "bad", 0.8 + people * 0.06)
	_show_people()


func _show_people() -> void:
	super()
	var rest := TABLE - people
	_big.text = "%d %s" % [people, "person" if people == 1 else "people"]
	if rest > 0:
		_big.text += ",\n%d computer%s" % [rest, "s" if rest > 1 else ""]


func _remembered() -> int:
	var file := ConfigFile.new()
	file.load(Save.path)
	return clampi(file.get_value("change_suit", "people", 1), 1, TABLE)


func _remember() -> void:
	var file := ConfigFile.new()
	file.load(Save.path)
	file.set_value("change_suit", "people", people)
	file.save(Save.path)
