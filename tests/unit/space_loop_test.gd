extends TestCase
## Stage 3 rules on a small hand-written content set: colonies (slots,
## growth, specializations), planets and their effects, and the Planetary
## Reset table (meta trees and currencies it clears, planet change).


func _content() -> Content:
	return Content.from_raw({
		"eras": [
			{"id": "one", "order": 0, "name_key": "x", "desc_key": "x"},
			{"id": "two", "order": 1, "name_key": "x", "desc_key": "x"},
		],
		"resources": [
			{"id": "energy", "era_id": "one", "name_key": "x", "desc_key": "x", "display_order": 0,
				"base_click": 1, "clickable": true, "unlocked_at_start": true},
			{"id": "ore", "era_id": "two", "name_key": "x", "desc_key": "x", "display_order": 1},
			{"id": "evo_pts", "era_id": "two", "name_key": "x", "desc_key": "x", "display_order": 2, "persistent": true},
			{"id": "planet_pts", "era_id": "two", "name_key": "x", "desc_key": "x", "display_order": 3, "persistent": true},
		],
		"research_nodes": [
			_node("start", "one", [], [{"type": "unlock_era", "era": "two"}, {"type": "milestone", "id": "go"},
				{"type": "add_production", "resource": "energy", "amount": 1}]),
			_node("mine", "two", ["start"], [{"type": "unlock_resource", "resource": "ore"},
				{"type": "add_production", "resource": "ore", "amount": 1}]),
			_node("colony_a", "two", ["mine"], [{"type": "colony_slot", "count": 1}]),
			_node("colony_b", "two", ["colony_a"], [{"type": "colony_slot", "count": 1}]),
			_node("domes", "two", ["colony_a"], [{"type": "colony_growth", "factor": 2}]),
			_node("terraform", "two", ["colony_a"], [{"type": "colony_max_level", "amount": 5}]),
			_node("experts", "two", ["colony_a"], [{"type": "colony_output", "specialization": "mining", "factor": 3}]),
		],
		"colony_specializations": [
			{"id": "mining", "name_key": "x", "desc_key": "x", "color": [1, 0, 0],
				"produces": [{"resource": "ore", "amount": 10}]},
			{"id": "docks", "name_key": "x", "desc_key": "x", "color": [0, 1, 0],
				"multiplies": [{"resource": "ore", "per_level": 0.5}]},
			{"id": "support", "name_key": "x", "desc_key": "x", "color": [0, 0, 1], "growth_per_level": 0.5},
		],
		"planets": [
			{"id": "home", "order": 0, "name_key": "x", "desc_key": "x", "effects": [], "visual": {}},
			{"id": "rich", "order": 1, "name_key": "x", "desc_key": "x", "unlock_milestone": "go",
				"effects": [{"type": "multiply_production", "resource": "ore", "factor": 2}], "visual": {}},
			{"id": "far", "order": 2, "name_key": "x", "desc_key": "x", "unlock_milestone": "never",
				"effects": [], "visual": {}},
		],
		"prestige": [
			{"id": "evo", "currency": "evo_pts", "unlock_milestone": "go",
				"gain": {"resource": "ore", "divisor": 1, "exponent": 0.5}, "reset_eras": ["two"],
				"name_key": "x", "desc_key": "x"},
			{"id": "planet", "currency": "planet_pts", "unlock_milestone": "go",
				"gain": {"resource": "ore", "divisor": 1, "exponent": 0.5}, "reset_eras": ["one", "two"],
				"reset_meta": ["evo"], "reset_currencies": ["evo_pts"], "changes_planet": true,
				"name_key": "x", "desc_key": "x"},
		],
		"meta_nodes": [
			{"id": "evo_boost", "prestige": "evo", "costs": [{"resource": "evo_pts", "amount": 1}], "prerequisites": [],
				"effects": [{"type": "multiply_production", "resource": "ore", "factor": 2}], "unlocks": [],
				"display_order": 0, "name_key": "x", "desc_key": "x"},
			{"id": "planet_boost", "prestige": "planet", "costs": [{"resource": "planet_pts", "amount": 1}], "prerequisites": [],
				"effects": [{"type": "colony_growth", "factor": 2}], "unlocks": [],
				"display_order": 0, "name_key": "x", "desc_key": "x"},
		],
	})


