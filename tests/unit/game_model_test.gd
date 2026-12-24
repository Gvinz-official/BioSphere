extends TestCase
## Economy and research rules on a small hand-written content set.


func _content() -> Content:
	return Content.from_raw({
		"eras": [
			{"id": "one", "order": 0, "name_key": "x", "desc_key": "x"},
			{"id": "two", "order": 1, "name_key": "x", "desc_key": "x"},
		],
		"resources": [
			{"id": "energy", "era_id": "one", "name_key": "x", "desc_key": "x", "display_order": 0,
				"base_click": 1, "clickable": true, "unlocked_at_start": true},
			{"id": "ore", "era_id": "two", "name_key": "x", "desc_key": "x", "display_order": 1},
		],
		"research_nodes": [
			_node("tap", "one", [], [{"resource": "energy", "amount": 10}],
				[{"type": "multiply_click", "resource": "energy", "factor": 2}]),
			_node("gen", "one", ["tap"], [{"resource": "energy", "amount": 20}],
				[{"type": "add_production", "resource": "energy", "amount": 2}], {"max_level": 3, "cost_growth": 2.0}),
			_node("boost", "one", ["gen"], [{"resource": "energy", "amount": 5}],
				[{"type": "multiply_production", "resource": "energy", "factor": 3},
				{"type": "click_production_share", "resource": "energy", "share": 0.5},
				{"type": "offline_efficiency_bonus", "amount": 0.25},
				{"type": "offline_cap_bonus", "seconds": 600}]),
			_node("gate", "one", ["tap"], [{"resource": "energy", "amount": 1}],
				[{"type": "unlock_era", "era": "two"}, {"type": "world_flag", "flag": "oceans"},
				{"type": "milestone", "id": "first_life"}], {"category": "key"}),
			_node("mine", "two", ["gate"], [{"resource": "energy", "amount": 1}],
				[{"type": "unlock_resource", "resource": "ore"}, {"type": "add_production", "resource": "ore", "amount": 1}]),
		],
	})


func _node(id: String, era: String, prereqs: Array, costs: Array, effects: Array, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "era_id": era, "category": "upgrade", "costs": costs, "prerequisites": prereqs,
		"effects": effects, "unlocks": [], "display_order": 0, "name_key": "x", "desc_key": "x"}
	d.merge(extra, true)
	return d


func _give(model: GameModel, value: float) -> void:
	model.resources["energy"] = BigNumber.from_float(value)


func test_click_and_click_multiplier() -> void:
	var m := GameModel.new(_content())
	check_big(m.click(), BigNumber.one())
	_give(m, 10)
	check(m.purchase("tap"))
	check(m.amount("energy").is_zero(), "cost deducted")
	check_big(m.click(), BigNumber.from_float(2.0))
	check_eq(m.total_clicks, 2)


func test_prerequisites_lock_nodes() -> void:
	var m := GameModel.new(_content())
	check_eq(m.node_state("gen"), GameModel.NodeState.LOCKED)
	_give(m, 1000)
	check(not m.purchase("gen"), "locked node cannot be bought")
	m.purchase("tap")
	check_eq(m.node_state("gen"), GameModel.NodeState.AVAILABLE)


func test_unaffordable_purchase_changes_nothing() -> void:
	var m := GameModel.new(_content())
	_give(m, 9)
	check(not m.purchase("tap"))
	check_big(m.amount("energy"), BigNumber.from_float(9.0))
	check_eq(m.level("tap"), 0)


func test_repeatable_costs_grow_and_cap() -> void:
	var m := GameModel.new(_content())
	_give(m, 10)
	m.purchase("tap")
	check_big(m.node_cost("gen")[0]["amount"], BigNumber.from_float(20.0))
	_give(m, 1000)
	m.purchase("gen")
	check_big(m.node_cost("gen")[0]["amount"], BigNumber.from_float(40.0), "cost × growth^level")
	m.purchase("gen")
	m.purchase("gen")
	check_eq(m.level("gen"), 3)
	check_eq(m.node_state("gen"), GameModel.NodeState.MAXED)
	check(not m.purchase("gen"))
	check_big(m.rate("energy"), BigNumber.from_float(6.0), "2/s per level")


