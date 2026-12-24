extends TestCase
## Stage 2 rules on a small hand-written content set: converters, exclusive
## paths, territories, the encyclopedia, the Evolution Reset table and the
## meta tree.


func _content(thresholds: Array = [1e9, 2e9]) -> Content:
	return Content.from_raw({
		"eras": [
			{"id": "one", "order": 0, "name_key": "x", "desc_key": "x"},
			{"id": "two", "order": 1, "name_key": "x", "desc_key": "x"},
			{"id": "three", "order": 2, "name_key": "x", "desc_key": "x"},
		],
		"resources": [
			{"id": "energy", "era_id": "one", "name_key": "x", "desc_key": "x", "display_order": 0,
				"base_click": 1, "clickable": true, "unlocked_at_start": true},
			{"id": "life", "era_id": "two", "name_key": "x", "desc_key": "x", "display_order": 1, "spreads_territory": true},
			{"id": "mind", "era_id": "three", "name_key": "x", "desc_key": "x", "display_order": 2},
			{"id": "points", "era_id": "three", "name_key": "x", "desc_key": "x", "display_order": 3, "persistent": true},
		],
		"research_nodes": [
			_node("start", "one", [], [{"type": "unlock_era", "era": "two"}]),
			_node("spark", "two", ["start"], [
				{"type": "unlock_resource", "resource": "life"}, {"type": "add_production", "resource": "life", "amount": 10},
				{"type": "discover", "entry": "microbe"}, {"type": "unlock_biome", "biome": "sea"},
				{"type": "milestone", "id": "alive"}]),
			_node("path_a", "two", ["spark"], [{"type": "multiply_production", "resource": "life", "factor": 2},
				{"type": "discover", "entry": "a_species"}], {"exclusive_group": "mind_path"}),
			_node("path_b", "two", ["spark"], [{"type": "multiply_production", "resource": "life", "factor": 3}],
				{"exclusive_group": "mind_path"}),
			_node("join", "two", [], [{"type": "unlock_era", "era": "three"}], {"prerequisites_any": ["path_a", "path_b"]}),
			_node("think", "three", ["join"], [{"type": "unlock_resource", "resource": "mind"},
				{"type": "convert", "from": "life", "to": "mind", "share": 0.5, "ratio": 10}]),
		],
		"encyclopedia": [
			{"id": "microbe", "category": "microorganisms", "era_id": "two", "name_key": "x", "desc_key": "x"},
			{"id": "a_species", "category": "sapient", "era_id": "two", "name_key": "x", "desc_key": "x"},
		],
		"biomes": [{"id": "sea", "name_key": "x", "desc_key": "x", "color": [0, 0, 1],
			"bonus": {"resource": "life", "per_territory": 0.5}}],
		"territory_thresholds": thresholds,
		"prestige": [{"id": "evo", "currency": "points", "unlock_milestone": "alive",
			"gain": {"resource": "life", "divisor": 10, "exponent": 0.5}, "milestone_bonus": {"alive": 3},
			"reset_eras": ["two", "three"],
			"name_key": "x", "desc_key": "x"}],
		"meta_nodes": [
			_meta("m_boost", [], [{"type": "multiply_production", "resource": "life", "factor": 2}], {"max_level": 3, "cost_growth": 2.0}),
			_meta("m_start", ["m_boost"], [{"type": "starting_resource", "resource": "life", "amount": 100}]),
			_meta("m_cheap", [], [{"type": "cost_multiplier", "era": "two", "factor": 0.5},
				{"type": "prestige_gain", "prestige": "evo", "factor": 2}]),
		],
	})


func _node(id: String, era: String, prereqs: Array, effects: Array, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "era_id": era, "category": "biology", "costs": [{"resource": "energy", "amount": 10}],
		"prerequisites": prereqs, "effects": effects, "unlocks": [], "display_order": 0, "name_key": "x", "desc_key": "x"}
	d.merge(extra, true)
	return d


func _meta(id: String, prereqs: Array, effects: Array, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "prestige": "evo", "costs": [{"resource": "points", "amount": 1}], "prerequisites": prereqs,
		"effects": effects, "unlocks": [], "display_order": 0, "name_key": "x", "desc_key": "x"}
	d.merge(extra, true)
	return d


func _rich(m: GameModel) -> void:
	m.resources["energy"] = BigNumber.from_float(1e6)


func _buy(m: GameModel, ids: Array[String]) -> void:
	for id in ids:
		check(m.purchase(id), "purchase " + id)


func test_exclusive_paths_and_any_prerequisite() -> void:
	var m := GameModel.new(_content())
	_rich(m)
	_buy(m, ["start", "spark"])
	check_eq(m.node_state("join"), GameModel.NodeState.LOCKED, "needs one of the paths")
	check_eq(m.node_state("path_b"), GameModel.NodeState.AVAILABLE)
	_buy(m, ["path_a"])
	check_eq(m.node_state("path_b"), GameModel.NodeState.EXCLUDED, "other path closes")
	check(not m.purchase("path_b"))
	check_eq(m.node_state("join"), GameModel.NodeState.AVAILABLE)


func test_converters_divert_a_share_of_production() -> void:
	var m := GameModel.new(_content())
	_rich(m)
	_buy(m, ["start", "spark", "path_b", "join", "think"])
	check_big(m.rate("life"), BigNumber.from_float(15.0), "30/s gross, half diverted")
	check_big(m.rate("mind"), BigNumber.from_float(1.5), "15 diverted / ratio 10")
	m.resources["life"] = BigNumber.zero()
	m.tick(10.0)
	check_big(m.amount("life"), BigNumber.from_float(150.0))
	check_big(m.amount("mind"), BigNumber.from_float(15.0), "works with an empty input stock")
	var gains := m.apply_offline(100)
	check_big(gains["mind"], BigNumber.from_float(1.5 * 100 * Modifiers.BASE_OFFLINE_EFFICIENCY), "offline too")


