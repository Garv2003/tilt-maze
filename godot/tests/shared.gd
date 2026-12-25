extends RefCounted
## Checks for the shared code.

const Tilt := preload("res://shared/tilt.gd")
const Ui := preload("res://shared/ui.gd")
const Sfx := preload("res://shared/sfx.gd")
const Save := preload("res://shared/save.gd")
const Registry := preload("res://games/registry.gd")


func run(t: RefCounted) -> void:
	_tilt(t)
	t.check(Save.best("x") == 0, "no score yet")
	t.check(Save.submit("x", 5) == 5, "first score is kept")
	t.check(Save.submit("x", 3) == 5, "a lower score does not replace it")
	t.check(Save.best("x") == 5, "best is read back")
	t.check(Sfx.nearest_note(1.0) == 0, "no pitch change keeps the base note")
	t.check(Sfx.nearest_note(1.06) in Sfx.SCALE, "a small rise stays on the scale")
	t.check(Sfx.nearest_note(2.0) == 12, "double pitch is an octave")
	t.check(Ui.sentence("TAP TO SWAP") == "Tap to swap", "capitals are softened")
	t.check(Ui.sentence("3.7 SECONDS") == "3.7 seconds", "numbers are kept")
	t.check(Ui.sentence("CHAIN x3") == "Chain x3", "mostly capitals are softened")
	t.check(Ui.name_case("HOLE 1 OF 9") == "Hole 1 of 9", "small words stay small")
	t.check(Ui.name_case("BLOCK DROP") == "Block Drop", "names keep their capitals")
	var seen := {}
	for entry in Registry.LIST:
		t.check(not seen.has(entry[0]), "%s is listed once" % entry[0])
		seen[entry[0]] = true
		if entry[0] in Registry.LIVE:
			t.check(entry[2] in Registry.CALM, "%s needs its place in LIVE" % entry[0])
		t.check(Registry.GROUPS.has(entry[2]), "%s has a known category" % entry[0])
		t.check(entry[1].length() <= 12, "%s fits its card" % entry[1])
		t.check(ResourceLoader.exists(Registry.script_path(entry[0])), "%s has a script" % entry[0])


## A 5 degree lean must read as 5 degrees however the phone is held.
func _tilt(t: RefCounted) -> void:
	var small := deg_to_rad(5)
	for degrees in [0, 45, 75, 90, 135, 180]:
		var pitch := deg_to_rad(degrees)
		var rest := Vector3(0, -sin(pitch), -cos(pitch))
		var side := rest * cos(small) + Vector3.RIGHT * sin(small)
		var forward := Vector3(0, -sin(pitch + small), -cos(pitch + small))
		t.check(Tilt.lean(rest, side).is_equal_approx(Vector2(small, 0)), "right lean at %d" % degrees)
		t.check(Tilt.lean(rest, forward).is_equal_approx(Vector2(0, small)), "down lean at %d" % degrees)
	for x in [-1.0, 1.0]:
		var rest := Vector3(x, 0, 0)
		var down := Vector3(x * cos(small), -sin(small), 0)
		var right := Vector3(x * cos(small), 0, x * sin(small))
		t.check(Tilt.lean(rest, down).is_equal_approx(Vector2(0, small)), "down lean on side %d" % x)
		t.check(Tilt.lean(rest, right).is_equal_approx(Vector2(small, 0)), "right lean on side %d" % x)
	t.check(Tilt.lean(Vector3.DOWN, Vector3.DOWN) == Vector2.ZERO, "no lean at rest")
