extends RefCounted

const DeepLine := preload("res://games/deep_line/deep_line.gd")

## Set by tests/ages.gd to play like a person.
var person: RefCounted

var _wait := 0
var _want := 4.5


func step(game: Node) -> void:
	_wait -= 1
	if _wait <= 0:
		_wait = 6
		_want = _dodge(game) if game.phase == DeepLine.SINK else _chase(game)
	var steer: float = (_want - game.hook.x) * (person.pace() / DeepLine.STEER if person else 1.4)
	if person != null:
		steer = person.steer(Vector2(steer, 0)).x
	game.advance(1.0 / 60, clampf(steer, -1, 1))


## The column that stays clear of the next rows and is not far away.
func _dodge(game: Node) -> float:
	var best: float = game.hook.x
	var top := -INF
	var near: Array = game.fish.filter(func(item: Dictionary) -> bool: return item.at.y > game.hook.y - 0.8 and item.at.y < game.hook.y + 5.0)
	for i in 17:
		var x := 0.5 + i * 0.5
		var value := -absf(x - game.hook.x) * 0.15
		for item in near:
			var ahead: float = item.at.y - game.hook.y
			var when := maxf(ahead, 0.0) / DeepLine.sink_speed(game.hook.y)
			var there: float = wrapf(item.at.x + item.speed * when, -1.5, DeepLine.VIEW.x + 1.5)
			var clear: float = absf(there - x) - DeepLine.SIZES[item.weight - 1].x - 0.6
			if clear < 0.0:
				value += clear * 3.0 - 4.0 / (0.5 + maxf(ahead, 0.0))
		if value > top:
			top = value
			best = x
	return best


## Heads for the fish worth most among those that can still be reached.
func _chase(game: Node) -> float:
	var best: float = game.hook.x
	var top := 0.0
	for item in game.fish:
		var ahead: float = game.hook.y - item.at.y
		if ahead < 0.0 or ahead > 9.0:
			continue
		var when := ahead / DeepLine.CLIMB
		var there: float = wrapf(item.at.x + item.speed * when, -1.5, DeepLine.VIEW.x + 1.5)
		var far := absf(there - game.hook.x)
		if far > DeepLine.STEER * when * 0.8 + 0.6 or there < 0.0 or there > DeepLine.VIEW.x:
			continue
		var value: float = DeepLine.points(item.weight, item.at.y) / (0.35 + when)
		if value > top:
			top = value
			best = there
	return best


func run(t: RefCounted) -> void:
	var totals := [0, 0]
	var worst := INF
	for number in 3:
		var game: Node = t.play("deep_line", number, 400.0)
		t.check(game.over and game.cast == DeepLine.CASTS, "run %d ends after five casts" % number)
		totals[0] += game.score
		worst = minf(worst, game.score)
		game.free()
		var still: Node = t.open("deep_line", number)
		for frame in 60 * 400:
			if still.over:
				break
			still.advance(t.DT, 0.0)
		totals[1] += still.score
		still.free()
	t.check(totals[0] > totals[1] * 3, "steering beats a still hook, %s" % [totals])

	var game: Node = t.open("deep_line", 2)
	game.fish.append({"at": Vector2(4.5, 3.0), "speed": 0.0, "weight": 2})
	while game.phase == DeepLine.SINK:
		game.advance(t.DT, 0.0)
	t.check(game.caught == [2] and game.hook.y < 3.2, "the first touch bites and turns the hook round")
	while game.phase == DeepLine.RISE:
		game.advance(t.DT, 0.0)
	t.check(game.score == DeepLine.points(2, 3.0), "the catch is paid at the surface")
	t.check(DeepLine.points(3, 35.0) == 12, "points are weight times depth")
	game.free()

	# Every row leaves room for the hook.
	var rows: Node = t.open("deep_line", 9)
	while rows._next_row < DeepLine.ROPE:
		rows.fish.clear()
		rows._add_row()
		var taken := 0.0
		for item in rows.fish:
			taken += (DeepLine.SIZES[item.weight - 1].x + DeepLine.BITE) * 2.0
		t.check(DeepLine.VIEW.x - taken > 2.0, "a gap in the row at %d m" % rows._next_row)
	rows.free()
