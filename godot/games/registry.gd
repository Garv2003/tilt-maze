extends RefCounted
## Every game in the app, in menu order. A game lives in games/<id>/<id>.gd and
## has its checks and bot in games/<id>/test.gd.

## Category: [colour of its tray and highlights, key its sounds play in].
## Each colour is bright enough to read on black and to carry black text, and
## they differ in lightness as well as hue. Names are always shown too.
const GROUPS := {
	"Classics": [Color("d9a566"), 0],
	"Steer": [Color("ff8552"), 0],
	"Tap": [Color("ffc83d"), 2],
	"Aim": [Color("5cc8ff"), -3],
	"Think": [Color("4fe0a8"), -5],
	"Numbers": [Color("b9a2ff"), 4],
	"Versus": [Color("ff8fb8"), -1],
	"Cards": [Color("f2eee4"), 5],
	"Remember": [Color("c7e86b"), 1],
	"Together": [Color("ff6f7d"), 3],
	"Party": [Color("f07bf0"), -2],
}

## Categories whose games wait for the player.
const CALM := ["Classics", "Think", "Numbers", "Versus", "Cards", "Remember", "Party"]
## Games in those categories that never stand still, so they always run at full rate.
const LIVE := ["push_over", "walled_in", "face_off", "hair_trigger", "ghost_step", "munch_maze", "brick_breaker",
	"through_gap", "over_net", "spot_kick", "drop_and_double", "quick_piles", "row_drop",
	"short_lines", "stand_guard"]

