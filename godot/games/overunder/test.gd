extends RefCounted

const Overunder := preload("res://games/overunder/overunder.gd")

## Set by tests/ages.gd to play with human limits; null plays perfectly.
var person: RefCounted
var _decided := -1.0  # start of the stretch already thought about
var _wrong := false


## Swaps 0.3 seconds into each open stretch.
func step(game: Node) -> void:
	var at: int = game.track.find(game.current())
	var part: Dictionary = game.track[at]
	var next: Dictionary = game.track[at + 1]
	var wanted: bool = next.kind == Overunder.Kind.HIGH
	var late: float = (game.x - part.from) / Overunder.speed_at(game.x) - 0.3
	if part.kind == Overunder.Kind.BOTH and game.high != wanted:
		if person:
			if _decided != part.from:
				_decided = part.from
				_wrong = person.slips()
			if not _wrong and person.press_in(-late):
				game.tap()
		elif late > 0.0:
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
