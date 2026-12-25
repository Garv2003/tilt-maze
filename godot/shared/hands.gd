extends RefCounted
## A hand seen from the back, for games played with hands. Drawn from discs and
## lines, so it is cheap. Call Shapes.prepare(canvas) first.

const Shapes := preload("res://shared/shapes.gd")

const ACROSS := [-36.0, -12.0, 12.0, 36.0]  # index to little finger
const LONG := [62.0, 76.0, 68.0, 48.0]
const THICK := 21.0
## Fingers up for each number, thumb last. Six is the thumb alone.
const COUNT := [
	[false, false, false, false, false],
	[true, false, false, false, false],
	[true, true, false, false, false],
	[true, true, true, false, false],
	[true, true, true, true, false],
	[true, true, true, true, true],
	[false, false, false, false, true],
]


## `up` lists which fingers are stretched, as in COUNT. `size` 1 is about 200
## high. `down` points the fingers towards the bottom of the screen.
static func draw(canvas: CanvasItem, at: Vector2, up: Array, color: Color, size := 1.0, down := false) -> void:
	var way := Vector2(size, -size if down else size)
	var thumb_tip := Vector2(-76, -30) if up[4] else Vector2(-14, 48)
	if up[4]:
		_finger(canvas, at, way, Vector2(-34, 44), thumb_tip, color)
	Shapes.tile(canvas, at + Vector2(0, 40) * way, 100.0 * size, 0.24, color)
	for i in 4:
		var tip: float = -10.0 - LONG[i] if up[i] else -8.0
		_finger(canvas, at, way, Vector2(ACROSS[i], 22), Vector2(ACROSS[i], tip), color)
	if not up[4]:
		_finger(canvas, at, way, Vector2(-40, 50), thumb_tip, color)


static func _finger(canvas: CanvasItem, at: Vector2, way: Vector2, from: Vector2, to: Vector2, color: Color) -> void:
	var a := at + from * way
	var b := at + to * way
	# A black edge keeps neighbours apart.
	for edge in [5.0, 0.0]:
		var wide: float = (THICK + edge) * way.x
		var ink := Color.BLACK if edge > 0.0 else color
		canvas.draw_line(a, b, ink, wide)
		Shapes.disc(canvas, b, wide / 2.0, ink)
		if edge == 0.0:
			Shapes.disc(canvas, a, wide / 2.0, ink)