func test_territories_open_automatically_with_biome_bonus() -> void:
	var m := GameModel.new(_content([5, 50]))
	_rich(m)
	var opened: Array[String] = []
	m.territory_opened.connect(func(_i: int, biome: String) -> void: opened.append(biome))
	_buy(m, ["start", "spark"])
	check_big(m.rate("life"), BigNumber.from_float(10.0))
	m.tick(1.0)
	check_eq(opened, ["sea"] as Array[String])
	check_big(m.rate("life"), BigNumber.from_float(15.0), "+50% per territory")
	m.tick(3.0)
	check_eq(m.territories.size(), 2, "produced 55 >= 50")
	check_big(m.rate("life"), BigNumber.from_float(20.0))
	m.tick(1000.0)
	check_eq(m.territories.size(), 2, "no thresholds left")


func test_discoveries_are_recorded_once() -> void:
	var m := GameModel.new(_content())
	_rich(m)
	var found: Array[String] = []
	m.entry_discovered.connect(func(id: String) -> void: found.append(id))
	_buy(m, ["start", "spark", "path_a"])
	check_eq(found, ["microbe", "a_species"] as Array[String])
	check(m.is_discovered("microbe"))


func test_evolution_reset_follows_the_table() -> void:
	var m := GameModel.new(_content())
	_rich(m)
	check(not m.is_prestige_unlocked("evo"))
	_buy(m, ["start", "spark", "path_a"])
	check(m.is_prestige_unlocked("evo"), "milestone reached")
	m.tick(50.0) # 20/s × 50 s = 1000 life produced
	check_big(m.produced_total("life"), BigNumber.from_float(1000.0))
	check_approx(m.prestige_milestone_bonus("evo"), 3.0)
	check_big(m.prestige_gain("evo"), BigNumber.from_float(13.0), "floor(sqrt(1000 / 10) + 3)")
	check_big(m.prestige_next_threshold("evo"), BigNumber.from_float(1210.0), "10 × (14 - 3)²")
	var energy := m.amount("energy")
	check(m.perform_prestige("evo"))
	check_eq(m.level("start"), 1, "era one research kept")
	check_eq(m.level("spark"), 0, "era two research reset")
	check_eq(m.level("path_a"), 0)
	check_big(m.amount("energy"), energy, "era one resources kept")
	check(m.amount("life").is_zero(), "era two resources reset")
	check_big(m.amount("points"), BigNumber.from_float(13.0))
	check_eq(int(m.prestige_counts["evo"]), 1)
	check(m.territories.is_empty())
	check(m.produced_total("life").is_zero(), "run totals reset")
	check(m.is_discovered("a_species"), "encyclopedia kept")
	check(m.milestone_times.has("alive"), "milestones kept")
	check(m.is_prestige_unlocked("evo"), "stays unlocked")
	check(not m.can_prestige("evo"), "nothing to gain right after a reset")
	check_approx(m.prestige_milestone_bonus("evo"), 0.0, "milestone bonus counts this run only")
	_buy(m, ["spark"])
	check_eq(m.node_state("path_b"), GameModel.NodeState.AVAILABLE, "another path can be chosen")


func test_meta_tree_bonuses() -> void:
	var m := GameModel.new(_content())
	m.resources["points"] = BigNumber.from_float(10.0)
	check(m.is_resource_unlocked("points"), "currency visible once held")
	check_eq(m.meta_state("m_start"), GameModel.NodeState.LOCKED)
	check(m.purchase_meta("m_boost"))
	check_big(m.meta_cost("m_boost")[0]["amount"], BigNumber.from_float(2.0), "cost grows")
	check(m.purchase_meta("m_start"))
	check(m.purchase_meta("m_cheap"))
	check_big(m.node_cost("spark")[0]["amount"], BigNumber.from_float(5.0), "era two costs halved")
	check_big(m.node_cost("start")[0]["amount"], BigNumber.from_float(10.0), "other eras unchanged")
	_rich(m)
	_buy(m, ["start", "spark"])
	check_big(m.rate("life"), BigNumber.from_float(20.0), "meta multiplier")
	m.tick(10.0) # 200 produced -> (sqrt(20) + 3) × 2 = 14.9
	check_big(m.prestige_gain("evo"), BigNumber.from_float(14.0))
	m.perform_prestige("evo")
	check_big(m.amount("life"), BigNumber.from_float(100.0), "starting resource after reset")
	check_eq(m.meta_level("m_boost"), 1, "meta levels persist")


func test_new_state_survives_serialization() -> void:
	var m := GameModel.new(_content([5, 50]))
	_rich(m)
	_buy(m, ["start", "spark", "path_a"])
	m.tick(100.0)
	m.perform_prestige("evo")
	m.purchase_meta("m_boost")
	_buy(m, ["spark"])
	m.tick(1.0)
	var data := JSON.parse_string(JSON.stringify(m.to_dict(), "", true, true)) as Dictionary
	(data["territories"] as Array).append("ghost_biome")
	(data["discovered"] as Array).append("ghost_entry")
	var r := GameModel.new(_content([5, 50]))
	r.load_dict(data)
	check_eq(r.meta_level("m_boost"), 1)
	check_eq(r.territories, m.territories, "unknown biomes dropped")
	check_eq(r.discovered, m.discovered, "unknown entries dropped")
	check_eq(r.prestige_counts, m.prestige_counts)
	check_big(r.produced_total("life"), m.produced_total("life"))
	check_approx(r.run_time_sec, m.run_time_sec)
	check_big(r.rate("life"), m.rate("life"), "derived state rebuilt")
