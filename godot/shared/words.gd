extends RefCounted
## Things to draw, plain and known to a ten-year-old, by kind. Each kind is told
## to everyone in "One line each"; `EASY` can be drawn in eight seconds.

const KINDS := {
	"An animal": ["Cat", "Elephant", "Snake", "Spider", "Duck", "Rabbit", "Giraffe", "Shark", "Snail", "Butterfly", "Horse", "Crab", "Penguin", "Octopus", "Turtle", "Bee"],
	"Something to eat": ["Pizza", "Banana", "Ice cream", "Egg", "Carrot", "Cake", "Grapes", "Burger", "Cherry", "Cheese", "Pineapple", "Sandwich", "Mushroom", "Doughnut", "Pear", "Popcorn"],
	"In the house": ["Lamp", "Bed", "Chair", "Clock", "Teapot", "Key", "Stairs", "Window", "Sofa", "Toothbrush", "Bath", "Broom", "Mirror", "Cup", "Television", "Candle"],
	"It moves you": ["Bicycle", "Train", "Boat", "Rocket", "Bus", "Helicopter", "Skateboard", "Tractor", "Submarine", "Sledge", "Hot air balloon", "Fire engine", "Plane", "Canoe", "Scooter", "Lift"],
	"Outdoors": ["Tree", "Mountain", "Rainbow", "Volcano", "Island", "Bridge", "Tent", "Lighthouse", "Snowman", "Waterfall", "Well", "Castle", "Cactus", "Windmill", "Cave", "Fountain"],
	"Something you hold": ["Umbrella", "Scissors", "Guitar", "Balloon", "Hammer", "Kite", "Book", "Torch", "Violin", "Camera", "Fishing rod", "Trophy", "Magnet", "Paintbrush", "Drum", "Ladder"],
	"Something you wear": ["Hat", "Glasses", "Boots", "Scarf", "Crown", "Glove", "Sock", "Watch", "Bow tie", "Belt", "Necklace", "Swimsuit", "Helmet", "Apron", "Trousers", "Ring"],
	"Someone": ["Pirate", "Witch", "Robot", "King", "Clown", "Ghost", "Astronaut", "Mermaid", "Cook", "Knight", "Wizard", "Vampire", "Firefighter", "Dancer", "Mummy", "Farmer"],
}
const EASY := ["a cat", "a house", "a tree", "a fish", "a flower", "a car", "a face", "a boat", "a bird", "the sun",
	"a snowman", "a cup", "a star", "an apple", "a butterfly", "a spider", "a robot", "an elephant", "a cake", "a hand",
	"a shoe", "a rocket", "a ghost", "a crown", "a snail", "a bicycle", "an umbrella", "a mushroom", "a monster", "a dog"]


## A random word: [the word, its kind].
static func pick(rng: RandomNumberGenerator) -> Array:
	var kind: String = KINDS.keys()[rng.randi_range(0, KINDS.size() - 1)]
	return [KINDS[kind][rng.randi_range(0, KINDS[kind].size() - 1)], kind]


## The word among others of its kind, in random order.
static func among(word: String, kind: String, count: int, rng: RandomNumberGenerator) -> Array:
	var rest: Array = KINDS[kind].duplicate()
	rest.erase(word)
	shuffle(rest, rng)
	rest = rest.slice(0, count - 1)
	rest.insert(rng.randi_range(0, rest.size()), word)
	return rest


static func shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: Variant = list[i]
		list[i] = list[j]
		list[j] = kept
