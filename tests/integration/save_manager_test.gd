extends TestCase
## Exercises SaveManager + GameState end to end against a temporary directory.

const DIR: String = "user://test_saves/integration"
const E: String = "interaction_energy"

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
	check_eq(GameState.current_era_id(), "matter")
	check(GameState.model.is_resource_unlocked(E))
	check(not GameState.model.is_resource_unlocked("atoms"))


func test_progress_save_load_roundtrip() -> void:
	SaveManager.start_new_game(1)
	var m := GameState.model
	for i in 40:
		m.click()
	check(m.purchase("particle_resonance"))
	check(m.purchase("quantum_foam"))
	m.resources[E] = BigNumber.new(3.0, 500)
	m.tick(1.0)
	var expected := m.amount(E)
	check_eq(SaveManager.save_current(), OK)

	GameState.close_game()
	check_eq(GameState.model.level("quantum_foam"), 0, "closing resets the model")

	var result := SaveManager.load_slot(1)
	check_eq(result.status, SaveStorage.LoadStatus.OK)
	check_eq(GameState.active_slot, 1)
	check_eq(GameState.model.level("quantum_foam"), 1)
	check(GameState.model.amount(E).gte(expected), "amount restored (plus offline seconds)")
	check(not GameState.model.rate(E).is_zero(), "production rebuilt from research")


func test_load_grants_offline_production_once() -> void:
	SaveManager.start_new_game(2)
	var m := GameState.model
	m.resources[E] = BigNumber.from_float(100.0)
	m.purchase("particle_resonance")
	m.purchase("quantum_foam")
	m.resources[E] = BigNumber.zero()
	SaveManager.save_current()
	# Pretend the last save happened an hour ago.
	var record := GameState.time_record
	record.last_save_unix -= 3600
	record.offline_claimed_until_unix -= 3600
	record.highest_seen_unix -= 3600
	SaveManager.storage.write_slot(2, {"meta": {}, "game": GameState.to_dict(), "time": record.to_dict()})

	SaveManager.load_slot(2)
	check_eq(GameState.last_offline_result.status, TimeValidator.Status.OK)
	var gain: BigNumber = GameState.last_offline_gains.get(E, BigNumber.zero())
	var expected := 1.5 * 3600.0 * Modifiers.BASE_OFFLINE_EFFICIENCY
	check(absf(gain.to_float() - expected) <= 1.5 * 2.0, "offline energy ≈ %.0f, got %s" % [expected, gain])

	# Reloading right away must not pay the same hour again.
	SaveManager.load_slot(2)
	var again: BigNumber = GameState.last_offline_gains.get(E, BigNumber.zero())
	check(again.to_float() <= 1.5 * 2.0, "interval already claimed")


func test_migrates_stage0_save_file() -> void:
	var v1_storage := SaveStorage.new(DIR, SaveMigrator.new(1))
	v1_storage.write_slot(0, {
		"meta": {"era_id": "matter"},
		"game": {"total_play_time_sec": 30.0, "resources": {E: [5.0, 1]},
			"completed_research": ["particle_resonance"], "unlocked_resources": [E]},
		"time": {},
	})
	var result := SaveManager.load_slot(0)
	check(result.is_success())
	check_eq(result.schema_version, 1)
	check_eq(GameState.model.level("particle_resonance"), 1)
	check_big(GameState.model.amount(E), BigNumber.from_float(50.0))
	var reread := SaveManager.storage.read_slot(0)
	check_eq(reread.schema_version, SaveMigrations.CURRENT_SCHEMA_VERSION, "rewritten in the new format")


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


func test_resume_from_background_credits_offline_time_once() -> void:
	SaveManager.start_new_game(3)
	var m := GameState.model
	m.resources[E] = BigNumber.from_float(100.0)
	m.purchase("particle_resonance")
	m.purchase("quantum_foam")
	m.resources[E] = BigNumber.zero()
	SaveManager.save_current()
	# The app went to the background half an hour ago.
	var record := GameState.time_record
	record.last_save_unix -= 1800
	record.offline_claimed_until_unix -= 1800
	record.highest_seen_unix -= 1800
	var notices: Array[int] = []
	var on_credit := func() -> void: notices.append(1)
	SaveManager.offline_credited.connect(on_credit)
	SaveManager.resume_from_background()
	check_eq(GameState.last_offline_result.status, TimeValidator.Status.OK)
	var gain: BigNumber = GameState.last_offline_gains.get(E, BigNumber.zero())
	var expected := 1.5 * 1800.0 * Modifiers.BASE_OFFLINE_EFFICIENCY
	check(absf(gain.to_float() - expected) <= 1.5 * 2.0, "offline energy ≈ %.0f, got %s" % [expected, gain])
	check_eq(notices.size(), 1, "the screen is told to show the notice")
	# Resuming again right away pays nothing more.
	SaveManager.resume_from_background()
	var again: BigNumber = GameState.last_offline_gains.get(E, BigNumber.zero())
	check(again.to_float() <= 1.5 * 2.0, "interval already claimed")
	SaveManager.offline_credited.disconnect(on_credit)
