extends TestCase
## Procedural worlds and world depth (GDD §12.2–12.3) on the shipped content.

const ID: String = "procedural"


func _template() -> Dictionary:
	return ContentDB.content.planet(ID)


func _gen() -> Dictionary:
	return _template()["generator"]


func _rich_model() -> GameModel:
	var m := GameModel.new(ContentDB.content)
	_fill(m)
	return m


func _fill(m: GameModel) -> void:
	for id in m.content.resource_ids():
		if not bool(m.content.resource(id).get("persistent", false)):
			m.resources[id] = BigNumber.new(1.0, 40)


func _buy_until(m: GameModel, milestone: String) -> void:
	var guard := 0
	while not m.modifiers.milestones.has(milestone) and guard < 80:
		guard += 1
		for id in m.content.node_ids():
			while m.can_purchase(id):
				m.purchase(id)


func test_same_seed_gives_the_same_world() -> void:
	var a := PlanetGenerator.generate(_template(), 12345, 2)
	var b := PlanetGenerator.generate(_template(), 12345, 2)
	check_eq(JSON.stringify(a), JSON.stringify(b), "deterministic")
	check_eq(int(a["seed"]), 12345)
	check_eq(int(a["generator_version"]), PlanetGenerator.GENERATOR_VERSION)
	check(not a.has("generator"), "the result is an ordinary planet")
	var distinct := {}
	for seed in 30:
		distinct[JSON.stringify(PlanetGenerator.generate(_template(), seed, 0)["effects"])] = true
	check(distinct.size() >= 25, "different seeds give different worlds (%d of 30)" % distinct.size())


func test_every_world_stays_within_the_controlled_pools() -> void:
	var gen := _gen()
	var floor_f := float(gen["penalty_floor"])
	for depth: int in [0, 3, 10, 40]:
		for seed in 200:
			var world := PlanetGenerator.generate(_template(), seed * 7919, depth)
			var seen := {}
			var bonuses := 0
			var penalties := 0
			for effect: Dictionary in world["effects"]:
				var res := str(effect["resource"])
				var factor := float(effect["factor"])
				check(not seen.has(res), "seed %d: %s appears once" % [seed, res])
				seen[res] = true
				check(not ContentDB.content.resource(res).is_empty(), "known resource " + res)
				if factor > 1.0:
					bonuses += 1
				else:
					penalties += 1
					check(factor >= floor_f and factor < 1.0, "seed %d depth %d: penalty %s=%.2f" % [seed, depth, res, factor])
			check(bonuses >= 2 and bonuses <= 3, "two or three bonuses")
			check(penalties >= 2 and penalties <= int(gen["max_penalties"]), "penalties within bounds")
			var visual: Dictionary = world["visual"]
			check((visual["ocean_color"] as Array).size() == 3, "visual colours")


func test_deeper_worlds_are_harsher() -> void:
	for seed in 50:
		var shallow := PlanetGenerator.generate(_template(), seed, 0)
		var deep := PlanetGenerator.generate(_template(), seed, 6)
		var shallow_p := _penalties(shallow)
		var deep_p := _penalties(deep)
		check(deep_p.size() >= shallow_p.size(), "at least as many penalties")
		for res: String in shallow_p:
			check(deep_p.has(res) and float(deep_p[res]) <= float(shallow_p[res]),
				"seed %d: %s not milder when deeper" % [seed, res])


func _penalties(world: Dictionary) -> Dictionary:
	var out := {}
	for effect: Dictionary in world["effects"]:
		if float(effect["factor"]) < 1.0:
			out[str(effect["resource"])] = float(effect["factor"])
	return out


func test_unknown_world_opens_after_every_authored_planet_and_deepens() -> void:
	var m := _rich_model()
	_buy_until(m, "galactic")
	check(not m.is_planet_unlocked(ID), "locked until every authored planet was played")
	for id in m.content.planet_ids():
		if id != ID and not m.visited_planets.has(id):
			m.visited_planets.append(id)
	check(m.is_planet_unlocked(ID))
	check_eq(m.prestige_depth_factor("planetary"), 1.0)

	m.produced["orbital_industry"] = BigNumber.new(1.0, 9)
	check(m.perform_prestige("planetary", ID, 42))
	check_eq(m.planet_id, ID)
	check_eq(m.world_seed, 42)
	check_eq(m.world_seed_depth, 0)
	check_eq(JSON.stringify(m.current_planet_def()["effects"]),
		JSON.stringify(PlanetGenerator.generate(m.content.planet(ID), 42, 0)["effects"]), "the played world is the seed's")
	check_eq(m.achievement_tier("unknown_shores"), 1)

	# Leaving without the colonial network does not deepen.
	_fill(m)
	_buy_until(m, "interplanetary")
	m.produced["orbital_industry"] = BigNumber.new(1.0, 9)
	check(m.perform_prestige("planetary", ID, 7))
	check_eq(m.world_depth, 0, "no depth without the colonial network")

	_fill(m)
	_buy_until(m, "colonies_established")
	m.produced["orbital_industry"] = BigNumber.new(1.0, 9)
	m.set_next_world_seed(99)
	check(m.perform_prestige("planetary", ID))
	check_eq(m.world_depth, 1, "a completed unknown world deepens the next")
	check_eq(m.world_seed, 99, "the offered seed is used")
	check_eq(m.world_seed_depth, 1)
	check_approx(m.prestige_depth_factor("planetary"), 1.25, "deeper worlds pay more")
	check_approx(m.prestige_depth_factor("evolution"), 1.0, "the evolution reward ignores depth")
	check_eq(m.achievement_tier("deep_worlds"), 1)

	var copy := GameModel.new(ContentDB.content)
	copy.load_dict(m.to_dict())
	check_eq(copy.world_seed, 99)
	check_eq(copy.world_depth, 1)
	check_eq(copy.world_seed_depth, 1)
	check_eq(copy.next_world_seed, m.next_world_seed)
	check_eq(JSON.stringify(copy.current_planet_def()), JSON.stringify(m.current_planet_def()), "the world reloads exactly")

	_fill(m)
	_buy_until(m, "galactic")
	m.produced["stellar_energy"] = BigNumber.new(1.0, 10)
	check(m.perform_prestige("universal"))
	check_eq(m.planet_id, "cradle")
	check_eq(m.world_depth, 2, "leaving a completed unknown world by any reset deepens; depth survives")
	check(m.is_planet_unlocked(ID), "the unknown world stays open")


func test_seed_input_is_clamped() -> void:
	var m := GameModel.new(ContentDB.content)
	m.set_next_world_seed(-5)
	check_eq(m.next_world_seed, 0)
	m.set_next_world_seed(PlanetGenerator.MAX_SEED + 10)
	check_eq(m.next_world_seed, PlanetGenerator.MAX_SEED)


func test_unknown_worlds_are_playable_from_scratch() -> void:
	for setup: Array in [[0, 0], [777, 0], [31337, 6]]:
		var sim := ProgressionSimulator.new()
		sim.target_milestone = "colonies_established"
		sim.start_planet = ID
		sim.start_world_seed = int(setup[0])
		sim.start_world_depth = int(setup[1])
		var report := sim.run(ContentDB.content, 12.0 * 3600.0)
		check(report.finished, "seed %d depth %d reaches the colonial network (%.1f h)" % [
			setup[0], setup[1], report.sim_seconds / 3600.0])
