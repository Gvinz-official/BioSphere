class_name GameModel
extends RefCounted
## Complete playthrough simulation without engine dependencies (GDD §16.3).
##
## Owns resources, research and meta levels, territories, colonies, the
## current planet, the encyclopedia and milestones; derives everything else (rates, unlocks, eras, world
## flags) through [Modifiers]. GameState wraps one instance for the running
## game; tests and the balance simulator create their own.
##
## Two lifetimes of state:
## - run state, cleared by a prestige reset for the eras it covers
##   (resources and research of those eras, territories, colonies, run totals);
## - persistent state (GDD §10.4): encyclopedia, milestones, tutorial,
##   statistics, and the meta levels and currencies of every prestige except
##   those a prestige's data table explicitly resets ("reset_meta",
##   "reset_currencies"). The planet changes only through a prestige whose
##   table says "changes_planet".

signal ticked ## Resources changed through production (batched per tick).
signal resources_changed ## Resources changed through a click, purchase, offline gain or reset.
signal research_completed(node_id: String, level: int)
signal meta_purchased(node_id: String, level: int)
signal era_unlocked(era_id: String)
signal world_flag_added(flag: String)
signal milestone_reached(milestone_id: String)
signal entry_discovered(entry_id: String)
signal territory_opened(index: int, biome_id: String)
signal prestige_performed(prestige_id: String, gained: BigNumber)
signal colony_founded(index: int)
signal colony_grew(index: int, level: int)
signal colonies_changed ## Specialization changed or colonies were cleared.
signal achievement_unlocked(achievement_id: String, tier: int)

## Achievements are re-checked at most this often while time passes.
const ACHIEVEMENT_CHECK_SEC: float = 1.0

enum NodeState { LOCKED, AVAILABLE, MAXED, EXCLUDED }

var content: Content
var resources: Dictionary = {} ## id -> BigNumber
var levels: Dictionary = {} ## research node id -> int
var meta_levels: Dictionary = {} ## meta node id -> int (persistent)
var territories: Array[String] = [] ## biome id per opened territory
var colonies: Array[Dictionary] = [] ## {spec: String, level: int, progress: float}
var planet_id: String = ""
var visited_planets: Array[String] = [] ## planets ever played (persistent)
## Where each species was met (persistent): species id -> {planet id -> [seed,
## depth]}, both 0 on authored planets. See [SpeciesVariants].
var species_worlds: Dictionary = {}
## Procedural worlds (GDD §12.2–12.3): the current world's seed and the depth
## it was generated at (run state), the seed offered next and the world depth
## reached so far (both persistent; no reset clears them).
var world_seed: int = 0
var world_seed_depth: int = 0
var world_generator_version: int = PlanetGenerator.GENERATOR_VERSION
var next_world_seed: int = 1
var world_depth: int = 0
var _planet_def: Dictionary = {}
var _planet_def_key: String = ""
var achievements: Dictionary = {} ## achievement id -> highest tier reached (persistent)
var _achievement_timer: float = 0.0
var produced: Dictionary = {} ## id -> BigNumber produced this run
var discovered: Array[String] = [] ## encyclopedia entries (persistent)
var prestige_counts: Dictionary = {} ## prestige id -> int (persistent)
var tutorial_done: Array[String] = []
var milestone_times: Dictionary = {} ## milestone id -> play time (sec) when first reached
var total_clicks: int = 0
var play_time_sec: float = 0.0
var run_time_sec: float = 0.0
var modifiers: Modifiers


func _init(p_content: Content) -> void:
	content = p_content
	reset()


## A brand-new game: clears everything, persistent state included.
func reset() -> void:
	resources = {}
	levels = {}
	meta_levels = {}
	territories = []
	colonies = []
	planet_id = content.starting_planet_id()
	visited_planets = []
	if not planet_id.is_empty():
		visited_planets.append(planet_id)
	world_seed = 0
	world_seed_depth = 0
	world_generator_version = PlanetGenerator.GENERATOR_VERSION
	next_world_seed = roll_world_seed()
	world_depth = 0
	achievements = {}
	species_worlds = {}
	produced = {}
	discovered = []
	prestige_counts = {}
	tutorial_done = []
	milestone_times = {}
	total_clicks = 0
	play_time_sec = 0.0
	run_time_sec = 0.0
	modifiers = Modifiers.build(content, {}, {}, [], planet_id, [], current_planet_def())
	for id in content.resource_ids():
		resources[id] = _starting_amount(id)
	_rebuild()
	_sync_discoveries()


# --- Queries -------------------------------------------------------------------

func amount(id: String) -> BigNumber:
	var v: Variant = resources.get(id)
	return v if v is BigNumber else BigNumber.zero()


