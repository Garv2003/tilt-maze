extends Node3D
## Block Drop: a block slides over the tower; tap to drop it. Whatever hangs
## over the edge is cut off, and missing the tower ends the run.

signal exit_requested

const Ui := preload("res://shared/ui.gd")

const HEIGHT := 0.5
const START_SIZE := Vector2(3, 3)
const TRAVEL := 4.2
const PERFECT := 0.12  # this close to lined up counts as exact
const CUT_FALL := 14.0
const KEEP := 24  # blocks further down than this are out of sight

var score := 0
var over := false

var _hud := Ui.Hud.new()
var _camera := Camera3D.new()
var _tower: Array[MeshInstance3D] = []
var _cuts: Array[MeshInstance3D] = []
var _block: MeshInstance3D
var _under := Rect2(-START_SIZE / 2, START_SIZE)
var _time := 0.0


## The part of `block` resting on `under`, as seen from above. Empty on a miss.
static func landed(block: Rect2, under: Rect2) -> Rect2:
	if block.get_center().distance_to(under.get_center()) <= PERFECT:
		return Rect2(under.get_center() - block.size / 2, block.size)
	var kept := block.intersection(under)
	return kept if kept.has_area() else Rect2()


func _ready() -> void:
	_hud.back.connect(func() -> void: exit_requested.emit())
	_hud.retry.connect(restart)
	add_child(_hud)
	_hud.title.text = "BLOCK DROP"

	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.BLACK
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.1
	add_child(world)

	var sun := DirectionalLight3D.new()
	# Top, right and left faces each catch a different amount of light.
	sun.rotation_degrees = Vector3(-50, 70, 0)
	sun.light_energy = 0.33
	sun.shadow_enabled = true
	add_child(sun)

	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.size = 9.0
	add_child(_camera)
	restart()
	_camera.position = _camera_target()
	_camera.look_at(_camera.position - Vector3(8, 7, 8))


func restart() -> void:
	for mesh in _tower + _cuts:
		mesh.queue_free()
	_tower.clear()
	_cuts.clear()
	if _block != null:
		_block.queue_free()
	score = 0
	over = false
	_under = Rect2(-START_SIZE / 2, START_SIZE)
	_tower.append(_make(_under, 0, true))
	_hud.message.text = "TAP TO DROP"
	_next_block()


func _next_block() -> void:
	_time = 0.0
	_block = _make(_under, score + 1, score % 2 == 1)
	_slide()


func _slide() -> void:
	var offset := cos(_time * (1.5 + minf(score * 0.04, 1.5))) * -TRAVEL
	var centre := _under.get_center()
	if score % 2 == 0:
		centre.x += offset
	else:
		centre.y += offset
	_block.position = Vector3(centre.x, _block.position.y, centre.y)


func drop() -> void:
	if over:
		return
	var centre := Vector2(_block.position.x, _block.position.z)
	var block := Rect2(centre - _under.size / 2, _under.size)
	var kept := landed(block, _under)
	if not kept.has_area():
		over = true
		_cuts.append(_block)
		_block = null
		_hud.finish("stack", score)
		return

	var level := score + 1
	var white := score % 2 == 1
	_block.queue_free()
	_tower.append(_make(kept, level, white))
	_cut_overhang(block, kept, level, white)
	if _tower.size() > KEEP:
		_tower.pop_front().queue_free()
	_under = kept
	score += 1
	_hud.message.text = str(score)
	Input.vibrate_handheld(12)
	_next_block()


func _cut_overhang(block: Rect2, kept: Rect2, level: int, white: bool) -> void:
	if kept.size.is_equal_approx(block.size):
		return
	var cut := block
	if kept.size.x < block.size.x:
		cut.size.x = block.size.x - kept.size.x
		if block.position.x >= kept.position.x:
			cut.position.x = kept.end.x
	else:
		cut.size.y = block.size.y - kept.size.y
		if block.position.y >= kept.position.y:
			cut.position.y = kept.end.y
	_cuts.append(_make(cut, level, white))


func _make(area: Rect2, level: int, white: bool) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = Vector3(area.size.x, HEIGHT, area.size.y)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.WHITE if white else Color(0.16, 0.16, 0.16)
	paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.material_override = paint
	mesh.position = Vector3(area.get_center().x, level * HEIGHT, area.get_center().y)
	add_child(mesh)
	return mesh


func _camera_target() -> Vector3:
	return Vector3(8, 7 + score * HEIGHT, 8)


func _process(delta: float) -> void:
	_camera.position = _camera.position.lerp(_camera_target(), minf(1.0, delta * 5.0))
	if not over:
		_time += delta
		_slide()
	for i in range(_cuts.size() - 1, -1, -1):
		var cut := _cuts[i]
		var speed: float = cut.get_meta("speed", 0.0) + CUT_FALL * delta
		cut.set_meta("speed", speed)
		cut.position.y -= speed * delta
		if speed > CUT_FALL * 1.6:
			cut.queue_free()
			_cuts.remove_at(i)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		drop()
