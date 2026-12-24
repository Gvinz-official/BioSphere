class_name Modifiers
extends RefCounted
## Aggregated effect of research, meta-progression and territories
## (GDD §8.3–8.4, §7.2, §10).
##
## Rebuilt from scratch whenever any input changes, so effects never drift:
##   production(r) = Σ add_production(r) × multiplier(r)
##   multiplier(r) = Π multiply_production(r) × Π (1 + biome bonus × territories)
##   click(r)      = base_click(r) × Π multiply_click(r) + Σ share(r) × production(r)
##   converters    take a share of the input's production (never its stock):
##                 input loses share × gross(from); output gains
##                 share × gross(from) / ratio × multiplier(to).
## Because converters only divert production, a stockpile can never be
## drained into a dead end (GDD §8.5), and offline progress stays linear.
## Multipliers are plain floats: they compound per level but stay far below
## the double range in authored content. Resource amounts use BigNumber.

## A resource can give at most this share of its production to converters.
const MAX_CONVERTED_SHARE: float = 0.9
## Base offline rules before research (GDD §9.2). TBD by playtesting.
const BASE_OFFLINE_CAP_SEC: int = 2 * 3600
const BASE_OFFLINE_EFFICIENCY: float = 0.5
const MAX_OFFLINE_EFFICIENCY: float = 1.0


class Converter:
	var from: String = ""
	var to: String = ""
	var share: float = 0.0 ## Share of the input's production diverted.
	var ratio: float = 1.0 ## Input consumed per unit of output.


var base_production: Dictionary = {} ## resource id -> BigNumber per second
var production_multiplier: Dictionary = {} ## resource id -> float
var click_multiplier: Dictionary = {} ## resource id -> float
var click_share: Dictionary = {} ## resource id -> float (fraction of production per tap)
var converters: Array[Converter] = []
var cost_multiplier: Dictionary = {} ## era id -> float
var starting_resources: Dictionary = {} ## resource id -> BigNumber
var prestige_gain_multiplier: Dictionary = {} ## prestige id -> float
var unlocked_resources: Dictionary = {} ## resource id -> true
var unlocked_eras: Dictionary = {} ## era id -> true
var unlocked_biomes: Array[String] = [] ## in content order
var world_flags: Dictionary = {} ## flag -> true
var milestones: Dictionary = {} ## milestone id -> true
var discoveries: Dictionary = {} ## encyclopedia entry id -> true
var offline_cap_sec: int = BASE_OFFLINE_CAP_SEC
var offline_efficiency: float = BASE_OFFLINE_EFFICIENCY

var _rates: Dictionary = {} ## resource id -> BigNumber net production per second


## [param levels] research levels, [param meta_levels] meta-node levels,
## [param territories] biome id per opened territory.
static func build(content: Content, levels: Dictionary, meta_levels: Dictionary = {},
		territories: Array[String] = []) -> Modifiers:
	var m := Modifiers.new()
	var eras := content.era_ids()
	if not eras.is_empty():
		m.unlocked_eras[eras[0]] = true
	for id in content.resource_ids():
		var def := content.resource(id)
		if bool(def.get("unlocked_at_start", false)):
			m.unlocked_resources[id] = true

	var biomes := {}
	for node_id: String in levels:
		var level := int(levels[node_id])
		if level > 0 and content.has_node(node_id):
			for effect_v: Variant in content.node(node_id).get("effects", []):
				m._apply(effect_v as Dictionary, level, biomes)
	for meta_id: String in meta_levels:
		var level := int(meta_levels[meta_id])
		if level > 0 and content.has_meta_node(meta_id):
			for effect_v: Variant in content.meta_node(meta_id).get("effects", []):
				m._apply(effect_v as Dictionary, level, biomes)
	for biome_id in content.biome_ids():
		if biomes.has(biome_id):
			m.unlocked_biomes.append(biome_id)

	# Territories multiply the production their biome favours.
	var counts := {}
	for biome_id in territories:
		counts[biome_id] = int(counts.get(biome_id, 0)) + 1
	for biome_id: String in counts:
		var bonus: Variant = content.biome(biome_id).get("bonus", {})
		if typeof(bonus) != TYPE_DICTIONARY:
			continue
		var res := str((bonus as Dictionary).get("resource", ""))
		var per := float((bonus as Dictionary).get("per_territory", 0.0))
		m.production_multiplier[res] = m.multiplier(res) * (1.0 + per * int(counts[biome_id]))

	m.offline_efficiency = minf(m.offline_efficiency, MAX_OFFLINE_EFFICIENCY)
	m._compute_rates()
	return m


