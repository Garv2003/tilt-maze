extends SceneTree
## Makes the sound files in assets/sounds. Only needed after changing a cue:
##   godot --headless --path godot -s tests/make_sounds.gd
##
## Every cue is built from struck wood, small bells, soft thuds and air. Notes
## are semitones above middle C and stay on one five-note scale, so any two
## cues played together still sound right.

const RATE := 32000

## cue: [[instrument, start seconds, semitone, seconds, loudness], ...]
const CUES := {
	"tap": [["wood", 0.0, 12, 0.16, 0.55]],
	"tick": [["wood", 0.0, 24, 0.07, 0.3]],
	"good": [["wood", 0.0, 12, 0.3, 0.6], ["bell", 0.0, 24, 0.4, 0.16]],
	"great": [["wood", 0.0, 12, 0.3, 0.5], ["wood", 0.06, 16, 0.3, 0.5], ["wood", 0.12, 19, 0.4, 0.5], ["bell", 0.12, 31, 0.6, 0.2]],
	"hit": [["thud", 0.0, -12, 0.2, 0.7], ["wood", 0.0, 9, 0.14, 0.5], ["wood", 0.012, 7, 0.12, 0.3]],
	"bad": [["thud", 0.0, -14, 0.35, 0.45], ["wood", 0.0, 16, 0.35, 0.45], ["wood", 0.13, 12, 0.35, 0.45], ["wood", 0.27, 7, 0.6, 0.55]],
	"win": [["wood", 0.0, 12, 0.4, 0.45], ["wood", 0.09, 16, 0.4, 0.45], ["wood", 0.18, 19, 0.4, 0.45], ["bell", 0.27, 24, 1.1, 0.42], ["bell", 0.27, 28, 1.1, 0.25]],
	"whoosh": [["air", 0.0, 0, 0.22, 0.5]],
	"open": [["wood", 0.0, 7, 0.2, 0.45], ["wood", 0.07, 12, 0.3, 0.5]],
	"back": [["wood", 0.0, 12, 0.2, 0.4], ["wood", 0.07, 7, 0.3, 0.45]],
}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/sounds"))
	for cue in CUES:
		var length := 0.0
		for note in CUES[cue]:
			length = maxf(length, note[1] + note[3])
		var mix := PackedFloat32Array()
		mix.resize(int((length + 0.12) * RATE))
		for note in CUES[cue]:
			_add(mix, note[0], int(note[1] * RATE), 261.63 * pow(2.0, note[2] / 12.0), note[3], note[4])
		_write(cue, _room(mix))
	quit()


func _add(mix: PackedFloat32Array, kind: String, from: int, hertz: float, seconds: float, loud: float) -> void:
	var noise := RandomNumberGenerator.new()
	noise.seed = 11
	var smooth := 0.0
	var phase := 0.0
	var count := int(seconds * RATE)
	for i in count:
		var t := float(i) / RATE
		var left := 1.0 - float(i) / count
		var value := 0.0
		match kind:
			"wood":
				# A marimba bar: a warm base with a short bright knock on top.
				value = sin(TAU * hertz * t) * exp(-t * 11.0)
				value += 0.28 * sin(TAU * hertz * 3.93 * t) * exp(-t * 38.0)
				value += 0.10 * sin(TAU * hertz * 9.2 * t) * exp(-t * 90.0)
			"bell":
				value = sin(TAU * hertz * t) * exp(-t * 4.5)
				value += 0.35 * sin(TAU * hertz * 2.76 * t) * exp(-t * 9.0)
			"thud":
				phase += TAU * hertz * (0.55 + 0.9 * exp(-t * 30.0)) / RATE
				smooth += (noise.randf_range(-1, 1) - smooth) * 0.12
				value = sin(phase) * exp(-t * 14.0) + smooth * exp(-t * 45.0)
			"air":
				var bend := sin(PI * float(i) / count)
				smooth += (noise.randf_range(-1, 1) - smooth) * (0.05 + 0.25 * bend)
				value = smooth * bend * bend
		# Two milliseconds in and a soft tail, so nothing clicks.
		mix[from + i] += value * loud * minf(1.0, i / 64.0) * minf(1.0, left * 8.0)


## Three quiet echoes, close together, like a small wooden box.
func _room(dry: PackedFloat32Array) -> PackedFloat32Array:
	var wet := dry.duplicate()
	for echo in [[0.019, 0.16], [0.037, 0.11], [0.061, 0.07]]:
		var late := int(echo[0] * RATE)
		for i in range(late, dry.size()):
			wet[i] += dry[i - late] * echo[1]
	return wet


func _write(cue: String, mix: PackedFloat32Array) -> void:
	var data := PackedByteArray()
	data.resize(mix.size() * 2)
	var peak := 0.0
	var power := 0.0
	for i in mix.size():
		var fade := minf(1.0, (mix.size() - i) / 400.0)
		var value := tanh(mix[i] * fade)
		peak = maxf(peak, absf(value))
		power += value * value
		data.encode_s16(i * 2, int(value * 32000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	stream.save_to_wav("res://assets/sounds/%s.wav" % cue)
	print("%-7s %.2fs  peak %.2f  average %.3f" % [cue, float(mix.size()) / RATE, peak, sqrt(power / mix.size())])
