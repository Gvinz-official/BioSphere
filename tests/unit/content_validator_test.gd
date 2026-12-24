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
