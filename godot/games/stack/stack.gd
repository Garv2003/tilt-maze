extends Node3D
## Block Drop: a block slides over the tower; tap to drop it. Whatever hangs
## over the edge is cut off, and missing the tower ends the run.

signal exit_requested

const Ui := preload("res://shared/ui.gd")
const Hud := preload("res://shared/hud.gd")

const HEIGHT := 0.5
const START_SIZE := Vector2(3, 3)
const TRAVEL := 4.2
const PERFECT := 0.2  # this close to lined up counts as exact
const CUT_FALL := 14.0
const KEEP := 24  # blocks further down than this are out of sight

var score := 0
var over := false

var hud := Hud.new()
var perfect := 0  # exact drops in a row
var _camera := Camera3D.new()
var _tower: Array[MeshInstance3D] = []
var _cuts: Array[MeshInstance3D] = []
var _block: MeshInstance3D
var _moving := Ui.lit(Ui.ACCENT)
var _under := Rect2(-START_SIZE / 2, START_SIZE)
var _time := 0.0


## The part of `block` resting on `under`, as seen from above. Empty on a miss.
static func landed(block: Rect2, under: Rect2) -> Rect2:
	if block.get_center().distance_to(under.get_center()) <= PERFECT:
		return Rect2(under.get_center() - block.size / 2, block.size)
	var kept := block.intersection(under)
	return kept if kept.has_area() else Rect2()


func _ready() -> void:
	hud.setup(self, "stack", "BLOCK DROP", "TAP TO DROP")

	Ui.light_scene(self)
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
	perfect = 0
	hud.score(0)
	_next_block()


func _next_block() -> void:
	_time = 0.0
	_block = _make(_under, score + 1, score % 2 == 1)
	_block.material_override = _moving
	_slide()


func _rate() -> float:
	return 1.0 + minf(score * 0.04, 2.0)


## Seconds until the block is next above the tower.
func seconds_to_centre() -> float:
	return fposmod(PI / 2.0 - _time * _rate() + 0.6, PI) / _rate() - 0.6 / _rate()


func _slide() -> void:
	var offset := cos(_time * _rate()) * -TRAVEL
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
		hud.shake(10)
		hud.finish(score)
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
	hud.score(score)
	hud.buzz()
	if kept.size.is_equal_approx(block.size):
		perfect += 1
		hud.play("good", 1.0 + minf(perfect, 12) * 0.07)
		hud.burst(_camera.unproject_position(_tower[-1].position), Ui.ACCENT, 8 + perfect * 2)
		if perfect % 4 == 0:
			_under = Rect2(kept.get_center() - _grown(kept.size) / 2.0, _grown(kept.size))
			hud.show_hint("%d IN A ROW: BIGGER BLOCK" % perfect, 1.6)
			hud.play("great")
	else:
		perfect = 0
		hud.play("hit")
	_next_block()


## Four exact drops in a row win back some width.
static func _grown(size: Vector2) -> Vector2:
	return (size + Vector2(0.4, 0.4)).min(START_SIZE)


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
	var paint := Ui.lit(Color.WHITE if white else Color(0.16, 0.16, 0.16))
	var mesh := Ui.block(Vector3(area.size.x, HEIGHT, area.size.y), paint)
	mesh.position = Vector3(area.get_center().x, level * HEIGHT, area.get_center().y)
	add_child(mesh)
	return mesh


func _camera_target() -> Vector3:
	return Vector3(8, 7 + score * HEIGHT, 8)


func _process(delta: float) -> void:
	advance(delta)
	refresh()


func refresh() -> void:
	pass


func advance(delta: float) -> void:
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
	if Ui.is_tap(event):
		drop()
