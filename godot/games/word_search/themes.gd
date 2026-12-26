extends RefCounted
## The words to look for, by theme: plain English known to a ten-year-old, three
## to nine letters, no spaces. None reads the same backwards.

const ALL := {
	"Pets": ["CAT", "DOG", "RABBIT", "HAMSTER", "GOLDFISH", "PARROT", "PUPPY", "KITTEN", "TORTOISE", "MOUSE", "PONY", "BASKET", "COLLAR", "LEAD", "BOWL"],
	"Fruit": ["APPLE", "PEAR", "BANANA", "LEMON", "PLUM", "CHERRY", "MANGO", "ORANGE", "PEACH", "MELON", "LIME", "KIWI", "FIG", "APRICOT", "COCONUT"],
	"Colours": ["RED", "BLUE", "GREEN", "YELLOW", "PINK", "BROWN", "BLACK", "WHITE", "GREY", "PURPLE", "GOLD", "SILVER", "CREAM", "VIOLET"],
	"On the farm": ["COW", "SHEEP", "HEN", "GOAT", "TRACTOR", "BARN", "HAY", "DUCK", "HORSE", "FARMER", "FIELD", "GATE", "CORN", "LAMB", "DONKEY"],
	"The body": ["HAND", "FOOT", "KNEE", "ELBOW", "NOSE", "EAR", "MOUTH", "SHOULDER", "FINGER", "NECK", "ANKLE", "CHIN", "THUMB", "BACK", "WRIST"],
	"At school": ["BOOK", "PENCIL", "DESK", "RULER", "TEACHER", "LESSON", "PAPER", "CHALK", "PEN", "BAG", "MATHS", "READING", "FRIEND", "BELL", "GLUE"],
	"Weather": ["RAIN", "SNOW", "WIND", "SUN", "CLOUD", "STORM", "FOG", "THUNDER", "LIGHTNING", "FROST", "HAIL", "RAINBOW", "BREEZE", "ICE", "SHOWER"],
	"By the sea": ["SAND", "SHELL", "WAVE", "BOAT", "CRAB", "FISH", "BEACH", "SEAGULL", "ROCK", "TOWEL", "BUCKET", "SPADE", "SWIM", "TIDE", "HARBOUR"],
	"In the kitchen": ["SPOON", "FORK", "PLATE", "CUP", "OVEN", "KETTLE", "BOWL", "KNIFE", "FRIDGE", "SINK", "TOASTER", "APRON", "PAN", "TEAPOT", "WHISK"],
	"Clothes": ["HAT", "SHIRT", "SOCK", "SHOE", "COAT", "DRESS", "SCARF", "GLOVE", "JUMPER", "BELT", "JACKET", "SKIRT", "BOOT", "TROUSERS", "BUTTON"],
	"In the garden": ["FLOWER", "TREE", "BEE", "ROSE", "SEED", "LEAF", "WORM", "FENCE", "SHED", "TULIP", "DAISY", "POND", "HEDGE", "SPADE", "BUTTERFLY"],
	"Wild animals": ["LION", "TIGER", "BEAR", "ZEBRA", "MONKEY", "GIRAFFE", "ELEPHANT", "WOLF", "CAMEL", "SNAKE", "CROCODILE", "PANDA", "LEOPARD", "FOX", "KANGAROO"],
	"Music": ["PIANO", "DRUM", "GUITAR", "FLUTE", "SONG", "VIOLIN", "TRUMPET", "HARP", "SINGER", "BAND", "TUNE", "CHOIR", "CELLO", "WHISTLE", "NOTE"],
	"Sport": ["TENNIS", "FOOTBALL", "CRICKET", "SWIMMING", "RUNNING", "HOCKEY", "RUGBY", "GOLF", "BAT", "GOAL", "TEAM", "RACE", "BOWLING", "NET", "MEDAL"],
	"On the move": ["CAR", "BUS", "TRAIN", "BICYCLE", "PLANE", "SHIP", "LORRY", "TAXI", "ROCKET", "SCOOTER", "TRAM", "VAN", "FERRY", "CANOE", "SLEDGE"],
	"In space": ["MOON", "STAR", "PLANET", "ROCKET", "EARTH", "MARS", "COMET", "SUN", "ORBIT", "SATURN", "ASTRONAUT", "GALAXY", "VENUS", "METEOR", "JUPITER"],
	"Birds": ["OWL", "ROBIN", "EAGLE", "SWAN", "PENGUIN", "CROW", "PIGEON", "GOOSE", "OSTRICH", "PARROT", "SPARROW", "HERON", "FLAMINGO", "TURKEY", "SWALLOW"],
	"Vegetables": ["CARROT", "POTATO", "ONION", "PEA", "CABBAGE", "LETTUCE", "BEAN", "TOMATO", "SPINACH", "LEEK", "PUMPKIN", "CELERY", "TURNIP", "RADISH", "GARLIC"],
	"At home": ["BED", "TABLE", "CHAIR", "SOFA", "LAMP", "DOOR", "WINDOW", "CARPET", "STAIRS", "MIRROR", "CLOCK", "SHELF", "CUSHION", "CURTAIN", "ROOF"],
	"Jobs": ["DOCTOR", "NURSE", "PILOT", "BAKER", "TEACHER", "ARTIST", "FARMER", "DRIVER", "CHEF", "DENTIST", "POLICE", "BUILDER", "SAILOR", "JUDGE", "PLUMBER"],
	"Sweet things": ["CAKE", "HONEY", "SUGAR", "BISCUIT", "JAM", "TOFFEE", "PUDDING", "JELLY", "PANCAKE", "MUFFIN", "SYRUP", "WAFFLE", "FUDGE", "PIE", "DOUGHNUT"],
	"Creepy crawlies": ["ANT", "BEE", "WASP", "SPIDER", "BEETLE", "FLY", "MOTH", "SNAIL", "SLUG", "CRICKET", "LADYBIRD", "WORM", "FLEA", "DRAGONFLY", "CENTIPEDE", "EARWIG"],
	"Fairy tales": ["KING", "QUEEN", "DRAGON", "CASTLE", "WITCH", "GIANT", "PRINCE", "FAIRY", "WAND", "CROWN", "MAGIC", "WIZARD", "PRINCESS", "SWORD", "FROG"],
	"Tools": ["HAMMER", "SAW", "NAIL", "SCREW", "DRILL", "LADDER", "AXE", "SPANNER", "ROPE", "BRUSH", "TORCH", "PLIERS", "CHISEL", "SHOVEL", "TAPE"],
}

## Nothing that reads like one of these may turn up by chance. Most are only the
## start of a word, which keeps out the longer ones too.
const RUDE := ["ASS", "ARSE", "ANUS", "ANAL", "BOOB", "BUTT", "CLIT", "COC", "COK", "COON", "CRAP", "CUM", "CUN", "DAMN", "DIC", "DIK",
	"DYKE", "FAG", "FART", "FUC", "FUK", "FUQ", "GAY", "GIMP", "GOOK", "HOE", "HOMO", "JAP", "JEW", "JIZ", "KIKE", "KKK", "KUM", "KUNT",
	"LESB", "LEZ", "NAZI", "NEGR", "NIG", "NUDE", "ORGY", "PAKI", "PEDO", "PEE", "PENIS", "PIS", "POO", "PORN", "PUBE", "PUS", "RAPE", "RAPI",
	"RETARD", "SEMEN", "SEX", "SHAG", "SHIT", "SHT", "SLAG", "SLUT", "SPAZ", "SPIC", "SUCK", "TIT", "TURD", "TWAT", "VAGI", "WANK", "WHOR", "WOG"]
