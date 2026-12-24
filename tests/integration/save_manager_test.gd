extends TestCase
## Exercises SaveManager + GameState end to end against a temporary directory.

const DIR: String = "user://test_saves/integration"

var _real_storage: SaveStorage


func before_each() -> void:
	_real_storage = SaveManager.storage
	SaveManager.storage = SaveStorage.new(DIR, SaveMigrations.create_migrator())
	for i in SaveManager.SLOT_COUNT:
		SaveManager.storage.delete_slot(i)


func after_each() -> void:
	for i in SaveManager.SLOT_COUNT:
		SaveManager.storage.delete_slot(i)
	SaveManager.storage = _real_storage
	GameState.close_game()


func test_new_game_starts_from_content_defaults() -> void:
	check_eq(SaveManager.start_new_game(0), OK)
	check(GameState.is_active())
	check_eq(GameState.current_era_id, "matter")
	check(GameState.is_resource_unlocked("interaction_energy"))
	check(not GameState.is_resource_unlocked("atoms"))
	check_big(GameState.get_amount("atoms"), BigNumber.one(), "the starting atom")


func test_click_save_load_roundtrip() -> void:
	SaveManager.start_new_game(1)
	for i in 5:
		GameState.perform_click("interaction_energy")
	GameState.add_resource("interaction_energy", BigNumber.new(3.0, 500))
	var expected := GameState.get_amount("interaction_energy")
	check_eq(SaveManager.save_current(), OK)

	GameState.close_game()
	check(not GameState.is_active())

	var result := SaveManager.load_slot(1)
	check_eq(result.status, SaveStorage.LoadStatus.OK)
	check_eq(GameState.active_slot, 1)
	check_big(GameState.get_amount("interaction_energy"), expected)


func test_locked_resource_ignores_clicks_and_spend_checks_balance() -> void:
	SaveManager.start_new_game(0)
	GameState.perform_click("atoms")
	check_big(GameState.get_amount("atoms"), BigNumber.one(), "locked resource unchanged")
	check(not GameState.spend_resource("interaction_energy", BigNumber.one()), "cannot overspend")
	GameState.perform_click("interaction_energy")
	check(GameState.spend_resource("interaction_energy", BigNumber.one()))
	check(GameState.get_amount("interaction_energy").is_zero())


func test_load_persists_offline_claim_immediately() -> void:
	SaveManager.start_new_game(2)
	# Pretend the last save happened an hour ago.
	var record := GameState.time_record
	record.last_save_unix -= 3600
	record.offline_claimed_until_unix -= 3600
	record.highest_seen_unix -= 3600
	SaveManager.storage.write_slot(2, {"meta": {}, "game": GameState.to_dict(), "time": record.to_dict()})

	SaveManager.load_slot(2)
	check_eq(GameState.last_offline_result.status, TimeValidator.Status.OK)
	check(GameState.last_offline_result.credited_sec >= 3599, "about an hour credited")

	# Reloading right away must not pay the same hour again.
	SaveManager.load_slot(2)
	check(GameState.last_offline_result.credited_sec <= 1, "interval already claimed")


func test_unknown_ids_from_old_content_are_dropped() -> void:
	SaveManager.start_new_game(0)
	var game := GameState.to_dict()
	(game["resources"] as Dictionary)["removed_resource"] = [5.0, 0]
	(game["unlocked_resources"] as Array).append("removed_resource")
	(game["completed_research"] as Array).append_array(["particle_resonance", "removed_node"])
	SaveManager.storage.write_slot(0, {"meta": {}, "game": game, "time": GameState.time_record.to_dict()})
	SaveManager.load_slot(0)
	check(not GameState.is_resource_unlocked("removed_resource"))
	check_eq(GameState.completed_research, ["particle_resonance"] as Array[String])


func test_slot_listing_and_delete() -> void:
	SaveManager.start_new_game(0)
	var slots := SaveManager.list_slots()
	check_eq(slots.size(), SaveManager.SLOT_COUNT)
	check(slots[0].has_save())
	check_eq(slots[0].era_id, "matter")
	check(not slots[1].has_save())
	SaveManager.delete_slot(0)
	check(not GameState.is_active(), "deleting the active slot closes the game")
	check(not SaveManager.slot_info(0).has_save())
