class_name Species
extends RefCounted
## Species discovery (GDD §6.4, §11.1). A species is an encyclopedia entry with
## a "requires" record: research nodes, territories per biome and, for natives
## of one world, the planet. It appears by itself once all of them hold in the
## current run; nothing is random. Species give no bonuses.

##
## An optional "art" record describes the illustration ([SpeciesArt]).

const ART_SHAPES: Array[String] = [
	"ape", "bat", "biped", "bird", "bug", "butterfly", "cactus", "cell", "clam", "colony", "conifer", "coral",
	"crab", "dino", "fern", "fish", "flower", "frog", "grass", "jelly", "lizard", "moss", "mushroom", "octopus",
	"palm", "quadruped", "ray", "rod", "seahorse", "seaweed", "shell", "snake", "spider", "star_cell",
	"starfish", "tall_bird", "tree", "turtle", "whale", "worm",
]
const ART_FEATURES: Array[String] = [
	"antennae", "antlers", "bushy", "crest", "ears", "foot", "heavy", "horn", "horns", "hump", "lantern",
	"legs", "long_ears", "long_neck", "mane", "narrow", "plates", "shark", "small", "spines", "spots",
	"stripes", "thick", "trunk", "tusks", "wings", "woolly",
]


static func is_species(entry: Dictionary) -> bool:
	return entry.has("requires")


static func is_rare(entry: Dictionary) -> bool:
	return bool(entry.get("rare", false))


## Every condition with its current state, for rules and hints alike:
## {kind: "node" | "biome" | "planet", id: String, count: int, met: bool}.
static func conditions(m: GameModel, entry: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var req: Dictionary = entry.get("requires", {})
	var planet := str(req.get("planet", ""))
	if not planet.is_empty():
		out.append({"kind": "planet", "id": planet, "count": 1, "met": m.planet_id == planet})
	for node: Variant in req.get("nodes", []):
		out.append({"kind": "node", "id": str(node), "count": 1, "met": m.level(str(node)) > 0})
	var biomes: Dictionary = req.get("biomes", {})
	for biome: String in biomes:
		var count := int(biomes[biome])
		out.append({"kind": "biome", "id": biome, "count": count, "met": m.territories.count(biome) >= count})
	return out


static func appears(m: GameModel, entry: Dictionary) -> bool:
	if not is_species(entry):
		return false
	for cond in conditions(m, entry):
		if not cond["met"]:
			return false
	return true
