extends RefCounted
## Twenty places to hide in, drawn in a square from 0 to 100. Each: name, stars,
## and its lines; a line of one point and a number is a filled dot.

const LIST := [
	["bed", 3, [[Vector2(8, 28), Vector2(8, 84)], [Vector2(8, 66), Vector2(92, 66), Vector2(92, 84)], [Vector2(12, 52), Vector2(34, 52), Vector2(34, 64)], [Vector2(36, 50), Vector2(92, 50), Vector2(92, 66)]]],
	["wardrobe", 3, [[Vector2(20, 12), Vector2(80, 12), Vector2(80, 88), Vector2(20, 88), Vector2(20, 12)], [Vector2(50, 12), Vector2(50, 88)], [Vector2(43, 50), 4], [Vector2(57, 50), 4]]],
	["curtain", 3, [[Vector2(8, 14), Vector2(92, 14)], [Vector2(16, 14), Vector2(16, 86), Vector2(44, 86), Vector2(44, 14)], [Vector2(56, 14), Vector2(56, 86), Vector2(84, 86), Vector2(84, 14)], [Vector2(30, 16), Vector2(30, 84)], [Vector2(70, 16), Vector2(70, 84)]]],
	["tent", 3, [[Vector2(50, 14), Vector2(94, 84), Vector2(6, 84), Vector2(50, 14)], [Vector2(50, 40), Vector2(66, 84)], [Vector2(50, 40), Vector2(34, 84)]]],
	["sofa", 2, [[Vector2(20, 52), Vector2(20, 30), Vector2(80, 30), Vector2(80, 52)], [Vector2(8, 46), Vector2(8, 80), Vector2(92, 80), Vector2(92, 46), Vector2(80, 46), Vector2(80, 62), Vector2(20, 62), Vector2(20, 46), Vector2(8, 46)]]],
	["bath", 2, [[Vector2(6, 46), Vector2(94, 46)], [Vector2(12, 46), Vector2(18, 78), Vector2(82, 78), Vector2(88, 46)], [Vector2(18, 46), Vector2(18, 20), Vector2(34, 20), Vector2(34, 28)], [Vector2(26, 80), Vector2(26, 90)], [Vector2(74, 80), Vector2(74, 90)]]],
	["big box", 2, [[Vector2(14, 34), Vector2(86, 34), Vector2(86, 86), Vector2(14, 86), Vector2(14, 34)], [Vector2(14, 34), Vector2(4, 16)], [Vector2(86, 34), Vector2(96, 16)], [Vector2(40, 62), Vector2(60, 62)]]],
	["table", 2, [[Vector2(8, 30), Vector2(92, 30)], [Vector2(18, 30), Vector2(18, 86)], [Vector2(82, 30), Vector2(82, 86)], [Vector2(18, 48), Vector2(82, 48)]]],
	["piano", 2, [[Vector2(14, 14), Vector2(86, 14), Vector2(86, 88)], [Vector2(14, 14), Vector2(14, 88)], [Vector2(6, 48), Vector2(94, 48), Vector2(94, 62), Vector2(6, 62), Vector2(6, 48)], [Vector2(30, 49), Vector2(30, 60)], [Vector2(50, 49), Vector2(50, 60)], [Vector2(70, 49), Vector2(70, 60)]]],
	["toy chest", 2, [[Vector2(10, 48), Vector2(90, 48), Vector2(90, 84), Vector2(10, 84), Vector2(10, 48), Vector2(18, 26), Vector2(82, 26), Vector2(90, 48)], [Vector2(50, 58), 6]]],
	["clock", 2, [[Vector2(28, 10), Vector2(72, 10), Vector2(72, 90), Vector2(28, 90), Vector2(28, 10)], [Vector2(50, 18), Vector2(50, 32), Vector2(60, 32)], [Vector2(28, 46), Vector2(72, 46)], [Vector2(50, 48), Vector2(50, 70)], [Vector2(50, 74), 7]]],
	["stairs", 2, [[Vector2(6, 88), Vector2(6, 70), Vector2(28, 70), Vector2(28, 52), Vector2(50, 52), Vector2(50, 34), Vector2(72, 34), Vector2(72, 16), Vector2(94, 16), Vector2(94, 88), Vector2(6, 88)]]],
	["plant", 1, [[Vector2(30, 62), Vector2(70, 62), Vector2(64, 90), Vector2(36, 90), Vector2(30, 62)], [Vector2(50, 62), Vector2(50, 20)], [Vector2(50, 50), Vector2(26, 30)], [Vector2(50, 50), Vector2(74, 30)], [Vector2(50, 16), 9], [Vector2(24, 27), 9], [Vector2(76, 27), 9]]],
	["fridge", 1, [[Vector2(26, 8), Vector2(74, 8), Vector2(74, 90), Vector2(26, 90), Vector2(26, 8)], [Vector2(26, 38), Vector2(74, 38)], [Vector2(36, 18), Vector2(36, 30)], [Vector2(36, 48), Vector2(36, 66)]]],
	["barrel", 1, [[Vector2(28, 12), Vector2(72, 12), Vector2(82, 50), Vector2(72, 88), Vector2(28, 88), Vector2(18, 50), Vector2(28, 12)], [Vector2(23, 32), Vector2(77, 32)], [Vector2(23, 68), Vector2(77, 68)]]],
	["rug", 1, [[Vector2(16, 40), Vector2(84, 40), Vector2(96, 78), Vector2(4, 78), Vector2(16, 40)], [Vector2(28, 52), Vector2(72, 52), Vector2(78, 66), Vector2(22, 66), Vector2(28, 52)]]],
	["bookcase", 1, [[Vector2(16, 10), Vector2(84, 10), Vector2(84, 90), Vector2(16, 90), Vector2(16, 10)], [Vector2(16, 37), Vector2(84, 37)], [Vector2(16, 63), Vector2(84, 63)], [Vector2(30, 18), Vector2(30, 34)], [Vector2(42, 18), Vector2(42, 34)], [Vector2(68, 44), Vector2(68, 60)], [Vector2(32, 71), Vector2(32, 86)]]],
	["washing machine", 1, [[Vector2(18, 10), Vector2(82, 10), Vector2(82, 90), Vector2(18, 90), Vector2(18, 10)], [Vector2(18, 28), Vector2(82, 28)], [Vector2(50, 42), Vector2(67, 50), Vector2(70, 62), Vector2(60, 76), Vector2(40, 76), Vector2(30, 62), Vector2(33, 50), Vector2(50, 42)], [Vector2(70, 19), 4]]],
	["door", 1, [[Vector2(26, 90), Vector2(26, 8), Vector2(74, 8), Vector2(74, 90)], [Vector2(12, 90), Vector2(88, 90)], [Vector2(64, 52), 5]]],
	["basket", 1, [[Vector2(10, 46), Vector2(90, 46), Vector2(80, 86), Vector2(20, 86), Vector2(10, 46)], [Vector2(22, 46), Vector2(34, 18), Vector2(66, 18), Vector2(78, 46)], [Vector2(16, 64), Vector2(84, 64)]]],
]


static func draw(canvas: CanvasItem, which: int, box: Rect2, ink: Color, thick := 5.0) -> void:
	var scale := box.size.x / 100.0
	for line: Array in LIST[which][2]:
		if line[1] is Vector2:
			canvas.draw_polyline(PackedVector2Array(line.map(func(at: Vector2) -> Vector2: return box.position + at * scale)), ink, thick)
		else:
			canvas.draw_circle(box.position + line[0] * scale, line[1] * scale, ink)
