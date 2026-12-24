class_name TelePrompts
extends RefCounted
## Team V5, Build Telephone: the prompt list of the mode (it has its own, nothing else uses it). Short things that can be built from blocks and props in
## ninety seconds and still be guessed wrong: no real brands, nothing violent. The host can swap in his own list with the file `telephone_prompts.txt`
## (one prompt per line) next to the server's data.
const LIST := [
	"a rocket", "a sleepy dragon", "a haunted lighthouse", "a rubber duck on a bicycle", "the tallest chair in the world", "a pirate ship in a bottle",
	"a sad giraffe", "a castle made of cheese", "a robot learning to dance", "a drive-in cinema", "a bridge to nowhere", "a snail with a skyscraper shell",
	"a hot air balloon", "a lonely windmill", "a dinosaur skeleton", "a wedding cake", "a spider in a hat", "a train that fell off the track",
	"a very small mountain", "a giant mushroom house", "a whale on the roof", "a treehouse with a slide", "a campfire with marshmallows",
	"a submarine", "a wizard tower", "a bathtub boat", "a haunted piano", "a traffic jam", "a snowman at the beach", "a lemonade stand",
	"a ferris wheel", "a crab with a crown", "a floating island", "a bank vault", "a spaceship parked badly", "a cat tower", "a clock that is always late",
	"a pizza with too many toppings", "a swamp monster", "an igloo hotel", "a pyramid with a pool", "a bear on a unicycle", "a coffee machine monster",
	"a ghost at a laundromat", "a rainbow factory", "a duck pond with a diving board", "a lighthouse for ships and birds", "a scarecrow guarding a wall",
	"a big red button", "a staircase to the moon", "a secret garden", "a tiny village", "a fish that learned to walk", "an octopus bus",
	"a giant keyboard", "a drawbridge", "a camping tent", "a windy day", "a sandcastle under attack", "a hamster wheel for giants"]

## The prompts in use: the file of the host when there is one, else the list above.
static func all() -> Array:
	var dir: String = Game.services.data_dir() if Game.services != null else OS.get_user_data_dir()
	var path := dir.path_join("telephone_prompts.txt")
	if not FileAccess.file_exists(path): return LIST
	var out: Array = []
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		var t := line.strip_edges().substr(0, 40)
		if t.length() >= 3: out.append(t)
	return out if out.size() >= 12 else LIST

## `n` different prompts.
static func draw(n: int) -> Array:
	var pool := all().duplicate()
	pool.shuffle()
	return pool.slice(0, mini(n, pool.size()))