## Net production per second, converters included.
func rate(id: String) -> BigNumber:
	return modifiers.production(id)


## Net change per second (converters are part of the rate).
func net_rate(id: String) -> BigNumber:
	return rate(id)


func produced_total(id: String) -> BigNumber:
	var v: Variant = produced.get(id)
	return v if v is BigNumber else BigNumber.zero()


func click_gain() -> BigNumber:
	return modifiers.click_gain(content, content.click_resource_id())


func level(node_id: String) -> int:
	return int(levels.get(node_id, 0))


func meta_level(node_id: String) -> int:
	return int(meta_levels.get(node_id, 0))


func max_level(node_id: String) -> int:
	return maxi(int(content.node(node_id).get("max_level", 1)), 1)


func meta_max_level(node_id: String) -> int:
	return maxi(int(content.meta_node(node_id).get("max_level", 1)), 1)


## A prestige currency shows up once its prestige was performed or some is held.
func is_resource_unlocked(id: String) -> bool:
	if bool(content.resource(id).get("persistent", false)):
		for pid in content.prestige_ids():
			if str(content.prestige(pid).get("currency", "")) == id and int(prestige_counts.get(pid, 0)) > 0:
				return true
		return amount(id).gt(BigNumber.zero())
	return modifiers.unlocked_resources.has(id)


func is_era_unlocked(era_id: String) -> bool:
	return modifiers.unlocked_eras.has(era_id)


func has_flag(flag: String) -> bool:
	return modifiers.world_flags.has(flag)


func is_discovered(entry_id: String) -> bool:
	return discovered.has(entry_id)


## The most advanced unlocked era.
func current_era() -> String:
	var current := ""
	for id in content.era_ids():
		if is_era_unlocked(id):
			current = id
	return current


func unlocked_resource_ids() -> Array[String]:
	var out: Array[String] = []
	for id in content.resource_ids():
		if is_resource_unlocked(id):
			out.append(id)
	return out


func node_state(node_id: String) -> NodeState:
	var def := content.node(node_id)
	if def.is_empty() or not is_era_unlocked(str(def.get("era_id", ""))):
		return NodeState.LOCKED
	var group := str(def.get("exclusive_group", ""))
	if not group.is_empty() and level(node_id) == 0:
		for other in content.nodes_in_era(str(def.get("era_id", ""))):
			if other != node_id and level(other) > 0 and str(content.node(other).get("exclusive_group", "")) == group:
				return NodeState.EXCLUDED
	if not _prerequisites_met(def, levels):
		return NodeState.LOCKED
	if level(node_id) >= max_level(node_id):
		return NodeState.MAXED
	return NodeState.AVAILABLE


## Costs of the next level: [{resource: String, amount: BigNumber}].
## cost = base × growth^level × era cost multiplier (GDD §8.4).
func node_cost(node_id: String) -> Array[Dictionary]:
	var def := content.node(node_id)
	var factor := pow(float(def.get("cost_growth", 1.0)), level(node_id))
	factor *= modifiers.era_cost_multiplier(str(def.get("era_id", "")))
	return _costs(def, factor)


func can_afford(node_id: String) -> bool:
	return _affordable(node_cost(node_id))


func can_purchase(node_id: String) -> bool:
	return node_state(node_id) == NodeState.AVAILABLE and can_afford(node_id)


## Seconds until the next level becomes affordable at current net rates;
## INF if some cost resource is not growing.
func seconds_until_affordable(node_id: String) -> float:
	var worst := 0.0
	for cost in node_cost(node_id):
		var missing: BigNumber = (cost["amount"] as BigNumber).sub(amount(cost["resource"]))
		if missing.is_negative() or missing.is_zero():
			continue
		var r := net_rate(cost["resource"])
		if r.is_zero() or r.is_negative():
			return INF
		worst = maxf(worst, missing.div(r).to_float())
	return worst


# --- Planets and colonies (GDD §7.4–7.5) -----------------------------------------

## A planet is open once its unlock milestone was ever reached and enough
## different planets were played ("unlock_visited"); the first planet needs
## neither.
func is_planet_unlocked(id: String) -> bool:
	var def := content.planet(id)
	if def.is_empty():
		return false
	var milestone := str(def.get("unlock_milestone", ""))
	if not milestone.is_empty() and not milestone_times.has(milestone):
		return false
	return visited_planets.size() >= int(def.get("unlock_visited", 0))


# --- Achievements (GDD §11.2) ------------------------------------------------------

func achievement_tier(id: String) -> int:
	return int(achievements.get(id, 0))


func achievement_progress(id: String) -> float:
	return Achievements.value(self, content.achievement(id).get("condition", {}))


