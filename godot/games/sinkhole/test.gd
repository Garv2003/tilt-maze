extends RefCounted

const Sinkhole := preload("res://games/sinkhole/sinkhole.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted


func step(game: Node) -> void:
	var way := _steer(game)
	game.advance(1.0 / 60, person.steer(way) if person else way)


func run(t: RefCounted) -> void:
	var scores: Array[int] = []
	for number in 12:
		var game: Node = t.play("sinkhole", number, 90.0)
		scores.append(game.rings)
		game.free()
	scores.sort()
	t.check(scores[6] >= 10, "survivable, bot rings %s" % [scores])
	var still: Node = t.open("sinkhole")
	still._left[still._at] = still.crack_time()
	still.advance(t.DT, Vector2.ZERO)
	t.check(not still.over and not still.is_hole(still._at), "the first early fall is forgiven")
	still._left[still._at] = still.crack_time()
	still.advance(t.DT, Vector2.ZERO)
	t.check(still.over, "a dropped tile ends the run")
	still.free()


## Heads for the ring around the holes.
func _steer(game: Node) -> Vector2:
	var from: Vector2i = game._at
	var came := {game.ring: game.ring}
	var queue: Array[Vector2i] = [game.ring]
	while not queue.is_empty() and not came.has(from):
		var at: Vector2i = queue.pop_front()
		for way in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var to: Vector2i = at + way
			var inside := Rect2i(Vector2i.ZERO, Sinkhole.SIZE).has_point(to)
			if inside and not came.has(to) and (to == from or not game._left.has(to)):
				came[to] = at
				queue.append(to)
	var target: Vector2 = Vector2(came.get(from, from)) + Vector2(0.5, 0.5)
	if person:
		var speed: Vector2 = ((target - game.marble.pos) * person.pace() * 1.4).limit_length(5.0)
		return ((speed - game.marble.vel) * person.pace() / 13.0).limit_length(1.0)
	return ((target - game.marble.pos) * 1.2 - game.marble.vel * 0.22).limit_length(1.0)
