extends RefCounted
## Player choices, kept on the device. Read the static values anywhere.

const PATH := "user://settings.cfg"

static var sound := true
static var vibration := true
static var effects := true  # screen shake and particles
static var use_tilt := true
static var show_fps := false
static var last_game := ""
static var _loaded := false


static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	file.load(PATH)
	sound = file.get_value("settings", "sound", sound)
	vibration = file.get_value("settings", "vibration", vibration)
	# People who asked their device for less motion get it here too.
	effects = file.get_value("settings", "effects", DisplayServer.accessibility_should_reduce_animation() != 1)
	use_tilt = file.get_value("settings", "use_tilt", use_tilt)
	show_fps = file.get_value("settings", "show_fps", show_fps)
	last_game = file.get_value("settings", "last_game", last_game)


static func store() -> void:
	var file := ConfigFile.new()
	file.set_value("settings", "sound", sound)
	file.set_value("settings", "vibration", vibration)
	file.set_value("settings", "effects", effects)
	file.set_value("settings", "use_tilt", use_tilt)
	file.set_value("settings", "show_fps", show_fps)
	file.set_value("settings", "last_game", last_game)
	file.save(PATH)
