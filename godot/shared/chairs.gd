extends "res://shared/pass.gd"
## people.gd with other numbers of chairs: up to `most` people, and computers in
## the chairs that are left of `table`. The number is remembered in the same place.

var most := 4
var table := 4


func change(by: int) -> void:
	var before := people
	people = clampi(people + by, 1, most)
	_hud.play("tick" if people != before else "bad", 0.8 + people * 0.06)
	_show_people()


func _show_people() -> void:
	super()
	var rest := table - people
	_big.text = "%d %s" % [people, "person" if people == 1 else "people"]
	if rest > 0:
		_big.text += ",\n%d computer%s" % [rest, "s" if rest > 1 else ""]


func _remembered() -> int:
	var file := ConfigFile.new()
	file.load(Save.path)
	return clampi(file.get_value("change_suit", "people", 1), 1, most)


func _remember() -> void:
	var file := ConfigFile.new()
	file.load(Save.path)
	file.set_value("change_suit", "people", people)
	file.save(Save.path)
