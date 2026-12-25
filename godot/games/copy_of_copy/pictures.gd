extends RefCounted
## Odd little pictures made of lines on a sheet 600 wide: one of ten things with
## one of nine extras, such as a fish with a top hat.

const THINGS := ["fish", "snail", "cat", "house", "snowman", "robot", "whale", "cactus", "teapot", "ghost"]
const EXTRAS := ["a top hat", "a balloon", "wheels", "an umbrella", "a flag", "a rain cloud", "a crown", "a moustache", "a candle"]

var strokes: Array[PackedVector2Array] = []
var name := ""


func _init(number: int) -> void:
	var thing: String = THINGS[number % THINGS.size()]
	var extra: String = EXTRAS[number / THINGS.size() % EXTRAS.size()]
	name = "%s with %s" % [thing.capitalize(), extra]
	# Where a hat sits, where a hand holds on, the ground and the nose.
	var spots: Array = call("_" + thing)
	_extra(EXTRAS.find(extra), spots[0], spots[1], spots[2], spots[3])


static func count() -> int:
	return THINGS.size() * EXTRAS.size()


func _oval(at: Vector2, wide: float, high: float, from := 0.0, to := 360.0) -> void:
	var line := PackedVector2Array()
	var steps := maxi(4, int(absf(to - from) / 12.0))
	for i in steps + 1:
		var angle := deg_to_rad(lerpf(from, to, float(i) / steps))
		line.append(at + Vector2(cos(angle) * wide, sin(angle) * high))
	strokes.append(line)


func _line(numbers: Array) -> void:
	var line := PackedVector2Array()
	for i in numbers.size() / 2:
		var at := Vector2(numbers[i * 2], numbers[i * 2 + 1])
		if not line.is_empty():
			# Even spacing, so a replay runs at one speed.
			var steps := maxi(1, int(line[-1].distance_to(at) / 16.0))
			var from := line[-1]
			for step in steps:
				line.append(from.lerp(at, float(step + 1) / steps))
		else:
			line.append(at)
	strokes.append(line)


func _eye(x: float, y: float) -> void:
	_oval(Vector2(x, y), 5, 5)


func _fish() -> Array:
	_oval(Vector2(280, 340), 150, 90)
	_line([425, 340, 510, 270, 510, 410, 425, 340])
	_eye(200, 315)
	_oval(Vector2(290, 345), 40, 40, -70, 70)
	return [Vector2(260, 250), Vector2(330, 260), 432.0, Vector2(155, 355)]


func _snail() -> Array:
	_oval(Vector2(340, 330), 110, 105)
	_oval(Vector2(340, 330), 62, 60, 0, 300)
	_line([460, 440, 150, 440, 120, 390, 130, 290, 180, 290, 200, 380, 240, 400])
	_line([140, 290, 115, 235])
	_line([170, 290, 185, 235])
	_eye(150, 325)
	return [Vector2(340, 225), Vector2(400, 240), 442.0, Vector2(140, 355)]


func _cat() -> Array:
	_oval(Vector2(300, 250), 95, 80)
	_line([225, 200, 215, 125, 270, 175])
	_line([330, 175, 385, 125, 375, 200])
	_oval(Vector2(300, 400), 85, 85, -55, 235)
	_oval(Vector2(430, 400), 60, 60, 100, -90)
	_eye(265, 240)
	_eye(335, 240)
	_line([285, 275, 315, 275, 300, 290, 285, 275])
	return [Vector2(300, 170), Vector2(380, 370), 485.0, Vector2(300, 295)]


func _house() -> Array:
	_line([180, 290, 180, 470, 420, 470, 420, 290])
	_line([150, 300, 300, 180, 450, 300, 150, 300])
	_line([270, 470, 270, 380, 330, 380, 330, 470])
	_line([205, 325, 250, 325, 250, 365, 205, 365, 205, 325])
	_line([350, 325, 395, 325, 395, 365, 350, 365, 350, 325])
	return [Vector2(300, 182), Vector2(425, 330), 472.0, Vector2(300, 345)]


func _snowman() -> Array:
	_oval(Vector2(300, 240), 62, 62)
	_oval(Vector2(300, 392), 92, 92)
	_eye(280, 225)
	_eye(320, 225)
	_line([300, 242, 350, 255, 300, 258])
	_line([215, 360, 130, 310])
	_line([385, 360, 465, 310])
	_eye(300, 360)
	_eye(300, 400)
	return [Vector2(300, 180), Vector2(462, 312), 485.0, Vector2(300, 270)]


func _robot() -> Array:
	_line([235, 180, 365, 180, 365, 280, 235, 280, 235, 180])
	_line([205, 300, 395, 300, 395, 430, 205, 430, 205, 300])
	_oval(Vector2(270, 220), 15, 15)
	_oval(Vector2(330, 220), 15, 15)
	_line([205, 330, 140, 380, 140, 410])
	_line([395, 330, 460, 290])
	_line([245, 430, 245, 480, 220, 480])
	_line([355, 430, 355, 480, 380, 480])
	_line([265, 255, 335, 255])
	return [Vector2(300, 182), Vector2(460, 292), 482.0, Vector2(300, 250)]