## id, title, category, how the saved best reads on the menu, and the fewest and
## most players when it is not a game for one.
const LIST := [
	["hand_cricket", "Hand Cricket", "Classics", "Beat rival %d", [1, 2]],
	["ludo", "Ludo", "Classics", "Won %d", [1, 4]],
	["snakes_ladders", "Snake Ladder", "Classics", "Won %d", [1, 4]],
	["row_drop", "Row Drop", "Classics", "Best %d"],
	["chess", "Chess", "Classics", "Beat level %d", [1, 2]],
	["munch_maze", "Munch Maze", "Classics", "Best %d"],
	["stone_paper", "Stone Paper", "Classics", "Beat rival %d", [1, 2]],
	["tic_tac_toe", "Tic Tac Toe", "Classics", "Beat level %d", [1, 2]],
	["carrom", "Carrom", "Classics", "Beat rival %d", [1, 2]],
	["bingo", "Bingo", "Classics", "Won %d", [1, 4]],
	["brick_breaker", "Brick Break", "Classics", "Level %d"],
	["bubble_shooter", "Bubble Pop", "Classics", "Level %d"],
	["word_search", "Word Search", "Classics", "Level %d"],
	["matching_ends", "Dominoes", "Classics", "%d won", [1, 4]],
	["quick_tables", "Backgammon", "Classics", "Beat rival %d", [1, 2]],
	["maze", "Tilt Maze", "Steer", "Level %d"],
	["sinkhole", "Sinkhole", "Steer", "Best %d"],
	["downdraft", "Downdraft", "Steer", "Best %d"],
	["tunnel_turn", "Tunnel Turn", "Steer", "Best %d"],
	["ski_line", "Ski Line", "Steer", "Best %d"],
	["low_pass", "Low Pass", "Steer", "Best %d"],
	["long_hop", "Long Hop", "Steer", "Best %d"],
	["stack", "Block Drop", "Tap", "Best %d"],
	["overunder", "Overunder", "Tap", "Best %d"],
	["knife_edge", "Knife Edge", "Tap", "Best %d"],
	["two_step", "Two Step", "Tap", "Best %d"],
	["loose_orbit", "Loose Orbit", "Tap", "Best %d"],
	["swing_out", "Swing Out", "Tap", "Best %d"],
	["brick_echo", "Brick Echo", "Tap", "Best %d"],
	["dial_in", "Dial In", "Tap", "Best %d"],
	["deep_line", "Deep Line", "Steer", "Best %d"],
	["ricochet", "Ricochet", "Aim", "Board %d"],
	["short_putt", "Short Putt", "Aim", "Best %d"],
	["bank_shot", "Bank Shot", "Aim", "Best %d"],
	["ten_down", "Ten Down", "Aim", "Best %d"],
	["skipstone", "Skipstone", "Aim", "Best %d"],
	["last_stone", "Last Stone", "Aim", "Beat rival %d", [1, 2]],
	["thread_pair", "Thread Pair", "Aim", "Beat rival %d", [1, 2]],
	["hill_and_wind", "Hill & Wind", "Aim", "Beat rival %d", [1, 2]],
	["catch_rain", "Catch Rain", "Aim", "Best %d"],
	["all_white", "All White", "Think", "Board %d"],
	["tip_over", "Tip Over", "Think", "Level %d"],
	["full_coat", "Full Coat", "Think", "Room %d"],
	["snug_fit", "Snug Fit", "Think", "Box %d"],
	["safe_steps", "Safe Steps", "Think", "Board %d"],
	["way_out", "Way Out", "Think", "Level %d"],
	["black_ice", "Black Ice", "Think", "Level %d"],
	["leakproof", "Leakproof", "Think", "Board %d"],
	["shove", "Shove", "Think", "Level %d"],
	["even_odds", "Even Odds", "Think", "Board %d"],
	["hot_merge", "Hot Merge", "Numbers", "Best %d"],
	["inkling", "Inkling", "Numbers", "Board %d"],
	["island_hop", "Island Hop", "Numbers", "Map %d"],
	["six_pack", "Six Pack", "Numbers", "Board %d"],
	["drop_and_double", "Drop Double", "Numbers", "Best %d"],
	["one_crown", "One Crown", "Numbers", "Board %d"],
	["flip_side", "Flip Side", "Versus", "Beat level %d", [1, 2]],
	["four_fall", "Four Fall", "Versus", "Beat level %d", [1, 2]],
	["fenced_in", "Fenced In", "Versus", "Beat level %d", [1, 2]],
	["kingmaker", "Kingmaker", "Versus", "Beat level %d", [1, 2]],
	["seedlings", "Seedlings", "Versus", "Beat level %d", [1, 2]],
	["long_tail", "Long Tail", "Steer", "Best %d"],
	["gathering_snow", "Snowball", "Steer", "Best %d"],
	["into_wind", "Into Wind", "Steer", "Race %d"],
	["back_it_up", "Back It Up", "Steer", "Day %d"],
	["last_peg", "Last Peg", "Think", "Board %d"],
	["patience", "Patience", "Cards", "Deal %d"],
	["twenty_ones", "Twenty Ones", "Cards", "Best %d"],
	["up_down", "Up Down", "Cards", "Best %d"],
	["pocket_dice", "Pocket Dice", "Cards", "Best %d"],
	["free_tiles", "Free Tiles", "Cards", "Table %d"],
	["clean_table", "Clean Table", "Cards", "Beat rival %d", [1, 2]],
	["change_suit", "Change Suit", "Cards", "%d won", [1, 4]],
	["quick_piles", "Quick Piles", "Cards", "Beat rival %d", [1, 2]],
	["blind_bids", "Secret Nine", "Cards", "Beat rival %d", [1, 2]],
	["tidy_hand", "Tidy Hand", "Cards", "Beat rival %d", [1, 2]],
	["one_more_roll", "Roll Again", "Cards", "%d won", [1, 4]],
	["nine_lids", "Nine Lids", "Cards", "Best %d", [1, 4]],
	["under_cup", "Under a Cup", "Cards", "%d won", [1, 6]],
	["push_over", "Push Over", "Versus", "Beat rival %d", [1, 2]],
	["walled_in", "Walled In", "Versus", "Beat rival %d", [1, 2]],
	["face_off", "Face Off", "Versus", "Beat rival %d", [1, 2]],
	["hair_trigger", "Hair Trigger", "Versus", "Beat rival %d", [1, 2]],
	["nowhere_left", "Nowhere Left", "Versus", "Beat level %d", [1, 2]],
	["borrowed_moves", "Borrowed", "Versus", "Beat level %d", [1, 2]],
	["sent_there", "Sent There", "Versus", "Beat level %d", [1, 2]],
	["corner_only", "Corners Only", "Versus", "Beat level %d", [1, 2]],
	["long_way_round", "Long Way", "Versus", "Beat level %d", [1, 2]],
	["through_gap", "Mind the Gap", "Versus", "Beat rival %d", [1, 2]],
	["spot_kick", "Spot Kick", "Versus", "Beat rival %d", [1, 2]],
	["over_net", "Over the Net", "Versus", "Beat rival %d", [1, 2]],
	["drift_ring", "Drift Ring", "Tap", "Best %d", [1, 2]],
	["blackout", "Blackout", "Remember", "Best %d"],
	["ghost_step", "Ghost Step", "Remember", "Best %d"],
	["shifty_pairs", "Shifty Pairs", "Remember", "Best %d"],
	["turntable", "Turntable", "Think", "Best %d"],
	["one_more_room", "One More", "Think", "Best %d"],
	["pour_over", "Pour Over", "Think", "Tray %d"],
	["arrow_tangle", "Arrow Tangle", "Think", "Level %d"],
	["right_door", "Right Door", "Think", "Level %d"],
	["picture_belt", "Picture Belt", "Think", "Level %d"],
	["bus_queue", "Bus Queue", "Think", "Level %d"],
	["short_lines", "Short Lines", "Think", "Best %d"],
	["stand_guard", "Stand Guard", "Think", "Best %d"],
	["odd_shape", "Odd Shape", "Tap", "Best %d"],
	["two_flippers", "Two Flippers", "Tap", "Best %d"],
	["soft_landing", "Soft Land", "Tap", "Best %d"],
	["heavy_feather", "Feather", "Tap", "Best %d"],
	["swing_load", "Swing Load", "Tap", "Best %d"],
	["lift_duty", "Lift Duty", "Tap", "Best %d"],
	["keep_them_up", "Keep Them Up", "Tap", "Best %d"],
	["not_me", "Not Me", "Together", "Won %d", [1, 4]],
	["which_me", "Which Me", "Together", "Won %d", [1, 4]],
	["here_cat", "Here, Cat", "Together", "Won %d", [1, 4]],
	["recoil_room", "Recoil Room", "Together", "Won %d", [1, 4]],
	["low_tide", "Low Tide", "Together", "Won %d", [1, 4]],
	["last_brake", "Last Brake", "Together", "Won %d", [1, 4]],
	["long_rope", "Long Rope", "Together", "Best %d", [1, 4]],
	["table_lift", "Table Lift", "Together", "Best %d", [1, 4]],
	["one_way_each", "One Way Each", "Together", "Best %d", [1, 4]],
	["crossroads", "Crossroads", "Together", "Best %d", [1, 4]],
	["in_stroke", "In Stroke", "Together", "Won %d", [1, 4]],
	["two_a_side", "Two a Side", "Together", "Won %d", [1, 4]],
	["finger_tangle", "Finger Knot", "Together", "Won %d", [2, 4]],
	["tippy_plate", "Tippy Plate", "Together", "Won %d", [1, 4]],
	["you_cut", "You Cut", "Together", "Won %d", [1, 4]],
	["in_your_head", "In Your Head", "Together", "Won %d", [1, 4]],
	["peek_throw", "Peek Throw", "Together", "Won %d", [1, 4]],
	["corner_flip", "Corner Flip", "Together", "Won %d", [1, 4]],
	["hot_crown", "Hot Crown", "Together", "Won %d", [1, 4]],
	["land_loop", "Land Loop", "Together", "Won %d", [1, 4]],
	["all_at_once", "All at Once", "Together", "Won %d", [1, 4]],
	["keep_up", "Keep Up", "Together", "Won %d", [1, 4]],
	["copy_of_copy", "Copy Chain", "Party", "Played %d", [3, 10]],
	["one_line_each", "One Line", "Party", "Played %d", [3, 10]],
	["three_part_beast", "Mixed Beast", "Party", "Played %d", [3, 10]],
	["who_drew_it", "Who Drew It?", "Party", "Played %d", [3, 10]],
	["eyes_shut", "Eyes Shut", "Party", "Played %d", [3, 10]],
	["five_strokes", "Five Strokes", "Party", "Played %d", [4, 10]],
	["blank_one", "Blank One", "Party", "Played %d", [3, 10]],
	["loose_plank", "Loose Plank", "Party", "Played %d", [5, 10]],
	["whats_in_box", "Sock Box", "Party", "Played %d", [3, 8]],
	["lowest_alone", "Lowest Alone", "Party", "Played %d", [3, 10]],
	["how_many_of_us", "How Many?", "Party", "Played %d", [4, 10]],
	["hide_and_peek", "Hide & Peek", "Party", "Played %d", [3, 10]],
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


## The list entry, or one made up for a game that is not listed yet.
static func entry(id: String) -> Array:
	for item in LIST:
		if item[0] == id:
			return item
	return [id, id.capitalize(), "Steer", "Best %d"]


## The fewest and most people who can play.
static func players(item: Array) -> Array:
	return item[4] if item.size() > 4 else [1, 1]


## Whether a game stands still until somebody does something.
static func calm(id: String) -> bool:
	return entry(id)[2] in CALM and id not in LIVE
