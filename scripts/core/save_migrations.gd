class_name SaveMigrations
extends RefCounted
## Registry of the game's save-schema migrations.
##
## When the save format changes: bump [constant CURRENT_SCHEMA_VERSION], add a
## static step function that converts the previous version, register it in
## [method create_migrator], and add a fixture-based test in tests/unit.

const CURRENT_SCHEMA_VERSION: int = 7


static func create_migrator() -> SaveMigrator:
	return SaveMigrator.new(CURRENT_SCHEMA_VERSION, {
		1: SaveMigrations.v1_to_v2,
		2: SaveMigrations.v2_to_v3,
		3: SaveMigrations.v3_to_v4,
		4: SaveMigrations.v4_to_v5,
		5: SaveMigrations.v5_to_v6,
		6: SaveMigrations.v6_to_v7,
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


## Stage 1 -> Stage 2: adds prestige/meta state, territories, the encyclopedia
## and per-run totals. "produced" starts from the amounts held, so a reset
## right after the update is not worth zero.
static func v2_to_v3(payload: Dictionary) -> Dictionary:
	var game_v: Variant = payload.get("game", {})
	var game: Dictionary = game_v if typeof(game_v) == TYPE_DICTIONARY else {}
	var resources: Variant = game.get("resources", {})
	game["produced"] = (resources as Dictionary).duplicate() if typeof(resources) == TYPE_DICTIONARY else {}
	game["meta_levels"] = {}
	game["territories"] = []
	game["discovered"] = []
	game["prestige_counts"] = {}
	game["run_time_sec"] = float(game.get("play_time_sec", 0.0))
	payload["game"] = game
	return payload


## Stage 2 -> Stage 3: adds the current planet and colonies. Every earlier
## game was played on the starting planet and had no colonies.
static func v3_to_v4(payload: Dictionary) -> Dictionary:
	var game_v: Variant = payload.get("game", {})
	var game: Dictionary = game_v if typeof(game_v) == TYPE_DICTIONARY else {}
	game["planet_id"] = "cradle"
	game["colonies"] = []
	payload["game"] = game
	return payload


## Stage 3 part 1 -> part 2: adds achievements and the list of planets
## played. Achievements already earned are recomputed on load from the
## persistent state (milestones, encyclopedia, prestige counts).
static func v4_to_v5(payload: Dictionary) -> Dictionary:
	var game_v: Variant = payload.get("game", {})
	var game: Dictionary = game_v if typeof(game_v) == TYPE_DICTIONARY else {}
	var visited: Array = ["cradle"]
	var current := str(game.get("planet_id", "cradle"))
	if not visited.has(current):
		visited.append(current)
	game["visited_planets"] = visited
	game["achievements"] = {}
	payload["game"] = game
	return payload


## v6 adds procedural worlds (GDD §12.2): no world played yet, depth 0.
static func v5_to_v6(payload: Dictionary) -> Dictionary:
	var game: Dictionary = payload.get("game", {})
	game["world"] = {"seed": 0, "depth": 0, "generator_version": 1, "next_seed": 1, "world_depth": 0}
	payload["game"] = game
	return payload


## v7 remembers on which planets each species was met. Older saves do not know
## it: those species show the typical form, and the ones alive on the current
## planet are filled in on load.
static func v6_to_v7(payload: Dictionary) -> Dictionary:
	var game: Dictionary = payload.get("game", {})
	game["species_worlds"] = {}
	payload["game"] = game
	return payload
