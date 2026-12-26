extends "res://tests/pass_bot.gd"
## Plays the "Secrets" party games in the tests. The test says how long people
## think and what they press; this looks for text that is cut off, and writes
## down all that people who may not look could still see or hear.

const Sfx := preload("res://shared/sfx.gd")

const STEP := 1.0 / 30  # coarser than a frame, so whole matches are quick to play

var think: Callable  ## think.call(game) -> seconds
var act: Callable  ## act.call(game), makes one move
var trace: PackedStringArray = []
var tight := {}  # texts that do not fit
var time := 0.0
var given := 0  # times the device went on without a cover, counted by the test
var stop := ""  ## a twin match ends at the first line of the trace that holds this
var _met := false
var _last := ""
var _offered: Array = []
var _named := ""


func step(game: Node, delta: float, secrets: Array = []) -> void:
	var pass_: Pass = game.pass_round
	_frame += 1
	time += delta
	if (pass_.waiting or pass_.covering) and (not _covered or _frame % 8 == 0):
		look(game, secrets)
	_covered = pass_.waiting or pass_.covering
	var state := "%s %d" % [_covered, game.phase]
	if state != _state or not is_same(pass_.choices, _offered):
		_state = state
		_offered = pass_.choices
		_named = "|".join(_offered.map(func(item: Array) -> String: return str(item[0])))
		_wait = PASSING if pass_.covering or pass_.waiting else float(think.call(game))
		_fits(game)
	_note(game)
	_wait -= delta
	if _wait > 0.0 or game.hud.is_open():
		return
	if pass_.waiting:
		if pass_.people != people:
			pass_.change(signi(people - pass_.people))
		else:
			pass_.start()
	elif pass_.covering:
		if not pass_._held:
			covers += 1
		pass_.hold(true)
	else:
		_state = ""
		act.call(game)


## What everybody can see: nothing while one person looks in secret.
func _note(game: Node) -> void:
	var now := ""
	if game.pass_round.covering or not game.private():
		var pass_: Pass = game.pass_round
		for node: Label in [game.hud.message, game.hud.hint, pass_._big, pass_._small, pass_._line]:
			now += node.text + "|"
		now += _named
	if now != _last:
		_last = now
		_write(now)


func hear(cue: String, pitch: float) -> void:
	_write("%s %.3f" % [cue, pitch])


func _write(line: String) -> void:
	trace.append("%d %s" % [_frame, line])
	_met = _met or (stop != "" and stop in line)


func _fits(game: Node) -> void:
	var pass_: Pass = game.pass_round
	var view := pass_.get_viewport_rect().size
	for node: Label in [pass_._big, pass_._small, pass_._line, pass_._hud.hint]:
		if node.text != "" and node.get_line_count() * node.get_line_height() > node.size.y + 4.0:
			tight[node.text] = true
	var title: Label = game.hud.message
	if title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x > view.x - 264.0:
		tight["title: " + title.text] = true
	var wide: float = (game.hud.area().size.x - pass_.GAP * (pass_._grid.columns - 1)) / pass_._grid.columns
	for item in pass_.choices:
		if item[0] is String and title.get_theme_font("font").get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x > wide - 14.0:
			tight["button: " + item[0]] = true


## Plays a whole match. `setup.call(game)`, if given, runs after every frame, to
## change a secret for a twin match.
func match_of(t: RefCounted, id: String, count: int, number: int, secrets := Callable(), meddle := Callable()) -> Node:
	var game: Node = t.open(id, number)
	people = count
	game.pass_round.people = count
	game.pass_round._show_people()
	rng.seed = number
	Sfx.heard = hear
	while not game.hud.is_open() and not _met and time < 1500.0:
		step(game, STEP, secrets.call(game) if secrets.is_valid() else [])
		game.advance(STEP)
		if meddle.is_valid():
			meddle.call(game)
	Sfx.heard = Callable()
	t.check(game.hud.is_open() or _met, "a match with %d people ends" % count)
	t.check(game.pass_round.people == count, "%d people play" % count)
	t.check(leaks.is_empty(), "no secret on a cover: %s" % [leaks.slice(0, 3)])
	t.check(tight.is_empty(), "all text fits: %s" % [tight.keys().slice(0, 5)])
	return game


## Whether two matches look and sound the same to people who may not look, up to
## the first line that holds `until`.
static func same(a: PackedStringArray, b: PackedStringArray, until: String) -> String:
	for i in mini(a.size(), b.size()):
		if until in a[i] and until in b[i]:
			return ""
		if a[i] != b[i]:
			return "%s <> %s" % [a[i], b[i]]
	return "never came to '%s'" % until
