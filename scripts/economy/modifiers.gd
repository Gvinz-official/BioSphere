class_name Modifiers
extends RefCounted
## Aggregated effect of all researched nodes (GDD §8.3–8.4).
##
## Rebuilt from scratch whenever research changes, so effects never drift:
##   production(r) = Σ add_production(r) × Π multiply_production(r)
##   click(r)      = base_click(r) × Π multiply_click(r) + Σ share(r) × production(r)
## Multipliers are plain floats: they compound per level but stay far below
## the double range in authored content. Resource amounts use BigNumber.

## Base offline rules before research (GDD §9.2). TBD by playtesting.
const BASE_OFFLINE_CAP_SEC: int = 2 * 3600
const BASE_OFFLINE_EFFICIENCY: float = 0.5
const MAX_OFFLINE_EFFICIENCY: float = 1.0

var base_production: Dictionary = {} ## resource id -> BigNumber per second
var production_multiplier: Dictionary = {} ## resource id -> float
var click_multiplier: Dictionary = {} ## resource id -> float
var click_share: Dictionary = {} ## resource id -> float (fraction of production per tap)
var unlocked_resources: Dictionary = {} ## resource id -> true
var unlocked_eras: Dictionary = {} ## era id -> true
var world_flags: Dictionary = {} ## flag -> true
var milestones: Dictionary = {} ## milestone id -> true
var offline_cap_sec: int = BASE_OFFLINE_CAP_SEC
var offline_efficiency: float = BASE_OFFLINE_EFFICIENCY


static func build(content: Content, levels: Dictionary) -> Modifiers:
	var m := Modifiers.new()
	var eras := content.era_ids()
	if not eras.is_empty():
		m.unlocked_eras[eras[0]] = true
	for id in content.resource_ids():
		if bool(content.resource(id).get("unlocked_at_start", false)):
			m.unlocked_resources[id] = true

	for node_id: String in levels:
		var level := int(levels[node_id])
		if level <= 0 or not content.has_node(node_id):
			continue
		for effect_v: Variant in content.node(node_id).get("effects", []):
			m._apply(effect_v as Dictionary, level)
	m.offline_efficiency = minf(m.offline_efficiency, MAX_OFFLINE_EFFICIENCY)
	return m


func production(resource_id: String) -> BigNumber:
	var base: Variant = base_production.get(resource_id)
	if not (base is BigNumber):
		return BigNumber.zero()
	return (base as BigNumber).mul_float(float(production_multiplier.get(resource_id, 1.0)))


func click_gain(content: Content, resource_id: String) -> BigNumber:
	var base := BigNumber.from_variant(content.resource(resource_id).get("base_click", 0))
	var gain := base.mul_float(float(click_multiplier.get(resource_id, 1.0)))
	var share := float(click_share.get(resource_id, 0.0))
	if share > 0.0:
		gain = gain.add(production(resource_id).mul_float(share))
	return gain


func _apply(effect: Dictionary, level: int) -> void:
	var res := str(effect.get("resource", ""))
	match str(effect.get("type", "")):
		"unlock_resource":
			unlocked_resources[res] = true
		"add_production":
			var add := BigNumber.from_variant(effect.get("amount", 0)).mul_float(level)
			var current: Variant = base_production.get(res)
			base_production[res] = add if not (current is BigNumber) else (current as BigNumber).add(add)
		"multiply_production":
			production_multiplier[res] = float(production_multiplier.get(res, 1.0)) * pow(float(effect.get("factor", 1.0)), level)
		"multiply_click":
			click_multiplier[res] = float(click_multiplier.get(res, 1.0)) * pow(float(effect.get("factor", 1.0)), level)
		"click_production_share":
			click_share[res] = float(click_share.get(res, 0.0)) + float(effect.get("share", 0.0)) * level
		"unlock_era":
			unlocked_eras[str(effect.get("era", ""))] = true
		"world_flag":
			world_flags[str(effect.get("flag", ""))] = true
		"milestone":
			milestones[str(effect.get("id", ""))] = true
		"offline_cap_bonus":
			offline_cap_sec += int(float(effect.get("seconds", 0)) * level)
		"offline_efficiency_bonus":
			offline_efficiency += float(effect.get("amount", 0.0)) * level
