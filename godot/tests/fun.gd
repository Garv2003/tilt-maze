extends SceneTree
## Measures what usually makes a small game fun or dull, by watching human-like
## players and everything the game answers them with:
##   godot --headless --path godot -s tests/fun.gd -- [ids] [--part=1/4]
## It cannot tell whether a game is fun. It finds the common reasons it is not,
## and points at the games a person should try first.
##
##   run     middle run in seconds, ages 10 and 24
##   skill   how much better a steadier player scores (x1.0 = skill is useless)
##   wait    longest usual stretch, in seconds, with no answer from the game
##   treats  good, great and win cues a minute
##   rise    how much busier the last third is than the first
##   kinds   how many different things happen
##   vary    spread of scores between runs of equal players
##   mix     loudest moment of all sounds together (over 1.0 would crackle)

const Kit := preload("res://tests/kit.gd")
const Person := preload("res://tests/person.gd")
const Registry := preload("res://games/registry.gd")
const Save := preload("res://shared/save.gd")
const Sfx := preload("res://shared/sfx.gd")
const Listen := preload("res://tests/listen.gd")
const RUNS := 10
const LONGEST := 90.0
const TREATS := ["good", "great", "win"]

var _events: Array = []
var _now := 0.0
var _waves := {}
var _digits := RegEx.create_from_string("[0-9]+")


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	Save.path = "user://fun_%d.cfg" % OS.get_process_id()
	Sfx.heard = func(cue: String, pitch: float) -> void: _events.append([_now, cue, pitch])
	var t := Kit.new()
	t.tree = self
	var ids: Array[String] = []
	var part := PackedStringArray(["1", "1"])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=").split("/")
		else:
			ids.append(arg)
	if ids.is_empty():
		ids = Registry.ids()
	print("game          run 10/24     skill  wait  treats  rise  kinds  vary   mix  look at")
	for i in ids.size():
		if i % int(part[1]) == int(part[0]) - 1:
			_game(t, ids[i])
	DirAccess.remove_absolute(Save.path)
	Sfx.heard = Callable()
	quit()


func _game(t: Kit, id: String) -> void:
	if not "person" in load(Registry.test_path(id)).new():
		return
	var young := _play(t, id, "10")
	var adult := _play(t, id, "24")
	var skill: float = float(adult.score) / maxf(young.score, 1.0)
	var notes: Array[String] = []
	if skill < 1.15:
		notes.append("skill hardly pays")
	if adult.wait > 6.0:
		notes.append("dead time")
	if adult.treats < 4.0:
		notes.append("few rewards")
	if adult.treats > 90.0:
		notes.append("rewards too common to matter")
	if adult.rise < 0.9:
		notes.append("gets quieter")
	if adult.kinds < 4:
		notes.append("little variety")
	if adult.vary < 1.25:
		notes.append("runs come out the same")
	if adult.vary > 8.0:
		notes.append("luck decides")
	if young.time < 20.0:
		notes.append("over too soon for a child")
	if adult.time >= LONGEST and young.time >= LONGEST:
		notes.append("no danger in %d s" % int(LONGEST))
	if adult.mix > 1.0:
		notes.append("sounds crackle together")
	print("%-13s %3.0f / %3.0f s   x%4.1f  %4.1f  %5.0f   %4.1f  %4d   x%3.1f  %4.2f  %s" % [
		id, young.time, adult.time, skill, adult.wait, adult.treats, adult.rise, adult.kinds, adult.vary, adult.mix,
		", ".join(notes) if not notes.is_empty() else "-"])


func _play(t: Kit, id: String, age: String) -> Dictionary:
	var times: Array[float] = []
	var scores: Array[float] = []
	var waits: Array[float] = []
	var rises: Array[float] = []
	var treats := 0
	var seen := {}
	var mix := 0.0
	for number in RUNS:
		DirAccess.remove_absolute(Save.path)
		_events.clear()
		_now = 0.0
		var game := t.open(id, number)
		var bot: RefCounted = load(Registry.test_path(id)).new()
		bot.person = Person.new(age, number)
		var hint: String = game.hud.hint.text
		while _now < LONGEST and not game.hud.is_open():
			bot.step(game)
			_now += Kit.DT
			if game.hud.hint.text != hint:
				hint = game.hud.hint.text
				seen[_digits.sub(hint, "", true)] = true
		var last := 0.0
		var wait := 0.0
		var thirds := [0.5, 0.0, 0.5]
		for event in _events:
			wait = maxf(wait, event[0] - last)
			last = event[0]
			seen[event[1]] = true
			thirds[mini(2, int(event[0] / _now * 3.0))] += 1
			if event[1] in TREATS:
				treats += 1
		times.append(_now)
		waits.append(maxf(wait, _now - last))
		rises.append(thirds[2] / thirds[0])
		scores.append(_score(game, id))
		if number == RUNS / 2:
			mix = _loudest()
		game.free()
	var total: float = times.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)
	for list in [times, scores, waits, rises]:
		list.sort()
	return {
		"time": times[RUNS / 2], "score": scores[RUNS / 2], "wait": waits[RUNS / 2], "rise": rises[RUNS / 2],
		"treats": treats / total * 60.0, "kinds": seen.size(), "mix": mix,
		"vary": scores[RUNS - 2] / maxf(scores[1], 1.0),
	}


func _score(game: Node, id: String) -> float:
	if game.hud.is_open() or not "score" in game and not game.has_method("score"):
		return Save.best(id)
	return game.call("score") if game.has_method("score") else game.get("score")


## Mixes the busiest second of the run the way the app would play it, and
## returns its peak. Eight voices at most, the same cue 0.03 s apart at least.
func _loudest() -> float:
	var busiest := 0.0
	var most := 0
	for event in _events:
		var near := 0
		for other in _events:
			near += int(other[0] >= event[0] and other[0] < event[0] + 1.0)
		if near > most:
			most = near
			busiest = event[0]
	var mixed := PackedFloat32Array()
	mixed.resize(32000 * 2)
	var last := {}
	for event in _events:
		if event[0] < busiest or event[0] > busiest + 1.0 or event[0] - last.get(event[1], -1.0) < Sfx.LEAST_GAP:
			continue
		last[event[1]] = event[0]
		if not _waves.has(event[1]):
			_waves[event[1]] = Listen.samples(event[1])
		var wave: PackedFloat32Array = _waves[event[1]]
		var speed := pow(2.0, Sfx.nearest_note(event[2]) / 12.0)
		var from := int((event[0] - busiest) * 32000.0)
		for i in int(wave.size() / speed):
			if from + i >= mixed.size():
				break
			mixed[from + i] += wave[mini(int(i * speed), wave.size() - 1)]
	var peak := 0.0
	for value in mixed:
		peak = maxf(peak, absf(value))
	return peak * db_to_linear(Sfx.VOLUME)