func _whale() -> Array:
	_oval(Vector2(270, 360), 170, 100, 180, 360)
	_line([100, 360, 130, 430, 230, 455, 360, 440, 440, 360, 490, 290, 450, 260, 500, 262, 540, 230, 530, 290, 490, 290])
	_eye(170, 360)
	_line([105, 385, 170, 405, 220, 395])
	return [Vector2(250, 262), Vector2(350, 280), 457.0, Vector2(150, 385)]


func _cactus() -> Array:
	_line([255, 470, 255, 220, 270, 185, 300, 172, 330, 185, 345, 220, 345, 470])
	_line([255, 370, 170, 370, 170, 280])
	_line([345, 330, 430, 330, 430, 240])
	_line([210, 470, 390, 470])
	_eye(285, 250)
	_eye(320, 250)
	_oval(Vector2(302, 275), 20, 14, 10, 170)
	return [Vector2(300, 174), Vector2(430, 245), 472.0, Vector2(302, 272)]


func _teapot() -> Array:
	_oval(Vector2(300, 360), 120, 95)
	_oval(Vector2(300, 268), 60, 18)
	_line([185, 350, 120, 300, 100, 250])
	_line([190, 400, 130, 350])
	_oval(Vector2(430, 350), 45, 55, -120, 120)
	_eye(300, 243)
	return [Vector2(300, 236), Vector2(445, 300), 457.0, Vector2(300, 360)]


func _ghost() -> Array:
	_oval(Vector2(300, 270), 100, 100, 180, 360)
	_line([200, 270, 200, 460, 235, 430, 267, 465, 300, 430, 333, 465, 365, 430, 400, 460, 400, 270])
	_oval(Vector2(265, 270), 14, 20)
	_oval(Vector2(335, 270), 14, 20)
	_oval(Vector2(300, 325), 16, 22)
	return [Vector2(300, 172), Vector2(400, 330), 468.0, Vector2(300, 300)]


func _extra(which: int, hat: Vector2, hand: Vector2, ground: float, nose: Vector2) -> void:
	match which:
		0:
			_line([hat.x - 75, hat.y, hat.x + 75, hat.y])
			_line([hat.x - 45, hat.y, hat.x - 45, hat.y - 80, hat.x + 45, hat.y - 80, hat.x + 45, hat.y])
		1:
			_line([hand.x, hand.y, hand.x + 30, hand.y - 90, hand.x + 20, hand.y - 130])
			_oval(Vector2(hand.x + 20, hand.y - 180), 42, 50)
		2:
			for side in [-1.0, 1.0]:
				_oval(Vector2(300 + side * 85, ground + 40), 38, 38)
				_eye(300 + side * 85, ground + 40)
		3:
			_line([hand.x, hand.y, hand.x, hand.y - 170])
			_oval(Vector2(hand.x, hand.y - 130), 105, 70, 180, 360)
			_line([hand.x - 105, hand.y - 130, hand.x + 105, hand.y - 130])
		4:
			_line([hand.x, hand.y, hand.x, hand.y - 150, hand.x + 95, hand.y - 115, hand.x, hand.y - 80])
		5:
			var at := Vector2(hat.x, hat.y - 105)
			_oval(at + Vector2(-50, 0), 42, 32, 90, 290)
			_oval(at + Vector2(0, -22), 42, 34, 190, 350)
			_oval(at + Vector2(50, 0), 42, 32, -110, 90)
			_line([at.x - 50, at.y + 32, at.x + 50, at.y + 32])
			for i in 3:
				_line([at.x - 45 + i * 45, at.y + 48, at.x - 55 + i * 45, at.y + 80])
		6:
			_line([hat.x - 55, hat.y, hat.x - 65, hat.y - 70, hat.x - 28, hat.y - 35, hat.x, hat.y - 80,
				hat.x + 28, hat.y - 35, hat.x + 65, hat.y - 70, hat.x + 55, hat.y, hat.x - 55, hat.y])
		7:
			for side in [-1.0, 1.0]:
				_oval(nose + Vector2(side * 38, -4), 38, 20, 90 - side * 90, 90 + side * 90)
				_line([nose.x + side * 76, nose.y - 4, nose.x + side * 92, nose.y - 24])
		8:
			_line([hat.x - 16, hat.y, hat.x - 16, hat.y - 75, hat.x + 16, hat.y - 75, hat.x + 16, hat.y])
			_line([hat.x, hat.y - 78, hat.x - 14, hat.y - 105, hat.x, hat.y - 135, hat.x + 14, hat.y - 105, hat.x, hat.y - 78])
