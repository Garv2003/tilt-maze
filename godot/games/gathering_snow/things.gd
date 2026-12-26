extends RefCounted
## What lies about in the village: one mesh for each kind, made of simple shapes.
## Surface 0 takes the colour of the kind, surface 1 is black.

## name, size (radius), how many, how far from the middle they start
const KINDS := [
	["pebbles", 0.19, 230, 0.0], ["hats", 0.38, 120, 1.5], ["benches", 0.72, 64, 7.5], ["snowmen", 1.05, 40, 11.0],
	["trees", 1.55, 36, 15.0], ["sheds", 2.2, 15, 19.0], ["houses", 3.0, 12, 23.0],
]


static func mesh(kind: int) -> ArrayMesh:
	var light := SurfaceTool.new()
	var dark := SurfaceTool.new()
	light.begin(Mesh.PRIMITIVE_TRIANGLES)
	dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blacks := 1
	match kind:
		0:
			_ball(light, 0.19, Vector3(0, 0.12, 0), 6)
			blacks = 0
		1:
			_tube(light, 0.36, 0.36, 0.06, Vector3(0, 0.03, 0))
			_tube(light, 0.22, 0.25, 0.34, Vector3(0, 0.2, 0))
			_tube(dark, 0.255, 0.255, 0.07, Vector3(0, 0.1, 0))
		2:
			_box(light, Vector3(1.4, 0.1, 0.5), Vector3(0, 0.42, 0))
			_box(light, Vector3(1.4, 0.4, 0.1), Vector3(0, 0.78, -0.24))
			for side in [-0.55, 0.55]:
				_box(dark, Vector3(0.12, 0.4, 0.45), Vector3(side, 0.2, 0))
		3:
			_ball(light, 0.72, Vector3(0, 0.6, 0), 10)
			_ball(light, 0.5, Vector3(0, 1.5, 0), 9)
			_ball(light, 0.34, Vector3(0, 2.15, 0), 8)
			_tube(dark, 0.3, 0.3, 0.4, Vector3(0, 2.6, 0))
			_tube(dark, 0.45, 0.45, 0.06, Vector3(0, 2.42, 0))
		4:
			_tube(dark, 0.22, 0.22, 0.7, Vector3(0, 0.35, 0))
			for i in 3:
				_tube(light, 0.0, 1.45 - i * 0.35, 1.3, Vector3(0, 1.2 + i * 0.85, 0))
		5:
			_box(light, Vector3(3.0, 1.7, 2.4), Vector3(0, 0.85, 0))
			_roof(light, Vector3(3.3, 1.0, 2.8), Vector3(0, 2.2, 0))
			_box(dark, Vector3(0.9, 1.3, 0.06), Vector3(0, 0.65, 1.21))
		6:
			_box(light, Vector3(4.2, 2.6, 3.4), Vector3(0, 1.3, 0))
			_roof(light, Vector3(4.8, 1.8, 4.0), Vector3(0, 3.5, 0))
			_box(light, Vector3(0.6, 1.4, 0.6), Vector3(1.2, 4.1, -0.4))
			_box(dark, Vector3(0.9, 1.6, 0.06), Vector3(0, 0.8, 1.71))
			for side in [-1.35, 1.35]:
				_box(dark, Vector3(0.8, 0.8, 0.06), Vector3(side, 1.5, 1.71))
	var made := light.commit()
	if blacks == 1:
		dark.commit(made)
	return made


static func _box(tool: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var shape := BoxMesh.new()
	shape.size = size
	tool.append_from(shape, 0, Transform3D(Basis(), at))


static func _roof(tool: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var shape := PrismMesh.new()
	shape.size = size
	tool.append_from(shape, 0, Transform3D(Basis(), at))


static func _ball(tool: SurfaceTool, radius: float, at: Vector3, parts: int) -> void:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = parts
	shape.rings = parts / 2
	tool.append_from(shape, 0, Transform3D(Basis(), at))


static func _tube(tool: SurfaceTool, top: float, bottom: float, high: float, at: Vector3) -> void:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = high
	shape.radial_segments = 10
	shape.rings = 1
	tool.append_from(shape, 0, Transform3D(Basis(), at))
