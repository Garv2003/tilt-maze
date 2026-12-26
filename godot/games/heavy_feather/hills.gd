extends RefCounted
## Endless smooth hills: valleys and tops joined by half waves. x runs to the
## right and heights go up.

var rng := RandomNumberGenerator.new()
var _knots := PackedVector2Array()
var _last := 0


func start(number: int) -> void:
	rng.seed = number
	_last = 0
	_knots = PackedVector2Array([Vector2(-30, 6), Vector2(-6, 6), Vector2(8, 1)])
	_grow(120.0)


func _grow(to: float) -> void:
	while _knots[-1].x < to:
		var from := _knots[-1]
		var far := clampf(from.x / 900.0, 0.0, 1.0)
		var top := _knots.size() % 2 == 1
		var high := rng.randf_range(4.2, 6.4 + far * 1.6) if top else rng.randf_range(0.4, 1.8)
		_knots.append(Vector2(from.x + rng.randf_range(8.5 - far, 12.5), high))


func _find(x: float) -> int:
	if x > _knots[-1].x - 60.0:
		_grow(x + 120.0)
	if _knots[_last].x > x:
		_last = 0
	while _knots[_last + 1].x < x:
		_last += 1
	return _last


func height(x: float) -> float:
	var i := _find(x)
	var a := _knots[i]
	var b := _knots[i + 1]
	return lerpf(a.y, b.y, 0.5 - 0.5 * cos((x - a.x) / (b.x - a.x) * PI))


func slope(x: float) -> float:
	var i := _find(x)
	var a := _knots[i]
	var b := _knots[i + 1]
	return (b.y - a.y) * 0.5 * PI / (b.x - a.x) * sin((x - a.x) / (b.x - a.x) * PI)


## The next valley or top after a place.
func next(x: float) -> Vector2:
	return _knots[_find(x) + 1]
