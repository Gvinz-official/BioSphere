extends TestCase
## Species (GDD §6.4, §11.1): they appear by themselves when research, biomes
## and the planet allow it, stay discovered forever and change no numbers.


func _model() -> GameModel:
	return GameModel.new(ContentDB.content)


func _grant(m: GameModel, ids: Array) -> void:
	for id: Variant in ids:
		m.levels[str(id)] = 1
	var before := m.modifiers
	m._rebuild()
	m._emit_unlock_changes(before)


func test_species_appears_when_every_condition_holds() -> void:
	var m := _model()
	var found: Array[String] = []
	m.entry_discovered.connect(func(id: String) -> void: found.append(id))
	_grant(m, ["agriculture", "settlements"])
	check(not m.is_discovered("dog"), "research alone is not enough")
	check(m.is_discovered("yeast"), "a species without a biome needs research only")
	var conditions := Species.conditions(m, ContentDB.content.entry("dog"))
	check_eq(conditions.filter(func(c: Dictionary) -> bool: return not c["met"]).size(), 1, "only the biome is missing")
	m.territories.append("grassland")
	_grant(m, [])
	check(m.is_discovered("dog"), "appears with its biome")
	check_eq(found.count("dog"), 1, "announced once")
	_grant(m, [])
	check_eq(found.count("dog"), 1)


func test_native_species_need_their_planet() -> void:
	var m := _model()
	_grant(m, ["vascular_plants", "ozone_layer"])
	m.territories.append("wetlands")
	_grant(m, [])
	check(not m.is_discovered("crucible_glassweed"), "not on the Cradle")
	m.planet_id = "crucible"
	_grant(m, [])
	check(m.is_discovered("crucible_glassweed"), "native of Crucible")


func test_species_give_no_bonus_and_survive_saves() -> void:
	var m := _model()
	_grant(m, ["agriculture", "settlements"])
	var rate := m.rate("biomass")
	check(m.species_found() > 0)
	m.discovered.clear()
	m._rebuild()
	check_eq(m.rate("biomass").to_serialized(), rate.to_serialized(), "collection does not change production")
	# A save from before species existed gets the ones it has already earned.
	var data := m.to_dict()
	var announced: Array[String] = []
	var r := _model()
	r.entry_discovered.connect(func(id: String) -> void: announced.append(id))
	r.load_dict(data)
	check(r.is_discovered("yeast"), "earned species are filled in on load")
	check(announced.is_empty(), "without a stream of messages")


func test_collection_size_and_achievements() -> void:
	var c := ContentDB.content
	check(c.species_ids().size() >= 200, "hundreds of authored species (GDD §11.1)")
	var m := _model()
	for id in c.species_ids():
		m.discovered.append(id)
	m.check_achievements(false)
	check_eq(m.achievement_tier("naturalist"), 4)
	check_eq(m.achievement_tier("rare_finds"), 4)


func test_validator_catches_unreachable_species() -> void:
	var raw := ContentLoader.load_all()
	(raw["encyclopedia"] as Array).append_array([
		{"id": "bad_a", "category": "animals", "era_id": "matter", "name_key": "x", "desc_key": "x",
			"requires": {"nodes": ["mammals", "ghost_node"], "biomes": {"moon": 1, "forest": 9}, "planet": "ghost"}},
		{"id": "bad_b", "category": "animals", "era_id": "intelligence", "name_key": "x", "desc_key": "x",
			"requires": {"nodes": ["ocean_minds", "hive_minds"]}},
		{"id": "bad_c", "category": "animals", "era_id": "matter", "name_key": "x", "desc_key": "x", "requires": {"nodes": []},
			"art": {"shape": "dragon", "colors": ["red-ish"], "features": ["laser"]}},
	])
	(raw["planets"][1] as Dictionary)["life"] = {"traits": ["small", "large", "shiny"]}
	var all := "; ".join(ContentValidator.validate(raw))
	for fragment: String in ["'mammals' belongs to a later era", "unknown node 'ghost_node'", "unknown biome 'moon'",
			"biome count must be 1..3", "unknown planet 'ghost'", "two exclusive nodes", "at least one research node",
			"has no art", "unknown art shape 'dragon'", "two html colors", "unknown art feature 'laser'",
			"unknown life trait 'shiny'", "traits of at least 2 groups"]:
		check(all.contains(fragment), "expected '%s' in: %s" % [fragment, all])


func test_forms_are_deterministic_and_remembered() -> void:
	var m := _model()
	_grant(m, ["agriculture", "settlements"])
	check_eq(m.species_planets("yeast"), ["cradle"] as Array[String])
	check(m.species_form("yeast", "cradle").is_empty(), "the starting planet has the typical form")
	check_eq(m.forms_found(), 0, "typical forms are not counted")
	m.planet_id = "kryos"
	_grant(m, [])
	check_eq(m.species_planets("yeast"), ["cradle", "kryos"] as Array[String], "met again on another world")
	check(m.forms_found() > 0)
	var form := m.species_form("yeast", "kryos")
	check_eq((form["traits"] as Array).size(), SpeciesVariants.TRAIT_COUNT)
	check(m.species_form("yeast", "nox").is_empty(), "nothing is shown for a world never seen")
	var r := _model()
	r.load_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	check_eq(r.species_form("yeast", "kryos"), form, "same form after loading")
	check_eq(r.forms_found(), m.forms_found())


func test_forms_differ_between_worlds_and_seeds() -> void:
	var c := ContentDB.content
	var entry := c.entry("wolf")
	var looks := {}
	for id in c.planet_ids():
		looks[str(SpeciesVariants.form(c, entry, c.planet(id)))] = true
	check_eq(looks.size(), c.planet_ids().size(), "a look of its own on every planet")
	var seeds := {}
	for s in 20:
		var def := PlanetGenerator.generate(c.planet("procedural"), s, 0)
		seeds[str(SpeciesVariants.form(c, entry, def, s))] = true
	check(seeds.size() >= 18, "generated worlds give new looks")
	check(not SpeciesVariants.has_form(c, c.entry("kryos_frostmane"), "kryos"), "natives have one form")
	for id in c.species_ids():
		for planet in c.planet_ids():
			var form := SpeciesVariants.form(c, c.entry(id), c.planet(planet))
			var groups := {}
			for t: String in form.get("traits", []):
				groups[SpeciesVariants.TRAITS[t]] = true
			check_eq(groups.size(), (form.get("traits", []) as Array).size(), "traits do not contradict (%s)" % id)


func test_every_species_gets_two_traits_on_every_world() -> void:
	var c := ContentDB.content
	for id in c.species_ids():
		for planet in c.planet_ids():
			if SpeciesVariants.has_form(c, c.entry(id), planet):
				var traits: Array = SpeciesVariants.form(c, c.entry(id), c.planet(planet))["traits"]
				check_eq(traits.size(), SpeciesVariants.TRAIT_COUNT, "%s on %s" % [id, planet])


func test_every_picture_can_be_drawn() -> void:
	var art := SpeciesArt.new()
	for shape in Species.ART_SHAPES:
		check(art.has_method("_shape_" + shape), "no drawing for shape " + shape)
	art.free()
	for id in ContentDB.content.entry_ids():
		var entry := ContentDB.content.entry(id)
		if str(entry["category"]) in ["microorganisms", "plants", "fungi", "animals", "sapient"]:
			check(entry.has("art"), "living thing without a picture: " + id)