## Records newly reached tiers; tiers never go down, even after a reset.
func check_achievements(emit: bool = true) -> void:
	for id in content.achievement_ids():
		var def := content.achievement(id)
		var tier := Achievements.tier_for(def, Achievements.value(self, def.get("condition", {})))
		if tier > achievement_tier(id):
			achievements[id] = tier
			if emit:
				achievement_unlocked.emit(id, tier)


## The definition of the planet being played: authored as it is, or a
## procedural template generated from the current seed and depth.
func current_planet_def() -> Dictionary:
	var key := "%s:%d:%d" % [planet_id, world_seed, world_seed_depth]
	if key != _planet_def_key:
		_planet_def_key = key
		_planet_def = PlanetGenerator.generate(content.planet(planet_id), world_seed, world_seed_depth)
	return _planet_def


func is_procedural(id: String) -> bool:
	return PlanetGenerator.is_template(content.planet(id))


## The world a procedural template would give for [param seed] at the current depth.
func preview_world(id: String, seed: int) -> Dictionary:
	return PlanetGenerator.generate(content.planet(id), seed, world_depth)


func roll_world_seed() -> int:
	return randi_range(0, PlanetGenerator.MAX_SEED)


func set_next_world_seed(seed: int) -> void:
	next_world_seed = PlanetGenerator.clamp_seed(seed)


## Reward factor for the world depth reached ("depth_bonus" per depth level).
func prestige_depth_factor(prestige_id: String) -> float:
	return 1.0 + float(content.prestige(prestige_id).get("depth_bonus", 0.0)) * world_depth


func prestige_multiplier(prestige_id: String) -> float:
	return float(modifiers.prestige_gain_multiplier.get(prestige_id, 1.0)) * prestige_depth_factor(prestige_id)


func _build_modifiers() -> Modifiers:
	return Modifiers.build(content, levels, meta_levels, territories, planet_id, colonies, current_planet_def())


func unlocked_planet_ids() -> Array[String]:
	var out: Array[String] = []
	for id in content.planet_ids():
		if is_planet_unlocked(id):
			out.append(id)
	return out


func colony_count() -> int:
	return colonies.size()


func colony_spec(index: int) -> String:
	return str(colonies[index].get("spec", "")) if index >= 0 and index < colonies.size() else ""


func colony_level(index: int) -> int:
	return int(colonies[index].get("level", 0)) if index >= 0 and index < colonies.size() else 0


## Progress toward the next level in [0, 1).
func colony_progress(index: int) -> float:
	return float(colonies[index].get("progress", 0.0)) if index >= 0 and index < colonies.size() else 0.0


func colony_at_max(index: int) -> bool:
	return colony_level(index) >= modifiers.colony_max_level


## Changing a specialization is free; the colony keeps its level (GDD §7.5).
func set_colony_specialization(index: int, spec_id: String) -> bool:
	if index < 0 or index >= colonies.size() or content.specialization(spec_id).is_empty():
		return false
	if colony_spec(index) == spec_id:
		return false
	colonies[index]["spec"] = spec_id
	_rebuild()
	colonies_changed.emit()
	resources_changed.emit()
	return true


# --- Meta-progression ------------------------------------------------------------

func meta_state(node_id: String) -> NodeState:
	var def := content.meta_node(node_id)
	if def.is_empty() or not _prerequisites_met(def, meta_levels):
		return NodeState.LOCKED
	if meta_level(node_id) >= meta_max_level(node_id):
		return NodeState.MAXED
	return NodeState.AVAILABLE


func meta_cost(node_id: String) -> Array[Dictionary]:
	var def := content.meta_node(node_id)
	return _costs(def, pow(float(def.get("cost_growth", 1.0)), meta_level(node_id)))


func can_purchase_meta(node_id: String) -> bool:
	return meta_state(node_id) == NodeState.AVAILABLE and _affordable(meta_cost(node_id))


func purchase_meta(node_id: String) -> bool:
	if not can_purchase_meta(node_id):
		return false
	_pay(meta_cost(node_id))
	meta_levels[node_id] = meta_level(node_id) + 1
	var before := modifiers
	_rebuild()
	resources_changed.emit()
	meta_purchased.emit(node_id, meta_level(node_id))
	_emit_unlock_changes(before)
	return true


# --- Prestige (GDD §10) ----------------------------------------------------------

## True once the prestige's unlock milestone has ever been reached.
func is_prestige_unlocked(prestige_id: String) -> bool:
	var def := content.prestige(prestige_id)
	return not def.is_empty() and milestone_times.has(str(def.get("unlock_milestone", "")))


