extends RefCounted
## Every game in the app, in menu order. A game lives in games/<id>/<id>.gd and
## has its checks and bot in games/<id>/test.gd.
##
## Fields: id, title, category, and how the saved best reads on the menu.

const LIST := [
	["maze", "TILT MAZE", "TILT", "LEVEL %d"],
	["sinkhole", "SINKHOLE", "TILT", "BEST %d"],
	["downdraft", "DOWNDRAFT", "TILT", "BEST %d"],
	["stack", "BLOCK DROP", "ONE TAP", "BEST %d"],
	["overunder", "OVERUNDER", "ONE TAP", "BEST %d"],
	["all_white", "ALL WHITE", "LOGIC", "BOARD %d"],
]


static func script_path(id: String) -> String:
	return "res://games/%s/%s.gd" % [id, id]


static func test_path(id: String) -> String:
	return "res://games/%s/test.gd" % id


static func thumb_path(id: String) -> String:
	return "res://games/%s/thumb.png" % id


static func ids() -> Array[String]:
	var found: Array[String] = []
	for entry in LIST:
		found.append(entry[0])
	return found
