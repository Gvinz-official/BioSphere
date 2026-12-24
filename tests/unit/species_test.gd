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
	check(c.species_ids().size() >= 120, "at least 120 authored species")
	var m := _model()
	for id in c.species_ids():
		m.discovered.append(id)
	m.check_achievements(false)
	check_eq(m.achievement_tier("naturalist"), 3)
	check_eq(m.achievement_tier("rare_finds"), 3)


func test_validator_catches_unreachable_species() -> void:
	var raw := ContentLoader.load_all()
	(raw["encyclopedia"] as Array).append_array([
		{"id": "bad_a", "category": "animals", "era_id": "matter", "name_key": "x", "desc_key": "x",
			"requires": {"nodes": ["mammals", "ghost_node"], "biomes": {"moon": 1, "forest": 9}, "planet": "ghost"}},
		{"id": "bad_b", "category": "animals", "era_id": "intelligence", "name_key": "x", "desc_key": "x",
			"requires": {"nodes": ["ocean_minds", "hive_minds"]}},
		{"id": "bad_c", "category": "animals", "era_id": "matter", "name_key": "x", "desc_key": "x", "requires": {"nodes": []}},
	])
	var all := "; ".join(ContentValidator.validate(raw))
	for fragment: String in ["'mammals' belongs to a later era", "unknown node 'ghost_node'", "unknown biome 'moon'",
			"biome count must be 1..3", "unknown planet 'ghost'", "two exclusive nodes", "at least one research node"]:
		check(all.contains(fragment), "expected '%s' in: %s" % [fragment, all])