## Currency a reset would grant now (GDD §10.5, decided by the owner):
## floor(((produced this run / divisor) ^ exponent + milestone bonus) × gain multiplier),
## where the milestone bonus sums the points of every milestone reached in
## this run (milestones are derived from the run's research).
func prestige_gain(prestige_id: String) -> BigNumber:
	var gain_v: Variant = content.prestige(prestige_id).get("gain", {})
	if typeof(gain_v) != TYPE_DICTIONARY:
		return BigNumber.zero()
	var value := prestige_production_part(prestige_id).add(BigNumber.from_float(prestige_milestone_bonus(prestige_id)))
	value = value.mul_float(prestige_multiplier(prestige_id))
	if value.exponent < 15:
		return BigNumber.from_float(floorf(value.to_float()))
	return value


## (produced this run / divisor) ^ exponent, before multipliers; zero below one divisor.
func prestige_production_part(prestige_id: String) -> BigNumber:
	var gain_v: Variant = content.prestige(prestige_id).get("gain", {})
	if typeof(gain_v) != TYPE_DICTIONARY:
		return BigNumber.zero()
	var gain: Dictionary = gain_v
	var base := produced_total(str(gain.get("resource", ""))).div(BigNumber.from_variant(gain.get("divisor", 1)))
	if base.lt(BigNumber.one()):
		return BigNumber.zero()
	return base.pow_float(float(gain.get("exponent", 0.5)))


## Points for milestones reached in this run, before multipliers.
func prestige_milestone_bonus(prestige_id: String) -> float:
	var bonus_v: Variant = content.prestige(prestige_id).get("milestone_bonus", {})
	var total := 0.0
	if typeof(bonus_v) == TYPE_DICTIONARY:
		for id: String in (bonus_v as Dictionary):
			if modifiers.milestones.has(id):
				total += float(bonus_v[id])
	return total


## Amount of the gain resource that must be produced this run for the
## reset to grant one more point than [method prestige_gain] does now.
func prestige_next_threshold(prestige_id: String) -> BigNumber:
	var gain_v: Variant = content.prestige(prestige_id).get("gain", {})
	if typeof(gain_v) != TYPE_DICTIONARY:
		return BigNumber.zero()
	var gain: Dictionary = gain_v
	var mult := maxf(prestige_multiplier(prestige_id), 0.0001)
	var target := prestige_gain(prestige_id).to_float() + 1.0
	var needed := maxf(target / mult - prestige_milestone_bonus(prestige_id), 1.0)
	var base := BigNumber.from_float(needed).pow_float(1.0 / float(gain.get("exponent", 0.5)))
	return base.mul(BigNumber.from_variant(gain.get("divisor", 1)))


func can_prestige(prestige_id: String) -> bool:
	return is_prestige_unlocked(prestige_id) and prestige_gain(prestige_id).gte(BigNumber.one())


func prestige_changes_planet(prestige_id: String) -> bool:
	return bool(content.prestige(prestige_id).get("changes_planet", false))


## True if the prestige sends the game back to the starting planet.
func prestige_resets_planet(prestige_id: String) -> bool:
	return bool(content.prestige(prestige_id).get("resets_planet", false))


## Prestige ids whose meta trees [param prestige_id] clears.
func prestige_reset_meta(prestige_id: String) -> Array[String]:
	return _string_list(content.prestige(prestige_id).get("reset_meta", []))


## Prestige currencies [param prestige_id] clears.
func prestige_reset_currencies(prestige_id: String) -> Array[String]:
	return _string_list(content.prestige(prestige_id).get("reset_currencies", []))


## Eras whose research and resources the prestige clears.
func prestige_reset_eras(prestige_id: String) -> Array[String]:
	return _string_list(content.prestige(prestige_id).get("reset_eras", []))


