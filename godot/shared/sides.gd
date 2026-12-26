extends "res://shared/duel.gd"
## The two sides next to each other: left and right of a net, not above and below.

func begin(hint: String) -> void:
	super(hint)
	if two:
		_hud.show_hint("LEFT AND RIGHT HALF EACH" if DisplayServer.is_touchscreen_available() else "WASD LEFT, ARROWS RIGHT")


func side_at(at: Vector2) -> int:
	return int(two and at.x > _hud.area().get_center().x)


func keys(side: int) -> Vector2:
	return super(1 - side) if two else super(side)


func finish() -> void:
	if two:
		_hud.finish_match("Left player wins" if points[0] > points[1] else "Right player wins", "%d - %d" % points)
	else:
		super()
