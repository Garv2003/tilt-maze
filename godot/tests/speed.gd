extends SceneTree
## Measures what each game costs per frame while its bot plays. Needs a window:
##   godot --path godot -s tests/speed.gd -- [ids]
##
##   draw   milliseconds to refresh and redraw the game, middle and slowest 1 %
##   send   milliseconds the renderer needs to hand the frame to the graphics chip
##   calls  draw calls, and thousands of triangles
##
## A cheap phone is roughly 8 times slower than a PC, and 60 frames a second
## leaves 16 ms, so more than 1 ms of drawing is worth a look. The bots move all
## the time, so games that wait for the player cost far less than shown here.

const Kit := preload("res://tests/kit.gd")
const Registry := preload("res://games/registry.gd")
const Save := preload("res://shared/save.gd")
const FRAMES := 400
const SLOW := 1.0
const MANY_CALLS := 250

var _before_draw := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	Save.path = "user://speed_%d.cfg" % OS.get_process_id()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	RenderingServer.frame_pre_draw.connect(func() -> void: _before_draw = Time.get_ticks_usec())
	var t := Kit.new()
	t.tree = self
	var ids: Array = OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = Registry.ids()
	print("game           draw middle / worst     send   calls  triangles")
	for id in ids:
		await _game(t, id)
	DirAccess.remove_absolute(Save.path)
	quit()


func _game(t: Kit, id: String) -> void:
	var game := t.open(id)
	var bot: RefCounted = load(Registry.test_path(id)).new()
	var draws: Array[float] = []
	var sends: Array[float] = []
	var calls := 0
	var triangles := 0
	for frame in FRAMES:
		await process_frame
		if game.hud.is_open():
			game.hud._close_panel(true)
			game.restart()
		bot.step(game)
		var start := Time.get_ticks_usec()
		game.refresh()
		await RenderingServer.frame_post_draw
		if frame < 20:
			continue  # shaders and glyphs load once
		draws.append((_before_draw - start) / 1000.0)
		sends.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		calls = maxi(calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		triangles = maxi(triangles, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	draws.sort()
	sends.sort()
	var middle := draws[draws.size() / 2]
	var send := sends[sends.size() / 2]
	var notes := "  SLOW" if middle > SLOW else ""
	notes += "  MANY CALLS" if calls > MANY_CALLS else ""
	print("%-14s %6.2f / %5.2f ms   %5.2f ms   %4d   %5.1fk%s" % [
		id, middle, draws[draws.size() * 99 / 100], send, calls, triangles / 1000.0, notes])
	game.free()
