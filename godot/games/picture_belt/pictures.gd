extends RefCounted
## Our own small pictures, ten by ten. Letters are parts of a picture; which
## sign each part gets changes from level to level. A dot is an empty place,
## or the background on later levels. Fewer parts come first.

const LIST := [
	# Mushroom
	"...aaaa... ..aabbaa.. .aaabbaaa. .baaaaaab. aaaabbaaaa aaaabbaaaa ...cccc... ...cccc... ...cccc... ..cccccc..",
	# House
	"....aa.... ...aaaa... ..aaaaaa.. .aaaaaaaa. aaaaaaaaaa .bbbbbbbb. .bccbbccb. .bccbbccb. .bbbccbbb. .bbbccbbb.",
	# Fish
	".......... ...aaaa... b.aaaaaaa. bbaaaaacaa bbbaaaaaaa bbbaaaaaaa bbaaaaaaa. b.aabbaa.. ....bb.... ..........",
	# Heart
	".bbb..bbb. bbabbbbbbb babbbbbbbb babbbbbbbb bbbbbbbbbc .bbbbbbbc. ..bbbbbc.. ...bbbc... ....bc.... ..........",
	# Cup
	".c..c..... ..c..c.... .c..c..... aaaaaaaa.. abbbbbbaaa abbbbbba.a aaaaaaaa.a aaaaaaaaaa .aaaaaa... ccccccccc.",
	# Cat
	"a........a aa......aa aaaaaaaaaa aaaaaaaaaa abcaaaabca abcaaaabca aaaabbaaaa aacaaaacaa aaaccccaaa .aaaaaaaa.",
	# Boat
	"....ab.... ....abb... ....abbb.. ....abbbb. ....abbbbb ....a..... cccccccccc .cccccccc. ..cccccc.. dddddddddd",
	# Tree
	"...bbbb... ..bbbbbb.. .bbdbbbbb. bbbbbbdbbb bbbbbbbbbb .bdbbbbdb. ..bbbbbb.. ....cc.... ....cc.... aaaaaaaaaa",
	# Ice cream
	"...aaaa... ..aadaaa.. .aaaaadaa. .bbbbbbbb. .bbbdbbbb. ..cccccc.. ..cccccc.. ...cccc... ...cccc... ....cc....",
	# Rocket
	"....aa.... ...aaaa... ...bbbb... ...bccb... ...bccb... ...bbbb... ..abbbba.. .aabbbbaa. .a.dddd.a. ....dd....",
	# Flower
	"...aaa.... ..aaaaa... .aabbbaa.. .aabbbaa.. .aabbbaa.. ..aaaaa... ...aca.... cc..c..cc. .cccccc... dddddddddd",
	# Robot
	"....dd.... .aaaaaaaa. .abbaabba. .abbaabba. .aaaaaaaa. .aaccccaa. ...aaaa... dbbbbbbbbd dbbccccbbd ..aa..aa..",
	# Duck
	"...bbb.... ..bbcbb... ddbbbbb... ddbbbbb... ...bbb...b .bbbbbbbbb bbbaaabbbb bbbbaaabb. .bbbbbbb.. cccccccccc",
	# Crown
	"b...bb...b a...aa...a aa.aaaa.aa aaaaaaaaaa aacaaaacaa accaddacca aacaddacaa aaaaaaaaaa bbbbbbbbbb bbbbbbbbbb",
	# Butterfly
	"aa..cc..aa abb.cc.bba abbbccbbba abdbccbdba .abbccbba. ..aaccaa.. .abbccbba. abdbccbdba abbbccbbba aaa.cc.aaa",
	# Snail
	"...bbbb.a. ..bbccbbaa .bbcddcbba .bcdbbdcba .bcdbddcba .bbcdccbba ..bbbbbbaa aaaaaaaaaa aaaaaaaaaa eeeeeeeeee",
	# Owl
	"a........a aaaaaaaaaa abbbaabbba abcbaabcba abbbddbbba aaaaddaaaa abababbaba aababababa .aaaaaaaa. eeeeeeeeee",
	# Night
	"eeeeeeeeee eeeaaeebee eeaaeeeeee eeaaeeeeee eeeaaaebee eeeeeeeeee ccceeeeccc dcdccccdcd ccccddcccc cccccccccc",
	# Cake
	"..e..e..e. ..a..a..a. .cccccccc. .cbcbbcbc. .bbbbbbbb. dddddddddd daddaaddad dddddddddd bbbbbbbbbb .eeeeeeee.",
	# Train
	".dd....... .dd..aaaaa .bb..aeeea bbbbbaeeea bbbbbaaaaa bbbbbaaaaa bbbbbaaaaa cccccccccc .fcf..fcf. .fff..fff.",
]
const SIDE := 10


## {cells: part number or -1, parts: how many}
static func get_picture(which: int) -> Dictionary:
	var text: String = LIST[which].replace(" ", "")
	var cells := PackedInt32Array()
	var parts := 0
	for letter in text:
		var part := "abcdef".find(letter)
		cells.append(part)
		parts = maxi(parts, part + 1)
	return {"cells": cells, "parts": parts}
