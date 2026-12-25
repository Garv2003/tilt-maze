extends RefCounted
## Plays any party game in the tests: starts, hands the device on, draws lines
## and presses buttons at the pace of real people, and looks for leaks.

const Pass := preload("res://shared/pass.gd")

var people := 4
var rng := RandomNumberGenerator.new()
var covers := 0  # cover screens opened
var leaks: Array[String] = []
var _wait := 0.0
var _frame := 0
var _covered := false
var _state := ""
var _lines := 0
var _line_left := 0.0
var _at := Vector2.ZERO
var _by := Vector2.ZERO


## Seconds people take for each kind of step. Estimates, not measured.
const PASSING := 3.5
const CHOOSING := 3.0
const BETWEEN_LINES := 0.7


## One frame. `secrets` are words that nobody may read on a cover.
func step(game: Node, delta: float, secrets: Array = []) -> void:
	var pass_: Pass = game.pass_round
	_frame += 1
	if (pass_.waiting or pass_.covering) and (not _covered or _frame % 15 == 0):
		look(game, secrets)
	_covered = pass_.waiting or pass_.covering
	var state := "%s/%s/%s/%s" % [pass_.waiting, pass_.covering, pass_.player, pass_.choices.map(func(item: Array) -> String: return str(item[0]))]
	if state != _state:
		_state = state
		_lines = rng.randi_range(3, 7)
		_wait = PASSING if pass_.covering else CHOOSING
	_wait -= delta
	if pass_.waiting:
		if pass_.people != people:
			pass_.change(signi(people - pass_.people))
		elif _wait <= 0.0:
			pass_.start()
	elif pass_.covering:
		if _wait <= 0.0:
			if not pass_._held:
				covers += 1
			pass_.hold(true)
	elif "sketch" in game and game.sketch.enabled:
		_draw(game, pass_, delta)
	elif _wait <= 0.0 and not pass_.choices.is_empty() and not game.hud.is_open():
		_wait = CHOOSING
		pass_.pick(rng.randi_range(0, pass_.choices.size() - 1))


## A few wavy lines, then Done.
func _draw(game: Node, pass_: Pass, delta: float) -> void:
	var sketch: Node2D = game.sketch
	if sketch.drawing():
		_by = _by.rotated(rng.randfn(0.0, 0.15))
		_at = (_at + _by * delta).clamp(Vector2.ZERO, sketch.paper)
		sketch.pen_move(_at)
		_line_left -= delta
		if _line_left <= 0.0:
			sketch.pen_up()
			_lines -= 1
			_wait = BETWEEN_LINES
	elif _wait <= CHOOSING - BETWEEN_LINES:
		var full: bool = sketch.most_strokes > 0 and sketch.strokes.size() >= sketch.most_strokes
		if _lines > 0 and not full:
			_at = Vector2(rng.randf(), rng.randf()) * sketch.paper
			_by = Vector2.from_angle(rng.randf() * TAU) * 420.0
			_line_left = rng.randf_range(0.5, 1.3)
			sketch.pen_down(_at)
		else:
			for i in pass_.choices.size():
				if str(pass_.choices[i][0]) in ["Done", "They got it"]:
					pass_.pick(i)
					return


## Nothing under a cover may show: the curtain is whole and solid, and no text
## above it holds a secret.
func look(game: Node, secrets: Array) -> void:
	var pass_: Pass = game.pass_round
	var view := pass_.get_viewport_rect()
	if not pass_._curtain.is_visible_in_tree() or pass_._curtain.color != Color.BLACK \
			or not pass_._curtain.get_global_rect().encloses(view) or game.hud.layer < 1:
		leaks.append("the curtain is open")
	if "sketch" in game and game.sketch.enabled:
		leaks.append("the sheet can be drawn on")
	for node in game.find_children("*", "", true, false):
		if (node is Label or node is Button) and node.is_visible_in_tree():
			for secret in secrets:
				if str(secret).to_lower() in node.text.to_lower() and str(secret) != "":
					leaks.append("%s shows %s" % [node.text, secret])


## Plays one match with this many people. Returns the seconds it took.
func play(t: RefCounted, id: String, count: int, number := 1) -> float:
	var game: Node = t.open(id, number)
	people = count
	rng.seed = number
	var bot: RefCounted = load("res://games/%s/test.gd" % id).new()
	bot.bot = self
	var time := 0.0
	while not game.hud.is_open() and time < 900.0:
		bot.step(game)
		time += 1.0 / 60
	t.check(game.hud.is_open(), "a match with %d people ends" % count)
	t.check(game.pass_round.people == count, "%d people play" % count)
	t.check(leaks.is_empty(), "no secret on a cover: %s" % [leaks.slice(0, 3)])
	game.free()
	return time
