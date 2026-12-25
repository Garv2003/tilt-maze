extends Node
## Keeps the app smooth on slow phones and cool on fast ones. Starts at full
## quality, steps down when the frame rate stays low, and remembers the step.

const PATH := "user://quality.cfg"
## Share of full resolution used for 3D, per tier. 2D always stays sharp.
const SCALE := [0.6, 0.8, 1.0]
const WINDOW := 2.0  # seconds measured at a time
const SETTLE := 1.0  # ignored after opening a game or coming back to the app
const MENU_FPS := 60

var tier := 2

var _time := 0.0
var _frames := 0
var _slow := 0
var _playing := false


func _ready() -> void:
	var file := ConfigFile.new()
	file.load(PATH)
	tier = clampi(file.get_value("quality", "tier", 2), 0, 2)
	_apply()
	set_playing(false)


## The menu only draws when something changes; games run at a steady rate that
## divides the screen's, so 120 Hz screens show 60 even frames. In a `calm` game,
## one that waits for the player, a still picture is not drawn again either.
func set_playing(on: bool, calm := false) -> void:
	_playing = on
	OS.low_processor_usage_mode = calm or not on
	# The usual rest after each picture is 7 ms, nearly half of one at 60 a second.
	OS.low_processor_usage_mode_sleep_usec = 1500 if on else 6900
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_keep_on(on)
	var rate := DisplayServer.screen_get_refresh_rate()
	if rate <= 0.0:
		rate = 60.0
	Engine.max_fps = roundi(rate / maxf(1.0, floorf(rate / 60.0))) if on else MENU_FPS
	_settle()


func _settle() -> void:
	_time = -SETTLE
	_frames = 0
	_slow = 0


func _apply() -> void:
	var root := get_tree().root
	root.scaling_3d_scale = SCALE[tier]
	root.msaa_3d = Viewport.MSAA_2X if tier == 2 else Viewport.MSAA_DISABLED


func _process(delta: float) -> void:
	if not _playing:
		return
	_time += delta
	if _time < 0.0:
		return
	_frames += 1
	if _time < WINDOW:
		return
	var wanted := minf(60.0, Engine.max_fps)
	_slow = _slow + 1 if _frames / _time < wanted * 0.85 else 0
	_time = 0.0
	_frames = 0
	if _slow >= 2 and tier > 0:
		tier -= 1
		_slow = 0
		_apply()
		var file := ConfigFile.new()
		file.set_value("quality", "tier", tier)
		file.save(PATH)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_UNPAUSED]:
		_settle()
