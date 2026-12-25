extends SceneTree
## Measures the sound files, since a computer cannot say whether they are nice:
##   godot --headless --path godot -s tests/listen.gd -- [--picture=C:/dir/sounds.png]
## Checks loudness, clicks, sharpness and whether each cue is in tune, and can
## draw every cue as a picture: time to the right, pitch upward.

const Sfx := preload("res://shared/sfx.gd")
const SIZE := 1024
const HOP := 256
const CUES := ["tap", "tick", "good", "great", "hit", "bad", "win", "whoosh", "open", "back"]
const NOISY := ["hit", "whoosh", "bad"]  # thuds and air have no clear note

var _problems := 0


func _init() -> void:
	var picture := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--picture="):
			picture = arg.trim_prefix("--picture=")
	var strips: Array[Image] = []
	print("cue      length  loud   phone  peak  sharp  start  note")
	for cue in CUES:
		strips.append(_cue(cue))
	if picture != "":
		_save(strips, picture)
	print("SOUNDS OK" if _problems == 0 else "%d PROBLEMS" % _problems)
	quit(mini(_problems, 1))


static func samples(cue: String) -> PackedFloat32Array:
	var stream := AudioStreamWAV.load_from_file(ProjectSettings.globalize_path("res://assets/sounds/%s.wav" % cue))
	var found := PackedFloat32Array()
	found.resize(stream.data.size() / 2)
	for i in found.size():
		found[i] = stream.data.decode_s16(i * 2) / 32768.0
	return found


func _cue(cue: String) -> Image:
	var wave := samples(cue)
	var peak := 0.0
	var loud := 0.0
	for from in range(0, wave.size(), 1600):  # the loudest 50 ms, as ears judge it
		var power := 0.0
		for i in range(from, mini(from + 1600, wave.size())):
			peak = maxf(peak, absf(wave[i]))
			power += wave[i] * wave[i]
		loud = maxf(loud, sqrt(power / 1600.0))
	var bins := PackedFloat32Array()
	bins.resize(SIZE / 2)
	var columns := []
	for from in range(0, maxi(1, wave.size() - SIZE), HOP):
		var column := spectrum(wave, from)
		columns.append(column)
		for i in column.size():
			bins[i] += column[i] * column[i]
	var all := 0.0
	var sharp := 0.0
	var high := 0.0  # what is left on a small speaker, roughly above 350 Hz
	var top := 1
	for i in range(1, bins.size()):
		all += bins[i]
		if i * 32000.0 / SIZE > 350.0:
			high += bins[i]
		if i * 32000.0 / SIZE > 2500.0:
			sharp += bins[i]
		if bins[i] > bins[top]:
			top = i
	var share := sharp / maxf(all, 0.000001)
	# The highest point between bins gives the note.
	var spread := bins[top - 1] + bins[top] + bins[top + 1]
	var hertz := (bins[top - 1] * (top - 1) + bins[top] * top + bins[top + 1] * (top + 1)) / spread * 32000.0 / SIZE
	var note := 12.0 * log(hertz / 261.63) / log(2.0)
	var jump := absf(wave[0])
	var phone := loud * sqrt(high / maxf(all, 0.000001))
	print("%-7s %5.2fs  %.3f  %.3f  %.2f  %4.0f%%  %.3f  %+.1f" % [cue, wave.size() / 32000.0, loud, phone, peak, share * 100.0, jump, note])
	_check(peak < 0.98, cue + " is cut off at the top")
	_check(loud > 0.04, cue + " is too quiet to hear on a phone")
	_check(loud < 0.5, cue + " is too loud beside the others")
	_check(share < 0.35, cue + " is sharp and may tire the ear")
	_check(jump < 0.02 and absf(wave[-1]) < 0.02, cue + " starts or ends with a click")
	_check(phone > 0.08, cue + " is too low for a phone speaker")
	if cue not in NOISY:
		_check(roundi(note) % 12 in Sfx.SCALE and absf(note - roundf(note)) < 0.6, cue + " is out of tune with the rest")
	return _draw(columns)


func _check(fine: bool, problem: String) -> void:
	if not fine:
		_problems += 1
		print("  PROBLEM: ", problem)


## How strong each pitch is in one short window (radix-2 Fourier transform).
static func spectrum(wave: PackedFloat32Array, from: int) -> PackedFloat32Array:
	var real := PackedFloat32Array()
	var imag := PackedFloat32Array()
	real.resize(SIZE)
	imag.resize(SIZE)
	var bits := 10
	for i in SIZE:
		var turned := 0
		for bit in bits:
			turned |= (i >> bit & 1) << (bits - 1 - bit)
		var at := from + i
		real[turned] = (wave[at] if at < wave.size() else 0.0) * (0.5 - 0.5 * cos(TAU * i / SIZE))
	var span := 2
	while span <= SIZE:
		var half := span / 2
		for k in half:
			var c := cos(-TAU * k / span)
			var s := sin(-TAU * k / span)
			for i in range(k, SIZE, span):
				var j := i + half
				var re := real[j] * c - imag[j] * s
				var im := real[j] * s + imag[j] * c
				real[j] = real[i] - re
				imag[j] = imag[i] - im
				real[i] += re
				imag[i] += im
		span *= 2
	var found := PackedFloat32Array()
	found.resize(SIZE / 2)
	for i in found.size():
		found[i] = sqrt(real[i] * real[i] + imag[i] * imag[i]) / SIZE
	return found


func _draw(columns: Array) -> Image:
	var image := Image.create(maxi(1, columns.size() * 2), 160, false, Image.FORMAT_RGB8)
	for x in columns.size():
		for y in 160:
			var hertz := 100.0 * pow(80.0, y / 160.0)  # 100 Hz to 8 kHz
			var value: float = columns[x][clampi(int(hertz * SIZE / 32000.0), 0, SIZE / 2 - 1)]
			var shade := clampf((20.0 * log(maxf(value, 0.00001)) / log(10.0) + 75.0) / 65.0, 0.0, 1.0)
			image.fill_rect(Rect2i(x * 2, 159 - y, 2, 1), Color(shade, shade, shade))
	return image


func _save(strips: Array[Image], path: String) -> void:
	var sheet := Image.create(1000, 5 * 170, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.1, 0.1, 0.35))
	for i in strips.size():
		var strip := strips[i]
		sheet.blit_rect(strip, Rect2i(0, 0, mini(490, strip.get_width()), 160), Vector2i(i % 2 * 500, i / 2 * 170))
	sheet.save_png(path)
