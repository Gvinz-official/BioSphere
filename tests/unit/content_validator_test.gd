extends TestCase


func _valid() -> Dictionary:
	return {
		"eras": [{"id": "matter", "order": 0, "name_key": "e.n", "desc_key": "e.d"}],
		"resources": [{"id": "energy", "era_id": "matter", "name_key": "r.n", "desc_key": "r.d", "display_order": 0, "clickable": true}],
		"research_nodes": [
			_node("a", [], ["b"]),
			_node("b", ["a"]),
		],
	}


func _node(id: String, prereqs: Array, unlocks: Array = []) -> Dictionary:
	return {
		"id": id, "era_id": "matter", "category": "upgrade",
		"costs": [{"resource": "energy", "amount": 10}],
		"prerequisites": prereqs,
		"effects": [{"type": "multiply_click", "resource": "energy", "factor": 2}],
		"unlocks": unlocks, "display_order": 0, "name_key": "n.n", "desc_key": "n.d",
	}


func _has_error(errors: PackedStringArray, fragment: String) -> bool:
	for e in errors:
		if e.contains(fragment):
			return true
	return false


func test_valid_content_has_no_errors() -> void:
	var errors := ContentValidator.validate(_valid())
	check(errors.is_empty(), "; ".join(errors))


func test_duplicate_ids() -> void:
	var c := _valid()
	(c["research_nodes"] as Array).append(_node("a", []))
	check(_has_error(ContentValidator.validate(c), "duplicate research node ID 'a'"))


func test_missing_field_and_bad_id() -> void:
	var c := _valid()
	var node: Dictionary = c["research_nodes"][0]
	node.erase("effects")
	node["id"] = "Bad-Id"
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "missing field 'effects'"), "; ".join(errors))
	check(_has_error(errors, "lower_snake_case"), "; ".join(errors))


func test_unknown_references() -> void:
	var c := _valid()
	var node: Dictionary = c["research_nodes"][1]
	node["prerequisites"] = ["ghost"]
	node["era_id"] = "nowhere"
	node["costs"] = [{"resource": "unobtainium", "amount": 5}]
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "unknown node 'ghost'"))
	check(_has_error(errors, "unknown era 'nowhere'"))
	check(_has_error(errors, "unknown resource 'unobtainium'"))


func test_effect_validation() -> void:
	var c := _valid()
	var node: Dictionary = c["research_nodes"][0]
	node["effects"] = [
		{"type": "run_script", "code": "OS.execute()"},
		{"type": "add_production", "resource": "energy"},
		{"type": "multiply_production", "resource": "energy", "factor": "lots"},
	]
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "unknown effect type 'run_script'"))
	check(_has_error(errors, "missing 'amount'"))
	check(_has_error(errors, "must be numeric"))


func test_non_positive_cost() -> void:
	var c := _valid()
	(c["research_nodes"][0] as Dictionary)["costs"] = [{"resource": "energy", "amount": 0}]
	check(_has_error(ContentValidator.validate(c), "must be positive"))


func test_prerequisite_cycle() -> void:
	var c := _valid()
	(c["research_nodes"][0] as Dictionary)["prerequisites"] = ["b"]
	check(_has_error(ContentValidator.validate(c), "cycle"))


func test_unlocks_must_mirror_prerequisites() -> void:
	var c := _valid()
	(c["research_nodes"][0] as Dictionary)["unlocks"] = []
	check(_has_error(ContentValidator.validate(c), "does not list it in unlocks"))


func test_stage1_fields_and_effects() -> void:
	var c := _valid()
	var node: Dictionary = c["research_nodes"][0]
	node["max_level"] = 0
	node["cost_growth"] = 0.5
	node["position"] = [1]
	node["effects"] = [{"type": "world_flag", "flag": "volcano_party"}, {"type": "milestone", "id": "Bad Id"}]
	var errors := ContentValidator.validate(c)
	for fragment: String in ["max_level", "cost_growth", "position", "unknown world flag", "lower_snake_case"]:
		check(_has_error(errors, fragment), "expected error about " + fragment)


