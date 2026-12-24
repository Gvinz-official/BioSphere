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
