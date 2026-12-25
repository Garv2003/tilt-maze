extends SceneTree
## Headless checks for all games, or only the ones named:
##   godot --headless --path godot -s tests/run.gd
##   godot --headless --path godot -s tests/run.gd -- sinkhole stack
##   godot --headless --path godot -s tests/run.gd -- --part=1/4

const Kit := preload("res://tests/kit.gd")
const Registry := preload("res://games/registry.gd")
const Save := preload("res://shared/save.gd")
const Shared := preload("res://tests/shared.gd")

## Phone, tall phone, tablet: the canvas sizes a game can be given.
const VIEWS := [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(960, 1280)]


class Errors extends Logger:
	var count := 0
	var lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		lock.lock()
		count += 1
		if count <= 20:
			print("ERROR %s:%d %s: %s %s" % [file, line, function, code, rationale])
		lock.unlock()


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var errors := Errors.new()
	OS.add_logger(errors)
	var t := Kit.new()
	t.tree = self

	var ids: Array[String] = []
	var all := Registry.ids()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			var part := arg.trim_prefix("--part=").split("/")
			for i in all.size():
				if i % int(part[1]) == int(part[0]) - 1:
					ids.append(all[i])
		else:
			ids.append(arg)
	if ids.is_empty():
		ids = all

	# One file per process, so parts can run side by side.
	Save.path = "user://test_%d.cfg" % OS.get_process_id()
	t.where = "shared"
	Shared.new().run(t)
	for id in ids:
		var began := Time.get_ticks_msec()
		var before := t.failed + errors.count
		t.where = id
		DirAccess.remove_absolute(Save.path)
		await _smoke(t, id)
		root.content_scale_size = VIEWS[0]
		root.size = VIEWS[0]
		load(Registry.test_path(id)).new().run(t)
		await process_frame
		var bad := t.failed + errors.count - before
		print("%s  %s  %.1fs" % ["ok  " if bad == 0 else "FAIL", id, (Time.get_ticks_msec() - began) / 1000.0])
	DirAccess.remove_absolute(Save.path)
	OS.remove_logger(errors)
	var total := t.failed + errors.count
	print("FAILED: %d" % total if total else "ALL PASSED (%d games)" % ids.size())
	quit(1 if total else 0)


## Every game must open on every screen shape, draw, restart, pause and close.
func _smoke(t: Kit, id: String) -> void:
	for view in VIEWS:
		root.content_scale_size = view
		root.size = view
		var game := t.open(id)
		t.check(game.has_signal("exit_requested"), "has exit_requested")
		game.set_process(true)
		for i in 5:
			await process_frame
		var room: Rect2 = game.hud.area()
		t.check(Rect2(Vector2.ZERO, view).encloses(room), "play area is on screen")
		game.hud.pause()
		t.check(paused, "pauses")
		game.hud._close_panel(true)
		t.check(not paused, "resumes")
		for i in 3:
			game.restart()
			await process_frame
		game.free()