func test_tutorial_conditions_validated() -> void:
	var c := _valid()
	c["tutorial_steps"] = [
		{"id": "ok", "text_key": "t", "show_when": {"type": "always"}, "complete_when": {"type": "research_level", "node": "a", "level": 1}},
		{"id": "bad", "text_key": "t", "show_when": {"type": "telepathy"}, "complete_when": {"type": "research_level", "node": "ghost", "level": 1}},
	]
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "unknown condition 'telepathy'"))
	check(_has_error(errors, "unknown node 'ghost'"))
	check(not _has_error(errors, "tutorial step 'ok'"))


func test_localization_check() -> void:
	var errors := ContentValidator.validate_localization(_valid(), {"e.n": "x"}, "en")
	check(_has_error(errors, "'e.d'"))
	check(not _has_error(errors, "'e.n'"))


func test_shipped_content_is_valid_and_localized() -> void:
	var content := ContentLoader.load_all()
	var errors := ContentValidator.validate(content)
	check(errors.is_empty(), "; ".join(errors))
	for code in SettingsManager.SUPPORTED_LOCALES:
		var loc_errors := ContentValidator.validate_localization(content, LocalizationManager.load_table(code), code)
		check(loc_errors.is_empty(), "; ".join(loc_errors))


func test_stage2_content_rules() -> void:
	var c := _valid()
	(c["resources"] as Array).append({"id": "gold", "era_id": "matter", "name_key": "r.n", "desc_key": "r.d",
		"display_order": 1})
	var a: Dictionary = c["research_nodes"][0]
	a["effects"] = [
		{"type": "discover", "entry": "ghost_entry"},
		{"type": "unlock_biome", "biome": "ghost_biome"},
		{"type": "convert", "from": "energy", "to": "gold", "share": 0.5},
		{"type": "starting_resource", "resource": "energy", "amount": 1},
	]
	c["encyclopedia"] = [{"id": "orphan", "category": "dragons", "era_id": "matter", "name_key": "x", "desc_key": "x"}]
	c["prestige"] = [{"id": "evo", "currency": "gold", "unlock_milestone": "never", "reset_eras": [],
		"gain": {"resource": "energy", "divisor": 0, "exponent": 2}, "name_key": "x", "desc_key": "x"}]
	c["meta_nodes"] = [{"id": "m", "prestige": "evo", "costs": [{"resource": "gold", "amount": 1}],
		"prerequisites": [], "unlocks": [], "display_order": 0, "name_key": "x", "desc_key": "x",
		"effects": [{"type": "world_flag", "flag": "oceans"}]}]
	var errors := ContentValidator.validate(c)
	for fragment: String in [
		"unknown encyclopedia entry 'ghost_entry'", "unknown biome 'ghost_biome'", "effect 'convert' missing 'ratio'",
		"'starting_resource' is only allowed on meta nodes", "unknown category 'dragons'",
		"'orphan': no research node discovers it", "must be a persistent resource", "milestone 'never'",
		"gain.divisor must be positive", "gain.exponent must be in (0, 1]", "reset_eras must be a non-empty array",
		"'world_flag' is only allowed on research nodes",
	]:
		check(_has_error(errors, fragment), "expected error containing '%s' in: %s" % [fragment, "; ".join(errors)])


func test_exclusive_groups_and_any_prerequisites() -> void:
	var c := _valid()
	var nodes: Array = c["research_nodes"]
	nodes[0]["unlocks"] = ["b", "x", "y"]
	nodes.append_array([_node("x", ["a"], ["both"]), _node("y", ["a"], ["both", "any"])])
	nodes[2]["exclusive_group"] = "path"
	nodes[3]["exclusive_group"] = "path"
	nodes.append(_node("both", ["x", "y"]))
	var any := _node("any", [])
	any["prerequisites_any"] = ["y"]
	nodes.append(any)
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "requires two paths of exclusive group 'path'"), "; ".join(errors))
	check(not _has_error(errors, "'any'"), "prerequisites_any counts for unlocks: " + "; ".join(errors))
	any["prerequisites_any"] = ["y", "x"]
	check(_has_error(ContentValidator.validate(c), "does not list it in unlocks"), "x must list 'any' too")


