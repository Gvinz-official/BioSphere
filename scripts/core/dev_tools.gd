class_name DevTools
extends RefCounted
## Actions of the developer panel (testing aid, not part of the game rules).
## Bulk jumps change the state silently, without a banner per node: the caller
## refreshes the screen afterwards. Everything stays reachable by play:
## prerequisites and exclusive paths are respected.

const SPEEDS: Array[float] = [1.0, 10.0, 100.0, 1000.0]
const SKIP_STEP_SEC: float = 30.0
## Passes over the tree while granting nodes; every pass grants at least one.
const MAX_PASSES: int = 400


## Plays [param seconds] of production at once.
static func skip_time(m: GameModel, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		m.tick(minf(left, SKIP_STEP_SEC))
		left -= SKIP_STEP_SEC
	m.resources_changed.emit()


## Multiplies every unlocked ordinary resource, with a floor for empty ones.
static func give_resources(m: GameModel, factor: float = 1000.0, floor_amount: float = 1000.0) -> void:
	for id in m.unlocked_resource_ids():
		if not bool(m.content.resource(id).get("persistent", false)):
			var target := m.amount(id).mul_float(factor)
			var least := BigNumber.from_float(floor_amount)
			m.resources[id] = target if target.gte(least) else least
	m.resources_changed.emit()


## Adds points of all resets; they unlock the meta trees' purchases.
static func give_points(m: GameModel, amount: float = 100.0) -> void:
	for id in m.content.resource_ids():
		if bool(m.content.resource(id).get("persistent", false)):
			m.resources[id] = m.amount(id).add(BigNumber.from_float(amount))
	m.resources_changed.emit()


## Grants one level of every node that is open now, for free. Returns how many.
static func research_open(m: GameModel) -> int:
	var open: Array[String] = []
	for id in m.content.node_ids():
		if m.node_state(id) == GameModel.NodeState.AVAILABLE:
			open.append(id)
	var granted := _grant(m, open)
	_settle(m)
	return granted


## Researches whatever is needed to open [param era_id]. False if it cannot.
static func go_to_era(m: GameModel, era_id: String) -> bool:
	for i in MAX_PASSES:
		if m.is_era_unlocked(era_id):
			break
		if _grant_unresearched(m, era_id) == 0:
			break
	_settle(m)
	return m.is_era_unlocked(era_id)


## Researches every node of the eras reached so far, one level each.
static func finish_eras(m: GameModel) -> void:
	var last := m.current_era()
	for i in MAX_PASSES:
		var open: Array[String] = []
		for id in m.content.node_ids():
			if m.level(id) == 0 and m.node_state(id) == GameModel.NodeState.AVAILABLE \
					and m.content.era_index(str(m.content.node(id)["era_id"])) <= m.content.era_index(last):
				open.append(id)
		if _grant(m, open) == 0:
			break
	_settle(m)


## Opens the next territory by producing the biomass it needs.
static func open_territory(m: GameModel) -> bool:
	var thresholds := m.content.territory_thresholds()
	if m.territories.size() >= thresholds.size() or m.modifiers.unlocked_biomes.is_empty():
		return false
	var id := m._territory_resource()
	var missing: BigNumber = thresholds[m.territories.size()].sub(m.produced_total(id))
	if not missing.is_negative():
		m._produce(id, missing.mul_float(1.0001))
	m._check_territories()
	m.resources_changed.emit()
	return true


static func discover_all(m: GameModel) -> void:
	for id in m.content.entry_ids():
		if not m.discovered.has(id):
			m.discovered.append(id)
			m.entry_discovered.emit(id)
	m.check_achievements(false)


## Moves the run to another planet as it is, without a reset.
static func set_planet(m: GameModel, planet_id: String, seed: int = -1) -> void:
	if m.content.planet(planet_id).is_empty():
		return
	m.planet_id = planet_id
	if m.is_procedural(planet_id):
		m.world_seed = PlanetGenerator.clamp_seed(seed) if seed >= 0 else m.next_world_seed
		m.world_seed_depth = m.world_depth
		m.world_generator_version = PlanetGenerator.GENERATOR_VERSION
		m.next_world_seed = m.roll_world_seed()
	if not m.visited_planets.has(planet_id):
		m.visited_planets.append(planet_id)
	_settle(m)


static func _grant_unresearched(m: GameModel, goal_era: String) -> int:
	var open: Array[String] = []
	for id in m.content.node_ids():
		if m.level(id) == 0 and m.node_state(id) == GameModel.NodeState.AVAILABLE \
				and str(m.content.node(id)["era_id"]) != goal_era:
			open.append(id)
	return _grant(m, open)


static func _grant(m: GameModel, ids: Array[String]) -> int:
	var granted := 0
	for id in ids:
		# An exclusive neighbour granted a moment ago can close this node.
		if m.node_state(id) == GameModel.NodeState.AVAILABLE:
			m.levels[id] = m.level(id) + 1
			granted += 1
	m._rebuild()
	return granted


static func _settle(m: GameModel) -> void:
	m._rebuild()
	m._sync_discoveries()
	m.check_achievements(false)
	m.resources_changed.emit()