func multiplier(resource_id: String) -> float:
	return float(production_multiplier.get(resource_id, 1.0))


## Net production per second, converters included.
func production(resource_id: String) -> BigNumber:
	var v: Variant = _rates.get(resource_id)
	return v if v is BigNumber else BigNumber.zero()


## Share of [param resource_id]'s production that converters take.
func converted_share(resource_id: String) -> float:
	var total := 0.0
	for c in converters:
		if c.from == resource_id:
			total += c.share
	return minf(total, MAX_CONVERTED_SHARE)


func _direct(resource_id: String) -> BigNumber:
	var base: Variant = base_production.get(resource_id)
	if not (base is BigNumber):
		return BigNumber.zero()
	return (base as BigNumber).mul_float(multiplier(resource_id))


## gross(r) = direct(r) + inflow(r); net(r) = gross(r) × (1 - converted share).
## Converter chains are short and acyclic, so a few passes settle them.
func _compute_rates() -> void:
	var gross := {}
	for id: String in base_production:
		gross[id] = _direct(id)
	for c in converters:
		if not gross.has(c.to):
			gross[c.to] = _direct(c.to)
	for _pass in 4:
		var next := {}
		for id: String in gross:
			next[id] = _direct(id)
		for c in converters:
			var source: Variant = gross.get(c.from)
			if not (source is BigNumber):
				continue
			var share := c.share
			var total := converted_share(c.from)
			var raw_total := 0.0
			for other in converters:
				if other.from == c.from:
					raw_total += other.share
			if raw_total > total and raw_total > 0.0:
				share *= total / raw_total
			var inflow := (source as BigNumber).mul_float(share / maxf(c.ratio, 0.0001) * multiplier(c.to))
			next[c.to] = (next.get(c.to, BigNumber.zero()) as BigNumber).add(inflow)
		gross = next
	_rates = {}
	for id: String in gross:
		_rates[id] = (gross[id] as BigNumber).mul_float(1.0 - converted_share(id))


func click_gain(content: Content, resource_id: String) -> BigNumber:
	var base := BigNumber.from_variant(content.resource(resource_id).get("base_click", 0))
	var gain := base.mul_float(float(click_multiplier.get(resource_id, 1.0)))
	var share := float(click_share.get(resource_id, 0.0))
	if share > 0.0:
		gain = gain.add(production(resource_id).mul_float(share))
	return gain


func era_cost_multiplier(era_id: String) -> float:
	return float(cost_multiplier.get(era_id, 1.0))


func _apply(effect: Dictionary, level: int, biomes: Dictionary) -> void:
	var res := str(effect.get("resource", ""))
	match str(effect.get("type", "")):
		"unlock_resource":
			unlocked_resources[res] = true
		"add_production":
			var add := BigNumber.from_variant(effect.get("amount", 0)).mul_float(level)
			var current: Variant = base_production.get(res)
			base_production[res] = add if not (current is BigNumber) else (current as BigNumber).add(add)
		"multiply_production":
			production_multiplier[res] = multiplier(res) * pow(float(effect.get("factor", 1.0)), level)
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
		"discover":
			discoveries[str(effect.get("entry", ""))] = true
		"unlock_biome":
			biomes[str(effect.get("biome", ""))] = true
		"convert":
			var c := Converter.new()
			c.from = str(effect.get("from", ""))
			c.to = str(effect.get("to", ""))
			c.share = float(effect.get("share", 0.0)) * level
			c.ratio = float(effect.get("ratio", 1.0))
			converters.append(c)
		"cost_multiplier":
			var era := str(effect.get("era", ""))
			cost_multiplier[era] = era_cost_multiplier(era) * pow(float(effect.get("factor", 1.0)), level)
		"starting_resource":
			var amount := BigNumber.from_variant(effect.get("amount", 0)).mul_float(level)
			var have: Variant = starting_resources.get(res)
			starting_resources[res] = amount if not (have is BigNumber) else (have as BigNumber).add(amount)
		"prestige_gain":
			var pid := str(effect.get("prestige", ""))
			prestige_gain_multiplier[pid] = float(prestige_gain_multiplier.get(pid, 1.0)) * pow(float(effect.get("factor", 1.0)), level)
		"offline_cap_bonus":
			offline_cap_sec += int(float(effect.get("seconds", 0)) * level)
		"offline_efficiency_bonus":
			offline_efficiency += float(effect.get("amount", 0.0)) * level