## Performs the reset exactly as the prestige's data table describes:
## research of the listed eras is cleared, non-persistent resources of those
## eras return to their starting amounts (plus meta bonuses), territories and
## run totals are cleared, colonies beyond the remaining slots are lost.
## Meta trees and currencies listed in "reset_meta"/"reset_currencies" are
## cleared; a prestige with "changes_planet" moves the game to
## [param next_planet] (an unlocked planet; empty keeps the current one).
## A procedural planet is generated from [param seed] (negative: the offered
## [member next_world_seed]) at the current world depth. Leaving a procedural
## world whose run reached its "depth_milestone" deepens later worlds.
## Everything else is kept.
func perform_prestige(prestige_id: String, next_planet: String = "", seed: int = -1) -> bool:
	if not can_prestige(prestige_id):
		return false
	if not next_planet.is_empty() and (not prestige_changes_planet(prestige_id) or not is_planet_unlocked(next_planet)):
		return false
	var def := content.prestige(prestige_id)
	var gained := prestige_gain(prestige_id)
	var reset_eras := prestige_reset_eras(prestige_id)

	for node_id: String in levels.keys():
		if reset_eras.has(str(content.node(node_id).get("era_id", ""))):
			levels.erase(node_id)
	var reset_meta := prestige_reset_meta(prestige_id)
	for meta_id: String in meta_levels.keys():
		if reset_meta.has(str(content.meta_node(meta_id).get("prestige", ""))):
			meta_levels.erase(meta_id)
	for currency_id in prestige_reset_currencies(prestige_id):
		resources[currency_id] = BigNumber.zero()
	var leaving := prestige_resets_planet(prestige_id) or not next_planet.is_empty()
	if leaving and is_procedural(planet_id):
		var gen: Dictionary = content.planet(planet_id)["generator"]
		if modifiers.milestones.has(str(gen.get("depth_milestone", ""))):
			world_depth += 1
	if prestige_resets_planet(prestige_id):
		planet_id = content.starting_planet_id()
	elif not next_planet.is_empty():
		planet_id = next_planet
		if is_procedural(planet_id):
			world_seed = PlanetGenerator.clamp_seed(seed) if seed >= 0 else next_world_seed
			world_seed_depth = world_depth
			world_generator_version = PlanetGenerator.GENERATOR_VERSION
			next_world_seed = roll_world_seed()
	if not visited_planets.has(planet_id):
		visited_planets.append(planet_id)
	territories = []
	produced = {}
	run_time_sec = 0.0
	modifiers = _build_modifiers()
	if colonies.size() > modifiers.colony_slots:
		colonies.resize(modifiers.colony_slots)
	for id in content.resource_ids():
		var res_def := content.resource(id)
		if bool(res_def.get("persistent", false)):
			continue
		if reset_eras.has(str(res_def.get("era_id", ""))):
			resources[id] = _starting_amount(id)

	var currency := str(def.get("currency", ""))
	_add(currency, gained)
	prestige_counts[prestige_id] = int(prestige_counts.get(prestige_id, 0)) + 1
	_rebuild()
	resources_changed.emit()
	colonies_changed.emit()
	prestige_performed.emit(prestige_id, gained)
	_discover_species(true)
	check_achievements()
	return true


# --- Actions -------------------------------------------------------------------

func click() -> BigNumber:
	var id := content.click_resource_id()
	if id.is_empty() or not is_resource_unlocked(id):
		return BigNumber.zero()
	var gain := click_gain()
	_produce(id, gain)
	total_clicks += 1
	resources_changed.emit()
	return gain


func purchase(node_id: String) -> bool:
	if not can_purchase(node_id):
		return false
	_pay(node_cost(node_id))
	levels[node_id] = level(node_id) + 1
	var before := modifiers
	_rebuild()
	resources_changed.emit()
	research_completed.emit(node_id, level(node_id))
	_emit_unlock_changes(before)
	check_achievements()
	return true


## Advances production and converters by [param delta] seconds.
func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	play_time_sec += delta
	run_time_sec += delta
	var changed := false
	for id in content.resource_ids():
		if not is_resource_unlocked(id):
			continue
		var r := rate(id)
		if r.gt(BigNumber.zero()):
			_produce(id, r.mul_float(delta))
			changed = true
	_check_territories()
	_grow_colonies(delta)
	_achievement_timer -= delta
	if _achievement_timer <= 0.0:
		_achievement_timer = ACHIEVEMENT_CHECK_SEC
		check_achievements()
	if changed:
		ticked.emit()


## Grants offline production for [param seconds] of credited time (already
## validated and capped by TimeValidator):
## gain = min(seconds, cap) × efficiency × rate. Returns id -> BigNumber.
func apply_offline(seconds: int) -> Dictionary:
	var gains := {}
	if seconds <= 0:
		return gains
	var effective := float(mini(seconds, modifiers.offline_cap_sec)) * modifiers.offline_efficiency
	for id in unlocked_resource_ids():
		var gain := rate(id).mul_float(effective)
		if gain.gt(BigNumber.zero()):
			_produce(id, gain)
			gains[id] = gain
	_check_territories()
	_grow_colonies(effective)
	if not gains.is_empty():
		resources_changed.emit()
	return gains


func complete_tutorial_step(step_id: String) -> void:
	if not tutorial_done.has(step_id):
		tutorial_done.append(step_id)


