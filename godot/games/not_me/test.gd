extends RefCounted

const Doodle := preload("res://tests/doodle.gd")
const NotMe := preload("res://games/not_me/not_me.gd")

var hold := 1.0  # seconds the person keeps the parcel


func step(game: Node) -> void:
	if game.seats.waiting:
		game.seats.start()
	if game.phase == NotMe.HOLD and game.seats.human[game.holder] and game._clock > hold:
		game.seats._press(game.holder)
		game.seats._release(game.holder)
	game.advance(1.0 / 60)


func _match(t: RefCounted, number: int, seconds: float) -> Array:
	hold = seconds
	var game: Node = t.open("not_me", number)
	for frame in 60 * 240:
		if game.hud.is_open():
			break
		step(game)
	t.check(game.hud.is_open(), "match %d ends" % number)
	t.check(game.parcel == NotMe.PARCELS, "after seven parcels")
	var points: Array = game.seats.points.duplicate()
	game.free()
	return points


func run(t: RefCounted) -> void:
	# Letting go at once and never letting go are both worse than daring a bit.
	var sums := {0.05: 0, 1.6: 0, 99.0: 0}
	for number in 12:
		for seconds in sums:
			sums[seconds] += _match(t, number, seconds)[0]
	t.check(sums[1.6] > sums[0.05] and sums[1.6] > sums[99.0], "daring pays, greed does not, %s" % sums)

	var game: Node = t.open("not_me", 5)
	t.check(game.seats.waiting, "people can sit down first")
	game.seats._press(2)
	t.check(game.seats.human == [true, false, true, false], "a tap takes a corner")
	game.seats._press(0)
	game.seats._press(2)
	t.check(game.seats.human.count(true) == 1, "somebody always plays")
	game.seats.start()
	for frame in 40:
		game.advance(t.DT)
	var one: int = game.holder
	game._pass_on((one + 1) % 4)
	t.check(game.holder == one, "only the holder can pass")
	game.free()


func pose(game: Node) -> void:
	Doodle.show(game, [
		[[Vector2(24, 46), Vector2(24, 84), Vector2(76, 84), Vector2(76, 46), Vector2(24, 46)], Color.WHITE, 6],
		[[Vector2(18, 46), Vector2(82, 46)], Color.WHITE, 9],
		[[Vector2(50, 50), Vector2(50, 84)], Color.WHITE, 6],
		[Doodle.arc(Vector2(50, 27), Vector2(14, 14), 90, 270).slice(0, 26), Color.WHITE, 4],
		[[Vector2(47, 11)], Doodle.Ui.ACCENT, 9],
		[[Vector2(60, 6), Vector2(67, 2)], Doodle.Ui.ACCENT, 4],
		[[Vector2(61, 13), Vector2(70, 14)], Doodle.Ui.ACCENT, 4],
		[[Vector2(57, 20), Vector2(64, 26)], Doodle.Ui.ACCENT, 4],
	])