func test_production_multiplier_tick_and_click_share() -> void:
	var m := GameModel.new(_content())
	_give(m, 10_000)
	m.purchase("tap")
	m.purchase("gen")
	m.purchase("boost")
	check_big(m.rate("energy"), BigNumber.from_float(6.0), "2 × 3")
	var before := m.amount("energy")
	m.tick(10.0)
	check_big(m.amount("energy"), before.add(BigNumber.from_float(60.0)))
	check_big(m.click_gain(), BigNumber.from_float(2.0 + 3.0), "tap ×2 plus 50% of 6/s")


func test_era_unlock_flags_and_milestones() -> void:
	var m := GameModel.new(_content())
	var events: Array[String] = []
	m.era_unlocked.connect(func(id: String) -> void: events.append("era:" + id))
	m.world_flag_added.connect(func(f: String) -> void: events.append("flag:" + f))
	m.milestone_reached.connect(func(id: String) -> void: events.append("ms:" + id))
	check_eq(m.current_era(), "one")
	check_eq(m.node_state("mine"), GameModel.NodeState.LOCKED, "era two not reached")
	_give(m, 100)
	m.purchase("tap")
	m.tick(42.0)
	m.purchase("gate")
	check_eq(m.current_era(), "two")
	check(m.has_flag("oceans"))
	check_eq(events, ["era:two", "flag:oceans", "ms:first_life"] as Array[String])
	check_approx(float(m.milestone_times["first_life"]), 42.0)
	check(not m.is_resource_unlocked("ore"))
	m.purchase("mine")
	check(m.is_resource_unlocked("ore"))


func test_offline_gains_use_efficiency_and_cap() -> void:
	var m := GameModel.new(_content())
	_give(m, 10_000)
	m.purchase("tap")
	m.purchase("gen")
	_give(m, 0)
	var gains := m.apply_offline(100)
	check_big(gains["energy"], BigNumber.from_float(2.0 * 100 * Modifiers.BASE_OFFLINE_EFFICIENCY))
	_give(m, 0)
	gains = m.apply_offline(Modifiers.BASE_OFFLINE_CAP_SEC * 10)
	check_big(gains["energy"], BigNumber.from_float(2.0 * Modifiers.BASE_OFFLINE_CAP_SEC * Modifiers.BASE_OFFLINE_EFFICIENCY), "capped")
	check(m.apply_offline(0).is_empty())
	check(not gains.has("ore"), "locked resources earn nothing")


func test_offline_research_bonuses() -> void:
	var m := GameModel.new(_content())
	_give(m, 10_000)
	m.purchase("tap")
	m.purchase("gen")
	m.purchase("boost")
	check_eq(m.modifiers.offline_cap_sec, Modifiers.BASE_OFFLINE_CAP_SEC + 600)
	check_approx(m.modifiers.offline_efficiency, Modifiers.BASE_OFFLINE_EFFICIENCY + 0.25)


func test_seconds_until_affordable() -> void:
	var m := GameModel.new(_content())
	_give(m, 30)
	m.purchase("tap")
	m.purchase("gen")
	check_approx(m.seconds_until_affordable("gen"), 20.0, "40 needed at 2/s")
	var fresh := GameModel.new(_content())
	check(is_inf(fresh.seconds_until_affordable("tap")), "no production yet")


func test_serialization_roundtrip_and_sanitizing() -> void:
	var m := GameModel.new(_content())
	_give(m, 10_000)
	m.purchase("tap")
	m.purchase("gen")
	m.purchase("gen")
	m.complete_tutorial_step("intro")
	m.tick(5.0)
	var data := JSON.parse_string(JSON.stringify(m.to_dict(), "", true, true)) as Dictionary
	(data["research_levels"] as Dictionary)["gen"] = 99
	(data["research_levels"] as Dictionary)["removed"] = 1
	var restored := GameModel.new(_content())
	restored.load_dict(data)
	check_eq(restored.level("gen"), 3, "level clamped to max")
	check_eq(restored.level("removed"), 0)
	check_eq(restored.tutorial_done, ["intro"] as Array[String])
	check_big(restored.amount("energy"), m.amount("energy"))
	check_approx(restored.play_time_sec, 5.0)
	check_big(restored.rate("energy"), BigNumber.from_float(6.0), "derived state rebuilt")
