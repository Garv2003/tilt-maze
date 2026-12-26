extends RefCounted
## Words that are easy to describe with one other word, by kind.

const KINDS := {
	"An animal": ["Cat", "Dog", "Elephant", "Snake", "Spider", "Duck", "Rabbit", "Giraffe", "Shark", "Snail", "Butterfly", "Horse", "Penguin", "Turtle", "Bee", "Monkey", "Lion", "Frog"],
	"Food": ["Pizza", "Banana", "Ice cream", "Egg", "Carrot", "Cake", "Bread", "Rice", "Soup", "Cheese", "Apple", "Popcorn", "Chocolate", "Potato", "Tomato", "Honey", "Lemon", "Noodles"],
	"In a home": ["Bed", "Chair", "Clock", "Key", "Stairs", "Window", "Sofa", "Bath", "Mirror", "Fridge", "Lamp", "Door", "Pillow", "Television", "Spoon", "Carpet", "Soap", "Candle"],
	"A place": ["School", "Beach", "Hospital", "Airport", "Farm", "Library", "Zoo", "Castle", "Cinema", "Supermarket", "Park", "Kitchen", "Island", "Museum", "Hotel", "Forest", "Bridge", "Playground"],
	"A person's job": ["Doctor", "Teacher", "Cook", "Farmer", "Pilot", "Dentist", "Singer", "Firefighter", "Police officer", "Clown", "Painter", "Astronaut", "Baker", "Bus driver", "Dancer", "Gardener", "Nurse", "Magician"],
	"It moves people": ["Bicycle", "Train", "Boat", "Rocket", "Bus", "Helicopter", "Skateboard", "Tractor", "Submarine", "Balloon", "Taxi", "Plane", "Lift", "Scooter", "Ship", "Motorbike", "Ambulance", "Truck"],
	"You wear it": ["Hat", "Glasses", "Boots", "Scarf", "Crown", "Gloves", "Socks", "Watch", "Belt", "Necklace", "Helmet", "Trousers", "Ring", "Pyjamas", "Raincoat", "Shirt", "Shoes", "Mask"],
	"Outside": ["Rain", "Snow", "Sun", "Moon", "Mountain", "River", "Tree", "Flower", "Rainbow", "Volcano", "Desert", "Cloud", "Star", "Wind", "Lake", "Cave", "Storm", "Grass"],
	"Sport and play": ["Football", "Swimming", "Tennis", "Chess", "Puzzle", "Kite", "Swing", "Slide", "Dice", "Running", "Drum", "Guitar", "Piano", "Skiing", "Basketball", "Doll", "Robot", "Hide and seek"],
	"You use it": ["Phone", "Scissors", "Umbrella", "Camera", "Pencil", "Book", "Hammer", "Computer", "Toothbrush", "Ladder", "Rope", "Backpack", "Torch", "Broom", "Map", "Glue", "Needle", "Bucket"],
}
