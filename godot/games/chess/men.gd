extends RefCounted
## Plain shapes for the six chess pieces. Side 0 is solid, side 1 an outline, so
## the sides never differ by colour alone.

const EDGE := 0.13  # thickness of the outline, as a share of the radius

const SOFT := 0.035  # a fading rim, so edges look smooth

static var _meshes: Array[ArrayMesh] = []  # kinds of side 0, then of side 1


static func _oval(at: Vector2, size: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in 24:
		line.append(at + Vector2.from_angle(TAU * i / 24.0) * size)
	return line


static func _mirrored(half: Array) -> PackedVector2Array:
	var line := PackedVector2Array(half)
	for i in range(half.size() - 1, -1, -1):
		if half[i].x != 0.0:
			line.append(Vector2(-half[i].x, half[i].y))
	return line


static func _join(parts: Array) -> PackedVector2Array:
	var whole: PackedVector2Array = parts[0]
	for i in range(1, parts.size()):
		whole = Geometry2D.merge_polygons(whole, parts[i])[0]
	return whole


static func _prepare() -> void:
	var v := func(x: float, y: float) -> Vector2: return Vector2(x, y)
	var pawn := _join([
		_mirrored([v.call(0.18, -0.1), v.call(0.26, 0.45), v.call(0.56, 0.62), v.call(0.56, 0.86)]),
		_oval(Vector2(0, -0.28), Vector2(0.36, 0.36))])
	var knight := PackedVector2Array([
		Vector2(-0.6, 0.86), Vector2(-0.6, 0.62), Vector2(-0.4, 0.5), Vector2(-0.02, 0.06), Vector2(-0.2, 0.06),
		Vector2(-0.42, 0.24), Vector2(-0.66, 0.2), Vector2(-0.76, -0.04), Vector2(-0.36, -0.58), Vector2(-0.22, -0.72),
		Vector2(-0.08, -0.98), Vector2(0.08, -0.8), Vector2(0.4, -0.58), Vector2(0.6, -0.14), Vector2(0.56, 0.48),
		Vector2(0.66, 0.62), Vector2(0.66, 0.86)])
	var bishop := _join([
		_mirrored([v.call(0.2, -0.2), v.call(0.26, 0.45), v.call(0.6, 0.62), v.call(0.6, 0.86)]),
		_oval(Vector2(0, -0.28), Vector2(0.4, 0.5)), _oval(Vector2(0, -0.82), Vector2(0.15, 0.15))])
	var rook := _mirrored([
		v.call(0.15, -0.64), v.call(0.15, -0.84), v.call(0.34, -0.84), v.call(0.34, -0.64), v.call(0.44, -0.64), v.call(0.44, -0.84),
		v.call(0.64, -0.84), v.call(0.64, -0.4), v.call(0.4, -0.26), v.call(0.44, 0.46), v.call(0.66, 0.62), v.call(0.66, 0.86)])
	var queen := _join([
		_mirrored([v.call(0, -0.84), v.call(0.2, -0.06), v.call(0.46, -0.74), v.call(0.52, 0.0), v.call(0.86, -0.46), v.call(0.46, 0.5), v.call(0.64, 0.62), v.call(0.64, 0.86)]),
		_oval(Vector2(0, -0.84), Vector2(0.13, 0.13)), _oval(Vector2(0.46, -0.72), Vector2(0.13, 0.13)), _oval(Vector2(-0.46, -0.72), Vector2(0.13, 0.13)),
		_oval(Vector2(0.86, -0.46), Vector2(0.13, 0.13)), _oval(Vector2(-0.86, -0.46), Vector2(0.13, 0.13))])
	var king := _join([
		_mirrored([v.call(0, -0.3), v.call(0.34, -0.46), v.call(0.72, -0.28), v.call(0.74, 0.0), v.call(0.44, 0.5), v.call(0.64, 0.62), v.call(0.64, 0.86)]),
		_mirrored([v.call(0.12, -1.04), v.call(0.12, -0.2)]), _mirrored([v.call(0.32, -0.9), v.call(0.32, -0.66)])])
	for side in 2:
		for kind in range(1, 7):
			_meshes.append(_mesh([pawn, knight, bishop, rook, queen, king][kind - 1], kind, side))


## White parts take the colour given when drawing; black stays black.
static func _mesh(shape: PackedVector2Array, kind: int, side: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fill(tool, _grown(shape, 0.1), Color.BLACK)
	_fill(tool, shape, Color.WHITE)
	if side == 1:
		_fill(tool, _grown(shape, -EDGE), Color.BLACK)
	var detail := Color.BLACK if side == 0 else Color.WHITE
	if kind == 2:
		_fill(tool, _oval(Vector2(-0.2, -0.36), Vector2(0.1, 0.1)), detail)
	elif kind == 3:
		_fill(tool, PackedVector2Array([Vector2(-0.03, -0.21), Vector2(0.19, -0.55), Vector2(0.29, -0.49), Vector2(0.07, -0.15)]), detail)
	if kind != 1:
		_fill(tool, PackedVector2Array([Vector2(-0.42, 0.445), Vector2(0.42, 0.445), Vector2(0.42, 0.555), Vector2(-0.42, 0.555)]), detail)
	return tool.commit()


static func _fill(tool: SurfaceTool, shape: PackedVector2Array, color: Color) -> void:
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	for i in Geometry2D.triangulate_polygon(shape):
		_corner(tool, shape[i], color)
	var count := shape.size()
	var rim := PackedVector2Array()
	for i in count:
		var along := (shape[(i + 1) % count] - shape[i - 1]).normalized()
		rim.append(shape[i] - along.orthogonal() * SOFT)
	var clear := Color(color, 0.0)
	# The rim must lie outside, whichever way round the shape was listed.
	if Geometry2D.is_point_in_polygon((rim[0] + shape[0]) / 2.0, shape):
		for i in count:
			rim[i] = shape[i] * 2.0 - rim[i]
	for i in count:
		var j := (i + 1) % count
		for corner in [[shape[i], color], [shape[j], color], [rim[i], clear], [rim[i], clear], [shape[j], color], [rim[j], clear]]:
			_corner(tool, corner[0], corner[1])


static func _corner(tool: SurfaceTool, at: Vector2, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(Vector3(at.x, at.y, 0.0))


static func _grown(shape: PackedVector2Array, by: float) -> PackedVector2Array:
	var best := PackedVector2Array()
	for part in Geometry2D.offset_polygon(shape, by, Geometry2D.JOIN_ROUND):
		if part.size() > best.size() and not Geometry2D.is_polygon_clockwise(part) or best.is_empty():
			best = part
	return best


## `kind` is 1 to 6 as in core.gd. `radius` is half the height.
static func draw(canvas: CanvasItem, kind: int, side: int, at: Vector2, radius: float, ink: Color) -> void:
	if _meshes.is_empty():
		_prepare()
	canvas.draw_mesh(_meshes[kind - 1 + side * 6], null, Transform2D(0.0, Vector2(radius, radius), 0.0, at), ink)
