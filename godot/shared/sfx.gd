extends Node
## Short sounds made in code, so the app ships no audio files for them.

const Settings := preload("res://shared/settings.gd")
const RATE := 22050
const VOICES := 6

## name: [start Hz, end Hz, seconds, noise 0..1, loudness]
const CUES := {
	"tap": [520.0, 480.0, 0.05, 0.0, 0.35],
	"tick": [900.0, 900.0, 0.025, 0.0, 0.22],
	"good": [620.0, 880.0, 0.11, 0.0, 0.4],
	"great": [700.0, 1400.0, 0.2, 0.0, 0.45],
	"hit": [190.0, 90.0, 0.09, 0.45, 0.5],
	"bad": [300.0, 110.0, 0.3, 0.12, 0.5],
	"win": [520.0, 1560.0, 0.45, 0.0, 0.45],
	"whoosh": [500.0, 200.0, 0.14, 0.9, 0.22],
}

static var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _turn := 0


func _ready() -> void:
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


## Raise `pitch` along a streak: 1.0, 1.06, 1.12 ... climbs in small steps.
func play(cue: String, pitch := 1.0) -> void:
	if not Settings.sound:
		return
	var player := _players[_turn]
	_turn = (_turn + 1) % VOICES
	player.stream = _stream(cue)
	player.pitch_scale = clampf(pitch, 0.5, 3.0)
	player.play()


static func _stream(cue: String) -> AudioStreamWAV:
	if _streams.has(cue):
		return _streams[cue]
	var spec: Array = CUES[cue]
	var count := int(spec[2] * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(spec[0], spec[1], t) / RATE
		var tone := sin(phase) + 0.3 * sin(phase * 2.0)
		var value := lerpf(tone, noise.randf_range(-1, 1), spec[3])
		var fade := minf(1.0, i / 60.0) * (1.0 - t) * (1.0 - t)
		data.encode_s16(i * 2, int(clampf(value * fade * spec[4], -1, 1) * 32000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	_streams[cue] = stream
	return stream