# --- Serialization -------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"resources": _serialize_amounts(resources),
		"produced": _serialize_amounts(produced),
		"research_levels": levels.duplicate(),
		"meta_levels": meta_levels.duplicate(),
		"territories": territories.duplicate(),
		"planet_id": planet_id,
		"visited_planets": visited_planets.duplicate(),
		"achievements": achievements.duplicate(),
		"world": {
			"seed": world_seed,
			"depth": world_seed_depth,
			"generator_version": world_generator_version,
			"next_seed": next_world_seed,
			"world_depth": world_depth,
		},
		"colonies": colonies.duplicate(true),
		"discovered": discovered.duplicate(),
		"species_worlds": species_worlds.duplicate(true),
		"prestige_counts": prestige_counts.duplicate(),
		"tutorial_done": tutorial_done.duplicate(),
		"milestone_times": milestone_times.duplicate(),
		"total_clicks": total_clicks,
		"play_time_sec": play_time_sec,
		"run_time_sec": run_time_sec,
	}


## Restores saved state. IDs no longer in content are dropped; levels are
## clamped to the current max_level; derived state is rebuilt.
func load_dict(data: Dictionary) -> void:
	reset()
	_load_amounts(data.get("resources", {}), resources)
	_load_amounts(data.get("produced", {}), produced)
	levels = _load_levels(data.get("research_levels", {}), content.has_node, max_level)
	meta_levels = _load_levels(data.get("meta_levels", {}), content.has_meta_node, meta_max_level)
	var terr: Variant = data.get("territories", [])
	if typeof(terr) == TYPE_ARRAY:
		for b: Variant in terr:
			if not content.biome(str(b)).is_empty():
				territories.append(str(b))
	var pid := str(data.get("planet_id", ""))
	if not content.planet(pid).is_empty():
		planet_id = pid
	var visited: Variant = data.get("visited_planets", [])
	if typeof(visited) == TYPE_ARRAY:
		for p: Variant in visited:
			if not content.planet(str(p)).is_empty() and not visited_planets.has(str(p)):
				visited_planets.append(str(p))
	if not visited_planets.has(planet_id):
		visited_planets.append(planet_id)
	_load_species_worlds(data.get("species_worlds", {}))
	var world_v: Variant = data.get("world", {})
	if typeof(world_v) == TYPE_DICTIONARY:
		var world: Dictionary = world_v
		world_depth = maxi(int(world.get("world_depth", 0)), 0)
		world_seed = PlanetGenerator.clamp_seed(int(world.get("seed", 0)))
		world_seed_depth = clampi(int(world.get("depth", 0)), 0, world_depth)
		next_world_seed = PlanetGenerator.clamp_seed(int(world.get("next_seed", next_world_seed)))
		# Worlds are regenerated with the current generator; the saved version
		# records which one made the world (GDD §12.2).
		world_generator_version = int(world.get("generator_version", PlanetGenerator.GENERATOR_VERSION))
	var ach: Variant = data.get("achievements", {})
	if typeof(ach) == TYPE_DICTIONARY:
		for id: String in (ach as Dictionary):
			if not content.achievement(id).is_empty():
				achievements[id] = clampi(int(ach[id]), 0, Achievements.thresholds(content.achievement(id)).size())
	var cols: Variant = data.get("colonies", [])
	if typeof(cols) == TYPE_ARRAY:
		for c_v: Variant in cols:
			if typeof(c_v) != TYPE_DICTIONARY:
				continue
			var spec := str((c_v as Dictionary).get("spec", ""))
			if content.specialization(spec).is_empty():
				spec = _default_specialization()
			colonies.append({
				"spec": spec,
				"level": maxi(int((c_v as Dictionary).get("level", 1)), 1),
				"progress": clampf(float((c_v as Dictionary).get("progress", 0.0)), 0.0, 0.999),
			})
	var disc: Variant = data.get("discovered", [])
	if typeof(disc) == TYPE_ARRAY:
		for e: Variant in disc:
			if not content.entry(str(e)).is_empty() and not discovered.has(str(e)):
				discovered.append(str(e))
	var pc: Variant = data.get("prestige_counts", {})
	if typeof(pc) == TYPE_DICTIONARY:
		for id: String in (pc as Dictionary):
			prestige_counts[id] = maxi(int(pc[id]), 0)
	var tut: Variant = data.get("tutorial_done", [])
	if typeof(tut) == TYPE_ARRAY:
		for step: Variant in tut:
			complete_tutorial_step(str(step))
	var ms: Variant = data.get("milestone_times", {})
	if typeof(ms) == TYPE_DICTIONARY:
		for id: String in (ms as Dictionary):
			milestone_times[id] = maxf(float(ms[id]), 0.0)
	total_clicks = maxi(int(data.get("total_clicks", 0)), 0)
	play_time_sec = maxf(float(data.get("play_time_sec", 0.0)), 0.0)
	run_time_sec = maxf(float(data.get("run_time_sec", play_time_sec)), 0.0)
	_rebuild()
	_sync_discoveries()
	check_achievements(false)


