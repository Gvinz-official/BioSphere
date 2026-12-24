extends TestCase


func test_current_version_passes_through_as_copy() -> void:
	var payload := {"x": [1, 2]}
	var r := SaveMigrator.new(1).migrate(payload, 1)
	check(r.ok)
	check_eq(r.payload, payload)
	(r.payload["x"] as Array).append(3)
	check_eq((payload["x"] as Array).size(), 2, "original payload untouched")


func test_chains_steps_in_order() -> void:
	var m := SaveMigrator.new(3, {
		1: func(p: Dictionary) -> Dictionary:
			p["log"] = "a"
			return p,
		2: func(p: Dictionary) -> Dictionary:
			p["log"] = str(p["log"]) + "b"
			return p,
	})
	var r := m.migrate({}, 1)
	check(r.ok, r.error)
	check_eq(r.payload["log"], "ab")


func test_missing_step_fails() -> void:
	var r := SaveMigrator.new(3, {1: func(p: Dictionary) -> Dictionary: return p}).migrate({}, 1)
	check(not r.ok)
	check(r.error.contains("from schema 2"), r.error)


func test_rejects_newer_and_invalid_versions() -> void:
	check(not SaveMigrator.new(1).migrate({}, 2).ok)
	check(not SaveMigrator.new(1).migrate({}, 0).ok)


func test_game_registry_is_consistent() -> void:
	var m := SaveMigrations.create_migrator()
	check_eq(m.current_version, SaveMigrations.CURRENT_SCHEMA_VERSION)
	for v in range(1, m.current_version):
		check(m.migrate({}, v).ok, "migration path from schema %d" % v)


func test_v1_to_v2_converts_stage0_saves() -> void:
	var v1 := {
		"meta": {"era_id": "matter"},
		"game": {
			"current_era_id": "matter",
			"total_play_time_sec": 125.5,
			"resources": {"interaction_energy": [4.0, 1]},
			"unlocked_resources": ["interaction_energy"],
			"completed_research": ["particle_resonance"],
		},
		"time": {"last_save_unix": 5},
	}
	var r := SaveMigrations.create_migrator().migrate(v1, 1)
	check(r.ok, r.error)
	var game: Dictionary = r.payload["game"]
	check_eq(game["research_levels"], {"particle_resonance": 1})
	check_approx(float(game["play_time_sec"]), 125.5)
	check(not game.has("completed_research"))
	check_eq(r.payload["time"], {"last_save_unix": 5}, "other sections untouched")
	var model := GameModel.new(ContentDB.content)
	model.load_dict(game)
	check_eq(model.level("particle_resonance"), 1)
	check_big(model.amount("interaction_energy"), BigNumber.from_float(40.0))


func test_v2_to_v3_adds_planetary_loop_state() -> void:
	var payload := {"game": {
		"resources": {"biomass": [1.5, 3]}, "research_levels": {"protocells": 1}, "play_time_sec": 900.0}}
	var result := SaveMigrations.create_migrator().migrate(payload, 2)
	check(result.ok, result.error)
	var game: Dictionary = result.payload["game"]
	check_eq(game["produced"], {"biomass": [1.5, 3]}, "run totals start from held amounts")
	check_eq(game["meta_levels"], {})
	check_eq(game["territories"], [])
	check_eq(game["discovered"], [])
	check_eq(game["prestige_counts"], {})
	check_approx(float(game["run_time_sec"]), 900.0)
	check_eq(game["research_levels"], {"protocells": 1}, "existing state untouched")
	var model := GameModel.new(ContentDB.content)
	model.load_dict(game)
	check(model.is_era_unlocked("early_ecosystems"), "Stage 1 finishers continue into the new eras")
	check(model.is_discovered("protocell"), "past discoveries fill the encyclopedia")
	check_big(model.produced_total("biomass"), BigNumber.from_float(1500.0))


func test_v3_to_v4_adds_planet_and_colonies() -> void:
	var payload := {"schema_version": 3, "game": {"resources": {}, "research_levels": {"atomic_binding": 1}}}
	var out := SaveMigrations.v3_to_v4(payload)
	check_eq(out["game"]["planet_id"], "cradle")
	check_eq(out["game"]["colonies"], [])
	check_eq(out["game"]["research_levels"], {"atomic_binding": 1}, "other state untouched")
	var result := SaveMigrations.create_migrator().migrate({"game": {"resources": {}}}, 3)
	check(result.ok, "registered in the migrator")


func test_v4_to_v5_adds_achievements_and_visited_planets() -> void:
	var out := SaveMigrations.v4_to_v5({"game": {"planet_id": "crucible", "milestone_times": {"first_life": 500.0}}})
	check_eq(out["game"]["visited_planets"], ["cradle", "crucible"])
	check_eq(out["game"]["achievements"], {})
	var model := GameModel.new(ContentDB.content)
	model.load_dict(out["game"])
	check_eq(model.achievement_tier("first_spark"), 1, "earned achievements are recomputed on load")
	check_eq(model.achievement_tier("quick_spark"), 1)


func test_v5_to_v6_adds_an_empty_world() -> void:
	var out := SaveMigrations.v5_to_v6({"game": {"planet_id": "nox"}})
	check_eq(int(out["game"]["world"]["world_depth"]), 0)
	var model := GameModel.new(ContentDB.content)
	model.load_dict(out["game"])
	check_eq(model.world_depth, 0)
	check_eq(model.planet_id, "nox")



func test_v6_to_v7_fills_in_species_of_the_current_planet() -> void:
	var out := SaveMigrations.v6_to_v7({"game": {"planet_id": "nox", "discovered": ["yeast", "dog"],
		"research_levels": {"agriculture": 1, "settlements": 1}}})
	check_eq(out["game"]["species_worlds"], {})
	var model := GameModel.new(ContentDB.content)
	model.load_dict(out["game"])
	check_eq(model.species_planets("yeast"), ["nox"] as Array[String], "alive here, so its form is known")
	check(model.is_discovered("dog") and model.species_planets("dog").is_empty(), "met earlier, nobody knows where")
