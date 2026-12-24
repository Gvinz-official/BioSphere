class_name SaveMigrations
extends RefCounted
## Registry of the game's save-schema migrations.
##
## When the save format changes: bump [constant CURRENT_SCHEMA_VERSION], add a
## static step function that converts the previous version, register it in
## [method create_migrator], and add a fixture-based test in tests/unit.

const CURRENT_SCHEMA_VERSION: int = 1


static func create_migrator() -> SaveMigrator:
	var steps := {
		# Example for the future:
		# 1: SaveMigrations._v1_to_v2,
	}
	return SaveMigrator.new(CURRENT_SCHEMA_VERSION, steps)
