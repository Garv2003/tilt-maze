extends RefCounted
## Shapes made of squares, drawn as one joined piece with round outer corners.
## Used by row_drop and right_door. All tiles are drawn before all joints, so
## the graphics chip gets them in few batches.

const Shapes := preload("res://shared/shapes.gd")
const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const WAYS := {Vector2i.UP: UP, Vector2i.RIGHT: RIGHT, Vector2i.DOWN: DOWN, Vector2i.LEFT: LEFT}


## Which neighbours each square is joined to.
static func links(cells: Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	for cell: Vector2i in cells:
		var bits := 0
		for way: Vector2i in WAYS:
			if cell + way in cells:
				bits |= WAYS[way]
		found.append(bits)
	return found


static func tile(canvas: CanvasItem, corner: Vector2, side: float, gap: float, color: Color) -> void:
	Shapes.tile(canvas, corner + Vector2(side, side) / 2.0, side - gap * 2.0, 0.18, color)


## Fills the gaps to the right and below. `full` closes the pinhole in the
## middle of four joined squares.
static func joint(canvas: CanvasItem, corner: Vector2, side: float, gap: float, bits: int, full: bool, color: Color) -> void:
	var inner := side - gap * 2.0
	if bits & RIGHT:
		canvas.draw_rect(Rect2(corner + Vector2(side / 2.0, gap), Vector2(side, inner)), color)
	if bits & DOWN:
		canvas.draw_rect(Rect2(corner + Vector2(gap, side / 2.0), Vector2(inner, side)), color)
	if full:
		canvas.draw_rect(Rect2(corner + Vector2(side - gap - 1.0, side - gap - 1.0), Vector2(gap, gap) * 2.0 + Vector2(2, 2)), color)


## A whole shape with its own corner at `from`.
static func shape(canvas: CanvasItem, cells: Array, from: Vector2, side: float, gap: float, color: Color) -> void:
	var bits := links(cells)
	for cell: Vector2i in cells:
		tile(canvas, from + Vector2(cell) * side, side, gap, color)
	for i in cells.size():
		var cell: Vector2i = cells[i]
		joint(canvas, from + Vector2(cell) * side, side, gap, bits[i], bits[i] & RIGHT and bits[i] & DOWN and cell + Vector2i.ONE in cells, color)
