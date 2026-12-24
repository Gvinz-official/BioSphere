class_name SpeciesVariants
extends RefCounted
## Planetary forms of species (GDD §11.1, "процедурные варианты"). The same
## species looks different on every world: the planet's colors tint it and two
## traits come from the planet's "life" pool. Forms are cosmetic, like species
## themselves, and nothing is random: a form is a pure function of the species,
## the planet and, on generated worlds, the seed.
##
## The starting planet shows the typical form, and so does the home of a
## species native to one world. Saves keep where a species was met (and the
## seed), never the form itself.

## Changing the output of [method form] changes how met forms look.
const VERSION: int = 1
const TINT: float = 0.42
const TRAIT_COUNT: int = 2

## Trait id -> group; one form has at most one trait of a group.
const TRAITS := {
	"small": "size", "large": "size",
	"spots": "pattern", "stripes": "pattern",
	"pale": "tone", "dark": "tone",
	"glow": "light",
}


## Whether [param entry] has a form of its own on the planet.
static func has_form(content: Content, entry: Dictionary, planet_id: String) -> bool:
	return Species.is_species(entry) and planet_id != content.starting_planet_id() \
		and not (entry["requires"] as Dictionary).has("planet")


## {traits: Array[String], tint: Color}; empty for the typical form.
## [param planet_def] is the planet as played, after [PlanetGenerator].
static func form(content: Content, entry: Dictionary, planet_def: Dictionary, seed: int = 0) -> Dictionary:
	var planet := str(planet_def.get("id", ""))
	if planet_def.is_empty() or not has_form(content, entry, planet):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s|%s|%d|%d" % [entry["id"], planet, seed, VERSION]).hash()
	var pool: Array = ((planet_def.get("life", {}) as Dictionary).get("traits", []) as Array).duplicate()
	var traits: Array[String] = []
	var groups := {}
	# A species that already has a pattern keeps it on every world.
	for feature: Variant in (entry.get("art", {}) as Dictionary).get("features", []):
		if TRAITS.has(feature):
			groups[TRAITS[feature]] = true
	while traits.size() < TRAIT_COUNT and not pool.is_empty():
		var picked := str(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		var group := str(TRAITS.get(picked, ""))
		if groups.has(group):
			continue
		groups[group] = true
		traits.append(picked)
	var visual: Dictionary = planet_def.get("visual", {})
	var tints: Array[Color] = []
	for key: String in ["atmosphere_color", "land_color", "ocean_color"]:
		var c: Array = visual.get(key, [])
		if c.size() == 3:
			tints.append(Color(float(c[0]), float(c[1]), float(c[2])))
	var tint := tints[rng.randi_range(0, tints.size() - 1)] if not tints.is_empty() else Color.WHITE
	# Bright enough to read on the dark frame, whatever the planet looks like.
	tint = Color.from_hsv(fposmod(tint.h + rng.randf_range(-0.04, 0.04), 1.0), clampf(tint.s, 0.35, 0.8), maxf(tint.v, 0.7))
	return {"traits": traits, "tint": tint}


## The two drawing colors of an entry's "art" in the given form.
static func colors(art: Dictionary, p_form: Dictionary) -> Array[Color]:
	var pair: Array = art.get("colors", ["#888888", "#cccccc"])
	var out: Array[Color] = [Color(str(pair[0])), Color(str(pair[1]))]
	if p_form.is_empty():
		return out
	var traits: Array = p_form.get("traits", [])
	var tint: Color = p_form.get("tint", Color.WHITE)
	out[0] = out[0].lerp(tint, TINT)
	out[1] = out[1].lerp(tint.lightened(0.35), TINT * 0.6)
	if traits.has("pale"):
		out[0] = out[0].lightened(0.42)
	elif traits.has("dark"):
		out[0] = out[0].darkened(0.38)
	return out