func _node(id: String, era: String, prereqs: Array, effects: Array) -> Dictionary:
	return {"id": id, "era_id": era, "category": "technology", "costs": [{"resource": "energy", "amount": 1}],
		"prerequisites": prereqs, "effects": effects, "unlocks": [], "display_order": 0, "name_key": "x", "desc_key": "x"}


func _model_with(ids: Array[String]) -> GameModel:
	var m := GameModel.new(_content())
	m.resources["energy"] = BigNumber.new(1.0, 12)
	for id in ids:
		check(m.purchase(id), "bought " + id)
	return m


func test_slots_found_colonies_that_grow_and_produce() -> void:
	var m := _model_with(["start", "mine"])
	check_eq(m.colony_count(), 0)
	check(m.purchase("colony_a"))
	check_eq(m.colony_count(), 1, "a slot founds a colony")
	check_eq(m.colony_spec(0), "mining", "first specialization is the default")
	check_eq(m.colony_level(0), 1)
	check_big(m.rate("ore"), BigNumber.from_float(11.0), "1 from research + 10 × level 1")
	m.tick(Modifiers.COLONY_LEVEL_SECONDS)
	check_eq(m.colony_level(0), 2, "grows by itself")
	check_big(m.rate("ore"), BigNumber.from_float(21.0))
	m.tick(Modifiers.COLONY_LEVEL_SECONDS)
	check_eq(m.colony_level(0), 2, "next level takes longer")
	check_approx(m.colony_progress(0), 1.0 / Modifiers.COLONY_LEVEL_GROWTH, "progress toward level 3", 0.001)


func test_specialization_change_is_free_and_keeps_level() -> void:
	var m := _model_with(["start", "mine", "colony_a", "colony_b"])
	m.tick(Modifiers.COLONY_LEVEL_SECONDS)
	check_eq(m.colony_level(0), 2)
	var energy := m.amount("energy")
	check(m.set_colony_specialization(0, "docks"))
	check_eq(m.colony_level(0), 2, "level kept")
	check_big(m.amount("energy"), energy, "free")
	check(not m.set_colony_specialization(0, "nonexistent"))
	check(not m.set_colony_specialization(5, "docks"))
	# Colony 1 (mining, level 2) gives 20 ore, docks at level 2 multiply ore by 1 + 0.5 × 2.
	check_big(m.rate("ore"), BigNumber.from_float((1.0 + 20.0) * 2.0))


func test_support_research_and_caps_speed_up_and_raise_growth() -> void:
	var m := _model_with(["start", "mine", "colony_a", "colony_b"])
	m.set_colony_specialization(1, "support")
	check_approx(m.modifiers.colony_growth, 1.5, "support level 1 adds 50%", 0.0001)
	check(m.purchase("domes"))
	check_approx(m.modifiers.colony_growth, 3.0, "domes double it", 0.0001)
	m.tick(100000.0)
	check_eq(m.colony_level(0), Modifiers.BASE_COLONY_MAX_LEVEL, "capped at the max level")
	check(m.colony_at_max(0))
	check(m.purchase("terraform"))
	m.tick(100000.0)
	check_eq(m.colony_level(0), Modifiers.BASE_COLONY_MAX_LEVEL + 5)
	check(m.purchase("experts"))
	check_big(m.rate("ore"), BigNumber.from_float(1.0 + 10.0 * 15.0 * 3.0), "output multiplier")


func test_offline_time_grows_colonies() -> void:
	var m := _model_with(["start", "mine", "colony_a"])
	m.apply_offline(int(Modifiers.COLONY_LEVEL_SECONDS / m.modifiers.offline_efficiency) + 1)
	check_eq(m.colony_level(0), 2)


