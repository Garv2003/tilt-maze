extends Node2D
## Particle bursts and screen shake, drawn in one pass over the game.

const Settings := preload("res://shared/settings.gd")
const MAX := 120
const GRAVITY := 900.0

var _bits: Array[Dictionary] = []
var _shake := 0.0
var _rng := RandomNumberGenerator.new()


func burst(at: Vector2, color: Color, count := 12) -> void:
	if not Settings.effects:
		return
	for i in mini(count, MAX - _bits.size()):
		_bits.append({
			"at": at,
			"by": Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(90, 420),
			"life": _rng.randf_range(0.25, 0.55),
			"size": _rng.randf_range(5, 13),
			"color": color,
		})
	queue_redraw()


## `strength` in pixels: 6 is a knock, 16 is a crash.
func shake(strength: float) -> void:
	if Settings.effects:
		_shake = maxf(_shake, strength)


func clear() -> void:
	_bits.clear()
	_shake = 0.0
	_move_game(Vector2.ZERO)
	queue_redraw()


func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 45.0)
		_move_game(Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake)
	if _bits.is_empty():
		return
	for i in range(_bits.size() - 1, -1, -1):
		var bit := _bits[i]
		bit.life -= delta
		if bit.life <= 0.0:
			_bits.remove_at(i)
			continue
		bit.by.y += GRAVITY * delta
		bit.at += bit.by * delta
	queue_redraw()


func _move_game(by: Vector2) -> void:
	var game := get_parent().get_parent()
	if game is Node2D:
		game.position = by
	elif game is Node3D:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			camera.h_offset = by.x * 0.01
			camera.v_offset = by.y * 0.01


func _draw() -> void:
	for bit in _bits:
		var side: float = bit.size * minf(1.0, bit.life * 4.0)
		draw_rect(Rect2(bit.at - Vector2(side, side) / 2.0, Vector2(side, side)), bit.color)
