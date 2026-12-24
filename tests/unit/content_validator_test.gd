extends TestCase


func _valid() -> Dictionary:
	return {
		"eras": [{"id": "matter", "order": 0, "name_key": "e.n", "desc_key": "e.d"}],
		"resources": [{"id": "energy", "era_id": "matter", "name_key": "r.n", "desc_key": "r.d", "display_order": 0}],
		"research_nodes": [
			_node("a", []),
			_node("b", ["a"]),
		],
	}


func _node(id: String, prereqs: Array) -> Dictionary:
	return {
		"id": id, "era_id": "matter", "category": "upgrade",
		"costs": [{"resource": "energy", "amount": 10}],
		"prerequisites": prereqs,
		"effects": [{"type": "multiply_click", "resource": "energy", "factor": 2}],
		"unlocks": [], "display_order": 0, "name_key": "n.n", "desc_key": "n.d",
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


func test_localization_check() -> void:
	var errors := ContentValidator.validate_localization(_valid(), {"e.n": "x"}, "en")
	check(_has_error(errors, "'e.d'"))
	check(not _has_error(errors, "'e.n'"))


func test_shipped_content_is_valid_and_localized() -> void:
	var content := ContentDB.load_all()
	var errors := ContentValidator.validate(content)
	check(errors.is_empty(), "; ".join(errors))
	for code in SettingsManager.SUPPORTED_LOCALES:
		var loc_errors := ContentValidator.validate_localization(content, LocalizationManager.load_table(code), code)
		check(loc_errors.is_empty(), "; ".join(loc_errors))
