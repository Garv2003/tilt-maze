extends Node3D
## A plain player made of a few blocks, about two units tall, with its middle at
## the origin so it can lean and dive.

const Ui := preload("res://shared/ui.gd")

var _tinted: Array[MeshInstance3D] = []
var _belt: MeshInstance3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []


func _init() -> void:
	var black := Ui.paint(Color.BLACK)
	_part(self, Vector3(0.52, 0.7, 0.28), Vector3(0, 0.12, 0), null)
	_belt = _part(self, Vector3(0.54, 0.14, 0.3), Vector3(0, 0.1, 0), black)
	var head := Ui.ball(0.2, null)
	head.position.y = 0.72
	add_child(head)
	_tinted.append(head)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.15, -0.24, 0)
		add_child(leg)
		_part(leg, Vector3(0.18, 0.72, 0.2), Vector3(0, -0.36, 0), null)
		_legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.34, 0.42, 0)
		add_child(arm)
		_part(arm, Vector3(0.14, 0.66, 0.16), Vector3(0, -0.3, 0), null)
		_arms.append(arm)


func _part(on: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var node := Ui.block(size, material)
	node.position = at
	on.add_child(node)
	if material == null:
		_tinted.append(node)
	return node


## The side above also wears a belt, so the two differ in more than shade.
func wear(material: Material, belt: bool) -> void:
	for node in _tinted:
		node.material_override = material
	_belt.visible = belt


## `swing` is where the legs are in a step; `up` how far the arms are raised.
func move(swing: float, up: float) -> void:
	for i in 2:
		var way := 1.0 if i == 0 else -1.0
		_legs[i].rotation.x = swing * way
		_arms[i].rotation = Vector3(-swing * way * 0.7, 0, way * (0.25 + up * 2.6) * -1.0)
