extends RefCounted

const Overunder := preload("res://games/overunder/overunder.gd")


## Swaps 0.3 seconds into each open stretch.
func step(game: Node) -> void:
	var at: int = game.track.find(game.current())
	var part: Dictionary = game.track[at]
	var next: Dictionary = game.track[at + 1]
	if part.kind == Overunder.Kind.BOTH and game.x - part.from > 0.3 * Overunder.speed_at(game.x):
		if game.high != (next.kind == Overunder.Kind.HIGH):
			game.tap()
	game.advance(1.0 / 60)


func run(t: RefCounted) -> void:
	for number in 10:
		var game: Node = t.play("overunder", number, 90.0)
		t.check(not game.over, "run %d is never a trap, ended at %.0f" % [number, game.x])
		game.free()
	var idle: Node = t.open("overunder", 3)
	for frame in 60 * 60:
		idle.advance(t.DT)
	t.check(idle.over, "never tapping loses")
	idle.free()
