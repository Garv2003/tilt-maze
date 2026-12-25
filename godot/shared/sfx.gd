extends Node
## Plays the cues in assets/sounds, made by tests/make_sounds.gd. Every pitch is
## moved to the nearest note of a five-note scale, so a streak plays a tune.

const Settings := preload("res://shared/settings.gd")
const VOICES := 8
const SCALE := [0, 2, 4, 7, 9]
## Cues heard over and over vary a little, so they do not wear the ear out.
const VARIED := ["tap", "tick", "hit", "whoosh"]
## The same cue this soon again would only make it louder.
const LEAST_GAP := 0.03
## Room for several cues at once; a limiter catches whatever is left over.
const VOLUME := -4.0

## Semitones up or down for the open game's category.
static var key := 0
## Set by tests/fun.gd to be told every cue, sound on or off.
static var heard: Callable

static var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _turn := 0
var _last := {}


func _ready() -> void:
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


## Raise `pitch` along a streak: 1.0, 1.12, 1.26 ... each step climbs the scale.
func play(cue: String, pitch := 1.0) -> void:
	if heard.is_valid():
		heard.call(cue, pitch)
	if not Settings.sound:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last.get(cue, -1.0) < LEAST_GAP:
		return
	_last[cue] = now
	if not _streams.has(cue):
		_streams[cue] = load("res://assets/sounds/%s.wav" % cue)
	var player := _players[_turn]
	_turn = (_turn + 1) % VOICES
	player.stream = _streams[cue]
	player.pitch_scale = pow(2.0, (nearest_note(pitch) + key) / 12.0)
	if cue in VARIED:
		player.pitch_scale *= randf_range(0.985, 1.015)
		player.volume_db = VOLUME + randf_range(-2.0, 0.0)
	else:
		player.volume_db = VOLUME
	player.play()


## Semitones from the base note to the scale note nearest this pitch, at most
## two octaves up and one down.
static func nearest_note(pitch: float) -> int:
	var wanted := clampf(12.0 * log(maxf(pitch, 0.01)) / log(2.0), -12.0, 24.0)
	var best := 0
	for octave in range(-1, 3):
		for step in SCALE:
			var note: int = octave * 12 + step
			if note <= 24 and absf(note - wanted) < absf(best - wanted):
				best = note
	return best