func test_stage3_planets_colonies_and_prestige_tables() -> void:
	var c := _valid()
	c["colony_specializations"] = [
		{"id": "mine", "name_key": "x", "desc_key": "x", "color": [1, 0, 0], "produces": [{"resource": "ghost", "amount": 1}]},
		{"id": "idle", "name_key": "x", "desc_key": "x", "color": [1, 0, 0]},
	]
	c["planets"] = [
		{"id": "home", "order": 0, "name_key": "x", "desc_key": "x", "unlock_milestone": "nowhere",
			"effects": [{"type": "unlock_era", "era": "x"}], "visual": {"ocean_color": [0, 0, 1]}},
	]
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "uses unknown resource 'ghost'"), str(errors))
	check(_has_error(errors, "colony specialization 'idle' has no effect"), str(errors))
	check(_has_error(errors, "planet 'home': no research node grants milestone 'nowhere'"), str(errors))
	check(_has_error(errors, "is not allowed on planets"), str(errors))
	check(_has_error(errors, "visual.land_color must be [r, g, b]"), str(errors))
	check(_has_error(errors, "the starting planet must not need a milestone"), str(errors))


func test_achievements_and_planet_resets_validated() -> void:
	var c := _valid()
	c["achievements"] = [
		{"id": "bad_tiers", "name_key": "x", "desc_key": "x", "condition": {"type": "clicks"}, "tiers": [5, 3]},
		{"id": "bad_cond", "name_key": "x", "desc_key": "x", "condition": {"type": "dance"}, "tiers": [1]},
		{"id": "bad_ref", "name_key": "x", "desc_key": "x", "condition": {"type": "research_level", "node": "ghost"}, "tiers": [1]},
		{"id": "bad_milestone", "name_key": "x", "desc_key": "x", "condition": {"type": "milestone", "id": "nowhere"}, "tiers": [1]},
	]
	c["resources"].append({"id": "pts", "era_id": "matter", "name_key": "x", "desc_key": "x", "display_order": 1, "persistent": true})
	c["prestige"] = [{"id": "both", "currency": "pts", "unlock_milestone": "m", "gain": {"resource": "energy", "divisor": 1, "exponent": 0.5},
		"reset_eras": ["matter"], "changes_planet": true, "resets_planet": true, "name_key": "x", "desc_key": "x"}]
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "achievement 'bad_tiers': tiers must be positive and increasing"), str(errors))
	check(_has_error(errors, "achievement 'bad_cond': unknown condition 'dance'"), str(errors))
	check(_has_error(errors, "unknown node 'ghost'"), str(errors))
	check(_has_error(errors, "achievement 'bad_milestone': no research node grants milestone 'nowhere'"), str(errors))
	check(_has_error(errors, "changes_planet and resets_planet exclude each other"), str(errors))


func test_generator_templates_validated() -> void:
	var c := _valid()
	c["planets"] = [
		{"id": "home", "order": 0, "name_key": "x", "desc_key": "x", "effects": [],
			"visual": {"ocean_color": [0, 0, 1], "land_color": [0, 1, 0], "atmosphere_color": [1, 1, 1]}},
		{"id": "odd", "order": 1, "name_key": "x", "desc_key": "x", "effects": [],
			"visual": {"ocean_color": [0, 0, 1], "land_color": [0, 1, 0], "atmosphere_color": [1, 1, 1]},
			"generator": {"depth_milestone": "nowhere", "bonus_pool": [{"resource": "energy", "min": 0.5, "max": 2}],
				"penalty_pool": [{"resource": "ghost", "min": 0.5, "max": 0.8}], "bonus_count": [3, 1],
				"penalty_count": [1, 2], "sea_level": [0, 0], "penalty_floor": 1.5, "palettes": []}},
	]
	var errors := ContentValidator.validate(c)
	check(_has_error(errors, "generator.depth_milestone"), str(errors))
	check(_has_error(errors, "generator.bonus_pool 'energy' has an invalid factor range"), str(errors))
	check(_has_error(errors, "unknown resource 'ghost'"), str(errors))
	check(_has_error(errors, "generator.bonus_count must be [min, max]"), str(errors))
	check(_has_error(errors, "generator.penalty_floor"), str(errors))
	check(_has_error(errors, "generator.palettes"), str(errors))



func test_unknown_music_mood() -> void:
	var c := _valid()
	((c["eras"] as Array)[0] as Dictionary)["music"] = "polka"
	check(_has_error(ContentValidator.validate(c), "unknown music mood 'polka'"))
	((c["eras"] as Array)[0] as Dictionary)["music"] = "cosmos"
	check(ContentValidator.validate(c).is_empty(), "a known mood is accepted")