# --- Internals -----------------------------------------------------------------

func _starting_amount(id: String) -> BigNumber:
	var base := BigNumber.from_variant(content.resource(id).get("starting_amount", 0))
	var bonus: Variant = modifiers.starting_resources.get(id) if modifiers != null else null
	return base.add(bonus) if bonus is BigNumber else base


func _prerequisites_met(def: Dictionary, lv: Dictionary) -> bool:
	for prereq: Variant in def.get("prerequisites", []):
		if int(lv.get(str(prereq), 0)) <= 0:
			return false
	var any: Array = def.get("prerequisites_any", [])
	if not any.is_empty():
		for prereq: Variant in any:
			if int(lv.get(str(prereq), 0)) > 0:
				return true
		return false
	return true


func _costs(def: Dictionary, factor: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cost_v: Variant in def.get("costs", []):
		var cost: Dictionary = cost_v
		out.append({
			"resource": str(cost.get("resource", "")),
			"amount": BigNumber.from_variant(cost.get("amount", 0)).mul_float(factor),
		})
	return out


func _affordable(costs: Array[Dictionary]) -> bool:
	for cost in costs:
		if amount(cost["resource"]).lt(cost["amount"]):
			return false
	return true


func _pay(costs: Array[Dictionary]) -> void:
	for cost in costs:
		var id: String = cost["resource"]
		resources[id] = amount(id).sub(cost["amount"]).max_zero()


func _add(id: String, value: BigNumber) -> void:
	resources[id] = amount(id).add(value).max_zero()


## Adds production and counts it toward this run's totals.
func _produce(id: String, value: BigNumber) -> void:
	_add(id, value)
	produced[id] = produced_total(id).add(value)


func _check_territories() -> void:
	if modifiers.unlocked_biomes.is_empty():
		return
	var thresholds := content.territory_thresholds()
	var spread := produced_total(_territory_resource())
	var opened := false
	while territories.size() < thresholds.size() and spread.gte(thresholds[territories.size()]):
		var biome := _least_used_biome()
		territories.append(biome)
		territory_opened.emit(territories.size() - 1, biome)
		opened = true
	if opened:
		var before := modifiers
		_rebuild()
		_emit_unlock_changes(before)


func _territory_resource() -> String:
	return content.territory_resource_id()


func _least_used_biome() -> String:
	var best := ""
	var best_count := 1 << 30
	for biome_id in modifiers.unlocked_biomes:
		var n := territories.count(biome_id)
		if n < best_count:
			best_count = n
			best = biome_id
	return best


func _rebuild() -> void:
	modifiers = _build_modifiers()
	if colonies.size() > modifiers.colony_slots:
		colonies.resize(modifiers.colony_slots)
		modifiers = _build_modifiers()
	var founded := colonies.size()
	while colonies.size() < modifiers.colony_slots:
		colonies.append({"spec": _default_specialization(), "level": 1, "progress": 0.0})
	if colonies.size() > founded:
		modifiers = _build_modifiers()
		for i in range(founded, colonies.size()):
			colony_founded.emit(i)
	for i in colonies.size():
		colonies[i]["level"] = mini(int(colonies[i]["level"]), maxi(modifiers.colony_max_level, 1))
	for id: String in modifiers.milestones:
		if not milestone_times.has(id):
			milestone_times[id] = play_time_sec


func _default_specialization() -> String:
	var ids := content.specialization_ids()
	return ids[0] if not ids.is_empty() else ""


## Colonies grow by themselves (GDD §7.5); production changes only when a
## level is reached, so modifiers are rebuilt at most once per call.
func _grow_colonies(seconds: float) -> void:
	if colonies.is_empty() or seconds <= 0.0:
		return
	var grew: Array[int] = []
	for i in colonies.size():
		var level := int(colonies[i]["level"])
		var progress := float(colonies[i]["progress"])
		var left := seconds
		while level < modifiers.colony_max_level and left > 0.0:
			var need := (1.0 - progress) * modifiers.colony_level_seconds(level)
			if left < need:
				progress += left / modifiers.colony_level_seconds(level)
				left = 0.0
			else:
				left -= need
				level += 1
				progress = 0.0
		if level >= modifiers.colony_max_level:
			progress = 0.0
		if level != int(colonies[i]["level"]):
			grew.append(i)
		colonies[i]["level"] = level
		colonies[i]["progress"] = progress
	if grew.is_empty():
		return
	var before := modifiers
	_rebuild()
	for i in grew:
		colony_grew.emit(i, int(colonies[i]["level"]))
	_emit_unlock_changes(before)


static func _string_list(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(v) == TYPE_ARRAY:
		for e: Variant in v:
			out.append(str(e))
	return out


func _emit_unlock_changes(before: Modifiers) -> void:
	for era_id: String in modifiers.unlocked_eras:
		if not before.unlocked_eras.has(era_id):
			era_unlocked.emit(era_id)
	for flag: String in modifiers.world_flags:
		if not before.world_flags.has(flag):
			world_flag_added.emit(flag)
	for id: String in modifiers.milestones:
		if not before.milestones.has(id):
			milestone_reached.emit(id)
	for entry_id: String in modifiers.discoveries:
		if not discovered.has(entry_id) and not content.entry(entry_id).is_empty():
			discovered.append(entry_id)
			entry_discovered.emit(entry_id)
	_discover_species(true)


## Species appear when their conditions hold (GDD §6.4: guided, never random).
func _discover_species(emit: bool) -> void:
	for id in content.species_ids():
		var known := discovered.has(id)
		if known and is_met_here(id):
			continue
		if not Species.appears(self, content.entry(id)):
			continue
		if not species_worlds.has(id):
			species_worlds[id] = {}
		species_worlds[id][planet_id] = _world_key()
		if not known:
			discovered.append(id)
			if emit:
				entry_discovered.emit(id)


func _world_key() -> Array:
	return [world_seed, world_seed_depth] if is_procedural(planet_id) else [0, 0]


## Whether the species was met on the world being played.
func is_met_here(species_id: String) -> bool:
	return (species_worlds.get(species_id, {}) as Dictionary).get(planet_id, null) == _world_key()


## Planets where the species was met, in planet order.
func species_planets(species_id: String) -> Array[String]:
	var worlds: Dictionary = species_worlds.get(species_id, {})
	var out: Array[String] = []
	for id in content.planet_ids():
		if worlds.has(id):
			out.append(id)
	return out


## Look of a species on a planet where it was met; empty is the typical form.
func species_form(species_id: String, on_planet: String) -> Dictionary:
	var worlds: Dictionary = species_worlds.get(species_id, {})
	if not worlds.has(on_planet):
		return {}
	var world: Array = worlds[on_planet]
	var def := PlanetGenerator.generate(content.planet(on_planet), int(world[0]), int(world[1]))
	return SpeciesVariants.form(content, content.entry(species_id), def, int(world[0]))


## Number of planetary forms met, the typical ones not counted.
func forms_found() -> int:
	var n := 0
	for id: String in species_worlds:
		for planet: String in species_worlds[id]:
			if SpeciesVariants.has_form(content, content.entry(id), planet):
				n += 1
	return n


func _load_species_worlds(src: Variant) -> void:
	if typeof(src) != TYPE_DICTIONARY:
		return
	for id: String in (src as Dictionary):
		if not Species.is_species(content.entry(id)) or typeof(src[id]) != TYPE_DICTIONARY:
			continue
		var worlds := {}
		for planet: String in (src[id] as Dictionary):
			var world: Variant = src[id][planet]
			if not content.planet(planet).is_empty() and typeof(world) == TYPE_ARRAY and (world as Array).size() == 2:
				worlds[planet] = [PlanetGenerator.clamp_seed(int(world[0])), maxi(int(world[1]), 0)]
		if not worlds.is_empty():
			species_worlds[id] = worlds


func species_found(rare_only: bool = false) -> int:
	var n := 0
	for id in content.species_ids():
		if discovered.has(id) and (not rare_only or Species.is_rare(content.entry(id))):
			n += 1
	return n


## Records discoveries implied by current research without signalling (load).
func _sync_discoveries() -> void:
	for entry_id: String in modifiers.discoveries:
		if not discovered.has(entry_id) and not content.entry(entry_id).is_empty():
			discovered.append(entry_id)
	_discover_species(false)


static func _serialize_amounts(src: Dictionary) -> Dictionary:
	var out := {}
	for id: String in src:
		out[id] = (src[id] as BigNumber).to_serialized()
	return out


func _load_amounts(src: Variant, dst: Dictionary) -> void:
	if typeof(src) != TYPE_DICTIONARY:
		return
	for id: String in (src as Dictionary):
		if not content.resource(id).is_empty():
			dst[id] = BigNumber.from_variant(src[id]).max_zero()


static func _load_levels(src: Variant, exists: Callable, max_of: Callable) -> Dictionary:
	var out := {}
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for id: String in (src as Dictionary):
		if bool(exists.call(id)):
			var value := clampi(int(src[id]), 0, int(max_of.call(id)))
			if value > 0:
				out[id] = value
	return out
