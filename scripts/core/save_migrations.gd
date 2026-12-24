class_name SaveMigrations
extends RefCounted
## Registry of the game's save-schema migrations.
##
## When the save format changes: bump [constant CURRENT_SCHEMA_VERSION], add a
## static step function that converts the previous version, register it in
## [method create_migrator], and add a fixture-based test in tests/unit.

const CURRENT_SCHEMA_VERSION: int = 2


static func create_migrator() -> SaveMigrator:
	return SaveMigrator.new(CURRENT_SCHEMA_VERSION, {
		1: SaveMigrations.v1_to_v2,
	})


## Stage 0 -> Stage 1: research becomes levelled; unlocks and the current era
## are derived from research instead of being stored.
static func v1_to_v2(payload: Dictionary) -> Dictionary:
	var game_v: Variant = payload.get("game", {})
	var game: Dictionary = game_v if typeof(game_v) == TYPE_DICTIONARY else {}
	var levels := {}
	var completed: Variant = game.get("completed_research", [])
	if typeof(completed) == TYPE_ARRAY:
		for id: Variant in completed:
			levels[str(id)] = 1
	var migrated := {
		"resources": game.get("resources", {}),
		"research_levels": levels,
		"tutorial_done": [],
		"milestone_times": {},
		"total_clicks": 0,
		"play_time_sec": float(game.get("total_play_time_sec", 0.0)),
	}
	payload["game"] = migrated
	return payload
