class_name EffectText
extends RefCounted
## Human-readable descriptions of typed effects and costs, built from
## localization templates (no hard-coded text). Needs a [Node] for tr().


static func describe(effect: Dictionary, content: Content, translator: Object, repeatable: bool) -> String:
	var type := str(effect.get("type", ""))
	var template := translator.tr(StringName("effect." + type))
	var res_name := translator.tr(StringName(content.name_key("resource", str(effect.get("resource", "")))))
	var text := ""
	match type:
		"unlock_resource":
			text = template.format({"resource": res_name})
		"add_production":
			text = template.format({"amount": fmt(BigNumber.from_variant(effect.get("amount", 0))), "resource": res_name})
		"multiply_production", "multiply_click":
			text = template.format({"factor": fmt(BigNumber.from_variant(effect.get("factor", 1))), "resource": res_name})
		"click_production_share":
			text = template.format({"percent": fmt(BigNumber.from_float(float(effect.get("share", 0)) * 100.0)), "resource": res_name})
		"unlock_era":
			text = template.format({"era": translator.tr(StringName(content.name_key("era", str(effect.get("era", "")))))})
		"offline_cap_bonus":
			text = template.format({"time": LocalizationManager.format_duration(int(effect.get("seconds", 0)))})
		"offline_efficiency_bonus":
			text = template.format({"percent": fmt(BigNumber.from_float(float(effect.get("amount", 0)) * 100.0))})
		"discover":
			text = template.format({"entry": translator.tr(StringName(content.name_key("entry", str(effect.get("entry", "")))))})
		"unlock_biome":
			text = template.format({"biome": translator.tr(StringName(content.name_key("biome", str(effect.get("biome", "")))))})
		"convert":
			text = template.format({
				"percent": fmt(BigNumber.from_float(float(effect.get("share", 0)) * 100.0)),
				"from": translator.tr(StringName(content.name_key("resource", str(effect.get("from", ""))))),
				"to": translator.tr(StringName(content.name_key("resource", str(effect.get("to", ""))))),
				"ratio": fmt(BigNumber.from_variant(effect.get("ratio", 1))),
			})
		"cost_multiplier":
			text = template.format({
				"era": translator.tr(StringName(content.name_key("era", str(effect.get("era", ""))))),
				"percent": fmt(BigNumber.from_float(roundf((1.0 - float(effect.get("factor", 1))) * 100.0))),
			})
		"starting_resource":
			text = template.format({"amount": fmt(BigNumber.from_variant(effect.get("amount", 0))), "resource": res_name})
		"prestige_gain":
			text = template.format({
				"prestige": translator.tr(StringName(content.name_key("prestige", str(effect.get("prestige", ""))))),
				"factor": fmt(BigNumber.from_variant(effect.get("factor", 1))),
			})
		"colony_max_level":
			text = template.format({"amount": int(effect.get("amount", 0))})
		"colony_growth":
			text = template.format({"factor": fmt(BigNumber.from_variant(effect.get("factor", 1)))})
		"colony_output":
			text = template.format({
				"specialization": translator.tr(StringName(content.name_key("specialization", str(effect.get("specialization", ""))))),
				"factor": fmt(BigNumber.from_variant(effect.get("factor", 1))),
			})
		_:
			text = template
	var scales := type in ["add_production", "multiply_production", "multiply_click",
		"click_production_share", "offline_cap_bonus", "offline_efficiency_bonus", "convert",
		"cost_multiplier", "starting_resource", "prestige_gain", "colony_max_level", "colony_growth",
		"colony_output", "colony_slot"]
	if repeatable and scales:
		text += translator.tr(&"effect.per_level")
	return text


static func fmt(value: BigNumber) -> String:
	return LocalizationManager.format_number(value)
