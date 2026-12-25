extends RefCounted
## A drawing for the menu picture of games whose own screens are mostly words.
## Points go from 0 to 100 across the square picture.

const Ui := preload("res://shared/ui.gd")


## `lines` holds [points, colour, width]; a line with one point is a dot.
static func show(game: Node, lines: Array) -> void:
	var room: Rect2 = game.hud.area()
	var side := minf(room.size.x, room.size.y)
	var corner := room.get_center() - Vector2(side, side) / 2.0
	var layer := CanvasLayer.new()
	layer.layer = 90
	game.add_child(layer)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = game.get_viewport().get_visible_rect().size
	layer.add_child(back)
	for item in lines:
		var line := Line2D.new()
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.antialiased = true
		line.default_color = item[1]
		line.width = item[2] * side / 100.0
		for point in item[0]:
			line.add_point(corner + point * side / 100.0)
		if item[0].size() == 1:
			line.add_point(corner + (item[0][0] + Vector2(0.1, 0)) * side / 100.0)
		layer.add_child(line)


static func arc(at: Vector2, radius: Vector2, from: float, to: float) -> Array:
	return range(33).map(func(i: int) -> Vector2:
		return at + Vector2.from_angle(deg_to_rad(lerpf(from, to, i / 32.0))) * radius)
