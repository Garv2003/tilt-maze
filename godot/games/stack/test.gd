extends RefCounted

const Stack := preload("res://games/stack/stack.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
var _drops := 0


## Drops well, but not perfectly, so the tower narrows like a real run.
func step(game: Node) -> void:
	game.advance(1.0 / 60)
	if person:
		if person.press_in(game.seconds_to_centre()):
			game.drop()
		return
	var at := Vector2(game._block.position.x, game._block.position.z)
	if at.distance_to(game._under.get_center()) < (0.22 if _drops % 3 == 0 else 0.1):
		_drops += 1
		game.drop()
	elif _drops >= 40 and absf(at.length()) > 3.5:
		game.drop()


func run(t: RefCounted) -> void:
	var under := Rect2(0, 0, 3, 3)
	t.check(Stack.landed(Rect2(1, 0, 3, 3), under) == Rect2(1, 0, 2, 3), "overhang is cut")
	t.check(Stack.landed(Rect2(-1, 0, 3, 3), under) == Rect2(0, 0, 2, 3), "overhang is cut on the left")
	t.check(Stack.landed(Rect2(0.05, 0, 3, 3), under).is_equal_approx(under), "near miss snaps")
	t.check(not Stack.landed(Rect2(3.5, 0, 3, 3), under).has_area(), "miss is a miss")
	var game: Node = t.play("stack", 1, 120.0)
	t.check(game.score >= 30, "a good player reaches 30, got %d" % game.score)
	game.free()
