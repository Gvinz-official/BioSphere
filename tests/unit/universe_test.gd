extends TestCase
## Stage 3 part 2 on the shipped content: achievements, planets opened by
## visits, and the Universal Reset table.


func _rich_model() -> GameModel:
	var m := GameModel.new(ContentDB.content)
	for id in m.content.resource_ids():
		if not bool(m.content.resource(id).get("persistent", false)):
			m.resources[id] = BigNumber.new(1.0, 40)
	return m


func _buy_until(m: GameModel, milestone: String) -> void:
	var guard := 0
	while not m.modifiers.milestones.has(milestone) and guard < 80:
		guard += 1
		for id in m.content.node_ids():
			while m.can_purchase(id):
				m.purchase(id)


func test_achievements_unlock_once_with_tiers_and_signals() -> void:
	var m := _rich_model()
	var seen: Array[String] = []
	m.achievement_unlocked.connect(func(id: String, tier: int) -> void: seen.append("%s:%d" % [id, tier]))
	_buy_until(m, "first_life")
	check_eq(m.achievement_tier("first_spark"), 1)
	check(seen.has("first_spark:1"), "signalled")
	check_eq(m.achievement_tier("quick_spark"), 1, "reached instantly in play time")
	m.total_clicks = 1500
	m.tick(2.0)
	check_eq(m.achievement_tier("tapper"), 2, "multi-tier achievement at the second tier")
	var count := seen.size()
	m.check_achievements()
	check_eq(seen.size(), count, "no repeated signals")


func test_planets_open_by_visits_and_universal_reset_returns_home() -> void:
	var m := _rich_model()
	_buy_until(m, "galactic")
	check(m.is_planet_unlocked("ventus"), "opened by the galactic milestone")
	check(not m.is_planet_unlocked("verdant"), "needs two planets played")
	m.produced["orbital_industry"] = BigNumber.new(1.0, 9)
	check(m.perform_prestige("planetary", "thalassa"))
	check_eq(m.visited_planets, ["cradle", "thalassa"] as Array[String])
	check(m.is_planet_unlocked("verdant"))
	check(not m.is_planet_unlocked("nox"))
	check_eq(m.achievement_tier("explorer"), 1)
	check_eq(m.achievement_tier("wanderer"), 1)

	for id in m.content.resource_ids():
		if not bool(m.content.resource(id).get("persistent", false)):
			m.resources[id] = BigNumber.new(1.0, 40)
	m.resources["evolution_points"] = BigNumber.from_float(50.0)
	check(m.purchase_meta("cosmic_heritage"), "planetary tree bought")
	_buy_until(m, "galactic")
	m.produced["stellar_energy"] = BigNumber.new(1.0, 10)
	var achievements_before := m.achievements.duplicate()
	var gain := m.prestige_gain("universal")
	check(m.perform_prestige("universal"))
	check_eq(m.planet_id, "cradle", "back to the starting planet")
	check_big(m.amount("universal_points"), gain)
	check(m.amount("evolution_points").is_zero() and m.amount("planetary_points").is_zero(), "lower currencies reset")
	check_eq(m.meta_level("cosmic_heritage"), 0, "planetary tree reset")
	check(m.levels.is_empty(), "every era reset")
	check_eq(m.visited_planets, ["cradle", "thalassa"] as Array[String], "planets played are kept")
	check(m.is_planet_unlocked("verdant"), "opened planets stay open")
	for id: String in achievements_before:
		check(m.achievement_tier(id) >= int(achievements_before[id]), "achievement %s kept" % id)
	check_eq(m.achievement_tier("eternal"), 1)
	check(m.purchase_meta("cosmic_constants"), "universal tree bought with its currency")
	check(not m.perform_prestige("universal", "thalassa"), "the universal reset never picks a planet")


func test_achievements_and_visits_survive_serialization() -> void:
	var m := _rich_model()
	_buy_until(m, "first_life")
	m.visited_planets.append("thalassa")
	var copy := GameModel.new(ContentDB.content)
	var data := m.to_dict()
	data["achievements"]["removed_achievement"] = 3
	data["achievements"]["tapper"] = 99
	copy.load_dict(data)
	check_eq(copy.achievement_tier("first_spark"), 1)
	check_eq(copy.achievement_tier("tapper"), 3, "tiers are clamped")
	check(not copy.achievements.has("removed_achievement"))
	check_eq(copy.visited_planets, ["cradle", "thalassa"] as Array[String])
