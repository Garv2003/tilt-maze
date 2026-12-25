extends RefCounted
## Ten marks for ten players, told apart by shape. The first four are those of
## seats.gd.

const Shapes := preload("res://shared/shapes.gd")
const Seats := preload("res://shared/seats.gd")


static func draw(canvas: CanvasItem, who: int, at: Vector2, r: float, ink := Color.WHITE, back := Color.BLACK) -> void:
	match who:
		4:  # cross
			canvas.draw_rect(Rect2(at - Vector2(r, r * 0.34), Vector2(r, r * 0.34) * 2.0), ink)
			canvas.draw_rect(Rect2(at - Vector2(r * 0.34, r), Vector2(r * 0.34, r) * 2.0), ink)
		5:  # ring
			Shapes.ring(canvas, at, r, 0.35, ink)
		6:  # star
			var line := PackedVector2Array()
			for i in 10:
				line.append(at + Vector2.UP.rotated(PI * i / 5.0) * r * (1.1 if i % 2 == 0 else 0.46))
			canvas.draw_colored_polygon(line, ink)
		7:  # heart
			for side in [-1.0, 1.0]:
				Shapes.disc(canvas, at + Vector2(side * r * 0.47, -r * 0.35), r * 0.53, ink)
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-r * 0.93, -r * 0.1), at + Vector2(0, -r * 0.45),
				at + Vector2(r * 0.93, -r * 0.1), at + Vector2(0, r)]), ink)
		8:  # moon
			Shapes.disc(canvas, at, r, ink)
			Shapes.disc(canvas, at + Vector2(r * 0.55, -r * 0.2), r * 0.82, back)
		9:  # hourglass
			for side in [-1.0, 1.0]:
				canvas.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-r * 0.8, side * r), at + Vector2(r * 0.8, side * r)]), ink)
		_:
			Seats.mark(canvas, who, at, r, ink, back)