func test_planets_unlock_by_milestone_and_apply_effects() -> void:
	var m := GameModel.new(_content())
	check_eq(m.planet_id, "home")
	check(not m.is_planet_unlocked("rich"))
	m.resources["energy"] = BigNumber.new(1.0, 12)
	m.purchase("start")
	m.purchase("mine")
	check(m.is_planet_unlocked("rich"), "milestone reached opens the planet")
	check(not m.is_planet_unlocked("far"))
	check_eq(m.unlocked_planet_ids(), ["home", "rich"] as Array[String])
	m.produced["ore"] = BigNumber.from_float(100.0)
	check(not m.perform_prestige("evo", "rich"), "only a planet-changing prestige may move planets")
	check(not m.perform_prestige("planet", "far"), "locked planets are refused")
	check(m.perform_prestige("planet", "rich"))
	check_eq(m.planet_id, "rich")
	m.resources["energy"] = BigNumber.new(1.0, 12)
	m.purchase("start")
	m.purchase("mine")
	check_big(m.rate("ore"), BigNumber.from_float(2.0), "planet factor ×2")


func test_planetary_reset_follows_the_table() -> void:
	var m := _model_with(["start", "mine", "colony_a"])
	m.produced["ore"] = BigNumber.from_float(100.0)
	m.resources["evo_pts"] = BigNumber.from_float(5.0)
	check(m.purchase_meta("evo_boost"))
	m.prestige_counts["evo"] = 2
	var discovered_before := m.discovered.duplicate()
	check(m.perform_prestige("planet"))
	check_big(m.amount("planet_pts"), BigNumber.from_float(10.0), "sqrt(100)")
	check(m.amount("evo_pts").is_zero(), "the evolution currency is cleared")
	check_eq(m.meta_level("evo_boost"), 0, "the evolution tree is cleared")
	check(m.levels.is_empty(), "all eras reset")
	check_eq(m.colony_count(), 0, "colonies are lost with their slots")
	check_eq(m.planet_id, "home", "no planet chosen keeps the current one")
	check(m.milestone_times.has("go"), "milestones are kept")
	check_eq(m.discovered, discovered_before)
	check_eq(int(m.prestige_counts.get("evo", 0)), 2, "statistics are kept")
	check(m.purchase_meta("planet_boost"), "planetary tree is bought with its own currency")
	check(m.is_resource_unlocked("planet_pts"))
	check(m.is_resource_unlocked("evo_pts"), "evolution currency stays visible once used")
	# The planetary tree survives an Evolution Reset.
	m.resources["energy"] = BigNumber.new(1.0, 12)
	m.purchase("start")
	m.purchase("mine")
	m.produced["ore"] = BigNumber.from_float(100.0)
	check(m.perform_prestige("evo"))
	check_eq(m.meta_level("planet_boost"), 1)


func test_evolution_reset_covering_the_colony_era_clears_colonies() -> void:
	var m := _model_with(["start", "mine", "colony_a", "colony_b"])
	m.produced["ore"] = BigNumber.from_float(100.0)
	check(m.perform_prestige("evo"))
	check_eq(m.colony_count(), 0)
	check_eq(m.level("start"), 1, "era one is kept")


func test_planet_and_colonies_survive_serialization() -> void:
	var m := _model_with(["start", "mine", "colony_a", "colony_b"])
	m.set_colony_specialization(1, "docks")
	m.tick(Modifiers.COLONY_LEVEL_SECONDS * 1.5)
	m.planet_id = "rich"
	var data := m.to_dict()
	data["colonies"].append({"spec": "removed_spec", "level": 3, "progress": 0.5})
	var copy := GameModel.new(_content())
	copy.load_dict(data)
	check_eq(copy.planet_id, "rich")
	check_eq(copy.colony_count(), 2, "colonies beyond the slots are dropped")
	check_eq(copy.colony_spec(1), "docks")
	check_eq(copy.colony_level(0), m.colony_level(0))
	check_approx(copy.colony_progress(0), m.colony_progress(0), "progress kept", 0.0001)
	data["planet_id"] = "unknown"
	copy.load_dict(data)
	check_eq(copy.planet_id, "home", "unknown planets fall back to the start")
