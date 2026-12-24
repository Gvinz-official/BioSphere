class_name GameModel
extends RefCounted
## Complete playthrough simulation without engine dependencies (GDD §16.3).
##
## Owns resources, research levels, tutorial progress and milestones; derives
## everything else (rates, unlocks, eras, world flags) from research through
## [Modifiers]. GameState wraps one instance for the running game; tests and
## the balance simulator create their own.

signal ticked ## Resources changed through production (batched per tick).
signal resources_changed ## Resources changed through a click, purchase or offline gain.
signal research_completed(node_id: String, level: int)
signal era_unlocked(era_id: String)
signal world_flag_added(flag: String)
signal milestone_reached(milestone_id: String)

enum NodeState { LOCKED, AVAILABLE, MAXED }

var content: Content
var resources: Dictionary = {} ## id -> BigNumber
var levels: Dictionary = {} ## node id -> int
var tutorial_done: Array[String] = []
var milestone_times: Dictionary = {} ## milestone id -> play time (sec) when reached
var total_clicks: int = 0
var play_time_sec: float = 0.0
var modifiers: Modifiers


func _init(p_content: Content) -> void:
	content = p_content
	reset()


func reset() -> void:
	resources = {}
	levels = {}
	tutorial_done = []
	milestone_times = {}
	total_clicks = 0
	play_time_sec = 0.0
	for id in content.resource_ids():
		resources[id] = BigNumber.from_variant(content.resource(id).get("starting_amount", 0))
	_rebuild()


# --- Queries -------------------------------------------------------------------

func amount(id: String) -> BigNumber:
	var v: Variant = resources.get(id)
	return v if v is BigNumber else BigNumber.zero()


func rate(id: String) -> BigNumber:
	return modifiers.production(id)


func click_gain() -> BigNumber:
	return modifiers.click_gain(content, content.click_resource_id())


func level(node_id: String) -> int:
	return int(levels.get(node_id, 0))


func max_level(node_id: String) -> int:
	return maxi(int(content.node(node_id).get("max_level", 1)), 1)


func is_resource_unlocked(id: String) -> bool:
	return modifiers.unlocked_resources.has(id)


func is_era_unlocked(era_id: String) -> bool:
	return modifiers.unlocked_eras.has(era_id)


func has_flag(flag: String) -> bool:
	return modifiers.world_flags.has(flag)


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
	for prereq: Variant in def.get("prerequisites", []):
		if level(str(prereq)) <= 0:
			return NodeState.LOCKED
	if level(node_id) >= max_level(node_id):
		return NodeState.MAXED
	return NodeState.AVAILABLE


## Costs of the next level: [{resource: String, amount: BigNumber}].
## cost = base × growth^level (GDD §8.4).
func node_cost(node_id: String) -> Array[Dictionary]:
	var def := content.node(node_id)
	var growth := float(def.get("cost_growth", 1.0))
	var factor := pow(growth, level(node_id))
	var out: Array[Dictionary] = []
	for cost_v: Variant in def.get("costs", []):
		var cost: Dictionary = cost_v
		out.append({
			"resource": str(cost.get("resource", "")),
			"amount": BigNumber.from_variant(cost.get("amount", 0)).mul_float(factor),
		})
	return out


func can_afford(node_id: String) -> bool:
	for cost in node_cost(node_id):
		if amount(cost["resource"]).lt(cost["amount"]):
			return false
	return true


func can_purchase(node_id: String) -> bool:
	return node_state(node_id) == NodeState.AVAILABLE and can_afford(node_id)


## Seconds until the next level becomes affordable at current rates;
## INF if some cost resource is not being produced.
func seconds_until_affordable(node_id: String) -> float:
	var worst := 0.0
	for cost in node_cost(node_id):
		var missing: BigNumber = (cost["amount"] as BigNumber).sub(amount(cost["resource"]))
		if missing.is_negative() or missing.is_zero():
			continue
		var r := rate(cost["resource"])
		if r.is_zero():
			return INF
		worst = maxf(worst, missing.div(r).to_float())
	return worst


# --- Actions -------------------------------------------------------------------

func click() -> BigNumber:
	var id := content.click_resource_id()
	if id.is_empty() or not is_resource_unlocked(id):
		return BigNumber.zero()
	var gain := click_gain()
	_add(id, gain)
	total_clicks += 1
	resources_changed.emit()
	return gain


func purchase(node_id: String) -> bool:
	if not can_purchase(node_id):
		return false
	for cost in node_cost(node_id):
		var id: String = cost["resource"]
		resources[id] = amount(id).sub(cost["amount"]).max_zero()
	levels[node_id] = level(node_id) + 1
	var before := modifiers
	_rebuild()
	resources_changed.emit()
	research_completed.emit(node_id, level(node_id))
	_emit_unlock_changes(before)
	return true


## Advances production by [param delta] seconds.
func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	play_time_sec += delta
	var changed := false
	for id: String in modifiers.base_production:
		if not is_resource_unlocked(id):
			continue
		var r := rate(id)
		if not r.is_zero():
			_add(id, r.mul_float(delta))
			changed = true
	if changed:
		ticked.emit()


## Grants offline production for [param seconds] of credited time
## (already validated and capped by TimeValidator). Returns id -> BigNumber gained.
func apply_offline(seconds: int) -> Dictionary:
	var gains := {}
	if seconds <= 0:
		return gains
	var effective := float(mini(seconds, modifiers.offline_cap_sec)) * modifiers.offline_efficiency
	for id in unlocked_resource_ids():
		var gain := rate(id).mul_float(effective)
		if gain.gt(BigNumber.zero()):
			_add(id, gain)
			gains[id] = gain
	if not gains.is_empty():
		resources_changed.emit()
	return gains


func complete_tutorial_step(step_id: String) -> void:
	if not tutorial_done.has(step_id):
		tutorial_done.append(step_id)


# --- Serialization -------------------------------------------------------------

func to_dict() -> Dictionary:
	var res := {}
	for id: String in resources:
		res[id] = (resources[id] as BigNumber).to_serialized()
	return {
		"resources": res,
		"research_levels": levels.duplicate(),
		"tutorial_done": tutorial_done.duplicate(),
		"milestone_times": milestone_times.duplicate(),
		"total_clicks": total_clicks,
		"play_time_sec": play_time_sec,
	}


## Restores saved state. IDs no longer in content are dropped; levels are
## clamped to the current max_level; derived state is rebuilt.
func load_dict(data: Dictionary) -> void:
	reset()
	var res: Variant = data.get("resources", {})
	if typeof(res) == TYPE_DICTIONARY:
		for id: String in (res as Dictionary):
			if not content.resource(id).is_empty():
				resources[id] = BigNumber.from_variant(res[id]).max_zero()
	var lv: Variant = data.get("research_levels", {})
	if typeof(lv) == TYPE_DICTIONARY:
		for id: String in (lv as Dictionary):
			if content.has_node(id):
				var value := clampi(int(lv[id]), 0, max_level(id))
				if value > 0:
					levels[id] = value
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
	_rebuild()


# --- Internals -----------------------------------------------------------------

func _add(id: String, value: BigNumber) -> void:
	resources[id] = amount(id).add(value).max_zero()


func _rebuild() -> void:
	modifiers = Modifiers.build(content, levels)
	for id: String in modifiers.milestones:
		if not milestone_times.has(id):
			milestone_times[id] = play_time_sec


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
