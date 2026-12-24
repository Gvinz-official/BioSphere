class_name ContentValidator
extends RefCounted
## Validates content definitions loaded from data/ (GDD §16.4).
##
## Content is plain data: effects are typed records, never executable code.
## The validator catches broken references, duplicate IDs, missing fields,
## unknown effect types and prerequisite cycles before the game starts.

const NODE_CATEGORIES: PackedStringArray = [
	"key", "biology", "material", "technology", "upgrade", "synergy", "collection", "meta",
]

## Effect type -> required parameter names and their reference kinds.
## "resource"/"era"/"node" params must reference existing IDs; "number" must be numeric.
const EFFECT_SCHEMAS: Dictionary = {
	"unlock_resource": {"resource": "resource"},
	"add_production": {"resource": "resource", "amount": "number"},
	"multiply_production": {"resource": "resource", "factor": "number"},
	"multiply_click": {"resource": "resource", "factor": "number"},
	"unlock_era": {"era": "era"},
	"offline_cap_bonus": {"seconds": "number"},
	"offline_efficiency_bonus": {"amount": "number"},
	"click_production_share": {"resource": "resource", "share": "number"},
	"world_flag": {"flag": "world_flag"},
	"milestone": {"id": "id"},
}

## World states the planet view knows how to show (GDD §7.3).
const WORLD_FLAGS: PackedStringArray = [
	"atoms", "molecules", "dust_cloud", "accretion", "planet_formed", "crust",
	"atmosphere", "oceans", "lightning", "life_signs",
]

## Tutorial condition type -> required parameters and their kinds.
const CONDITION_SCHEMAS: Dictionary = {
	"always": {},
	"resource_at_least": {"resource": "resource", "amount": "number"},
	"research_level": {"node": "node", "level": "number"},
	"can_afford": {"node": "node"},
	"world_flag": {"flag": "world_flag"},
	"view_opened": {"view": "id"},
	"world_rotated": {},
}

const ERA_FIELDS: PackedStringArray = ["id", "order", "name_key", "desc_key"]
const RESOURCE_FIELDS: PackedStringArray = ["id", "era_id", "name_key", "desc_key", "display_order"]
const NODE_FIELDS: PackedStringArray = [
	"id", "era_id", "category", "costs", "prerequisites", "effects", "unlocks",
	"display_order", "name_key", "desc_key",
]


## [param content] holds arrays under "eras", "resources" and "research_nodes".
static func validate(content: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var eras: Array = content.get("eras", [])
	var resources: Array = content.get("resources", [])
	var nodes: Array = content.get("research_nodes", [])

	var era_ids := _collect_ids(eras, "era", ERA_FIELDS, errors)
	var resource_ids := _collect_ids(resources, "resource", RESOURCE_FIELDS, errors)
	var node_ids := _collect_ids(nodes, "research node", NODE_FIELDS, errors)

	for res: Variant in resources:
		if typeof(res) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = res
		if r.has("era_id") and not era_ids.has(r["era_id"]):
			errors.append("resource '%s': unknown era '%s'" % [r.get("id"), r["era_id"]])

	for node_v: Variant in nodes:
		if typeof(node_v) != TYPE_DICTIONARY:
			continue
		_validate_node(node_v, era_ids, resource_ids, node_ids, errors)

	_check_cycles(nodes, errors)
	_check_unlocks_match_prerequisites(nodes, errors)

	var clickable := 0
	for res: Variant in resources:
		if typeof(res) == TYPE_DICTIONARY and bool((res as Dictionary).get("clickable", false)):
			clickable += 1
	if not resources.is_empty() and clickable != 1:
		errors.append("exactly one resource must be clickable (found %d)" % clickable)

	var step_ids := {}
	for step_v: Variant in content.get("tutorial_steps", []):
		if typeof(step_v) != TYPE_DICTIONARY:
			errors.append("tutorial step is not an object")
			continue
		var step: Dictionary = step_v
		var sid := str(step.get("id", ""))
		if sid.is_empty() or not _is_valid_id(sid):
			errors.append("tutorial step '%s': invalid id" % sid)
		if step_ids.has(sid):
			errors.append("duplicate tutorial step '%s'" % sid)
		step_ids[sid] = true
		if not step.has("text_key"):
			errors.append("tutorial step '%s': missing text_key" % sid)
		for field: String in ["show_when", "complete_when"]:
			if not step.has(field):
				errors.append("tutorial step '%s': missing %s" % [sid, field])
				continue
			_validate_condition(step[field], "tutorial step '%s' %s" % [sid, field], resource_ids, node_ids, errors)
	return errors


## Every name_key/desc_key referenced by content must exist in [param table].
static func validate_localization(content: Dictionary, table: Dictionary, locale: String) -> PackedStringArray:
	var errors := PackedStringArray()
	for group: String in ["eras", "resources", "research_nodes"]:
		for item_v: Variant in content.get(group, []):
			if typeof(item_v) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = item_v
			for key_field: String in ["name_key", "desc_key"]:
				var key := str(item.get(key_field, ""))
				if not key.is_empty() and not table.has(key):
					errors.append("[%s] missing localization key '%s' (%s '%s')" % [locale, key, group, item.get("id")])
	for step_v: Variant in content.get("tutorial_steps", []):
		if typeof(step_v) == TYPE_DICTIONARY:
			var key := str((step_v as Dictionary).get("text_key", ""))
			if not key.is_empty() and not table.has(key):
				errors.append("[%s] missing localization key '%s' (tutorial)" % [locale, key])
	return errors


static func _collect_ids(items: Array, kind: String, required: PackedStringArray, errors: PackedStringArray) -> Dictionary:
	var ids := {}
	for i in items.size():
		if typeof(items[i]) != TYPE_DICTIONARY:
			errors.append("%s #%d is not an object" % [kind, i])
			continue
		var item: Dictionary = items[i]
		for field in required:
			if not item.has(field):
				errors.append("%s '%s': missing field '%s'" % [kind, item.get("id", "#%d" % i), field])
		var id := str(item.get("id", ""))
		if id.is_empty():
			continue
		if not _is_valid_id(id):
			errors.append("%s '%s': ID must be lower_snake_case" % [kind, id])
		if ids.has(id):
			errors.append("duplicate %s ID '%s'" % [kind, id])
		ids[id] = true
	return ids


static func _validate_node(node: Dictionary, era_ids: Dictionary, resource_ids: Dictionary,
		node_ids: Dictionary, errors: PackedStringArray) -> void:
	var id := str(node.get("id", "?"))
	if node.has("era_id") and not era_ids.has(node["era_id"]):
		errors.append("node '%s': unknown era '%s'" % [id, node["era_id"]])
	if node.has("category") and not NODE_CATEGORIES.has(str(node["category"])):
		errors.append("node '%s': unknown category '%s'" % [id, node["category"]])
	if node.has("display_order") and not _is_number(node["display_order"]):
		errors.append("node '%s': display_order must be a number" % id)
	if node.has("max_level") and (not _is_number(node["max_level"]) or int(node["max_level"]) < 1):
		errors.append("node '%s': max_level must be >= 1" % id)
	if node.has("cost_growth") and (not _is_number(node["cost_growth"]) or float(node["cost_growth"]) < 1.0):
		errors.append("node '%s': cost_growth must be >= 1" % id)
	if node.has("position"):
		var pos: Variant = node["position"]
		if typeof(pos) != TYPE_ARRAY or (pos as Array).size() != 2 or not _is_number(pos[0]) or not _is_number(pos[1]):
			errors.append("node '%s': position must be [column, row]" % id)

	for cost_v: Variant in _as_array(node, "costs", id, errors):
		if typeof(cost_v) != TYPE_DICTIONARY:
			errors.append("node '%s': cost entries must be objects" % id)
			continue
		var cost: Dictionary = cost_v
		if not resource_ids.has(cost.get("resource", "")):
			errors.append("node '%s': cost uses unknown resource '%s'" % [id, cost.get("resource")])
		var amount := BigNumber.from_variant(cost.get("amount"))
		if amount.is_zero() or amount.is_negative():
			errors.append("node '%s': cost amount must be positive" % id)

	for field: String in ["prerequisites", "unlocks"]:
		for ref: Variant in _as_array(node, field, id, errors):
			if not node_ids.has(ref):
				errors.append("node '%s': %s references unknown node '%s'" % [id, field, ref])
			elif str(ref) == id:
				errors.append("node '%s': %s references itself" % [id, field])

	for effect_v: Variant in _as_array(node, "effects", id, errors):
		if typeof(effect_v) != TYPE_DICTIONARY:
			errors.append("node '%s': effects must be objects" % id)
			continue
		var effect: Dictionary = effect_v
		var type := str(effect.get("type", ""))
		if not EFFECT_SCHEMAS.has(type):
			errors.append("node '%s': unknown effect type '%s'" % [id, type])
			continue
		var schema: Dictionary = EFFECT_SCHEMAS[type]
		for param: String in schema:
			var kind: String = schema[param]
			if not effect.has(param):
				errors.append("node '%s': effect '%s' missing '%s'" % [id, type, param])
				continue
			var value: Variant = effect[param]
			match kind:
				"number":
					if not _is_number(value) and not (typeof(value) == TYPE_STRING and BigNumber.parse(value).log10() > -INF):
						errors.append("node '%s': effect '%s'.%s must be numeric" % [id, type, param])
				"resource":
					if not resource_ids.has(value):
						errors.append("node '%s': effect '%s' unknown resource '%s'" % [id, type, value])
				"era":
					if not era_ids.has(value):
						errors.append("node '%s': effect '%s' unknown era '%s'" % [id, type, value])
				"world_flag":
					if not WORLD_FLAGS.has(str(value)):
						errors.append("node '%s': unknown world flag '%s'" % [id, value])
				"id":
					if not _is_valid_id(str(value)):
						errors.append("node '%s': effect '%s'.%s must be lower_snake_case" % [id, type, param])


static func _validate_condition(cond_v: Variant, where: String, resource_ids: Dictionary,
		node_ids: Dictionary, errors: PackedStringArray) -> void:
	if typeof(cond_v) != TYPE_DICTIONARY:
		errors.append("%s: condition must be an object" % where)
		return
	var cond: Dictionary = cond_v
	var type := str(cond.get("type", ""))
	if not CONDITION_SCHEMAS.has(type):
		errors.append("%s: unknown condition '%s'" % [where, type])
		return
	var schema: Dictionary = CONDITION_SCHEMAS[type]
	for param: String in schema:
		if not cond.has(param):
			errors.append("%s: missing '%s'" % [where, param])
			continue
		var value: Variant = cond[param]
		match str(schema[param]):
			"resource":
				if not resource_ids.has(value):
					errors.append("%s: unknown resource '%s'" % [where, value])
			"node":
				if not node_ids.has(value):
					errors.append("%s: unknown node '%s'" % [where, value])
			"number":
				if not _is_number(value):
					errors.append("%s: '%s' must be a number" % [where, param])
			"world_flag":
				if not WORLD_FLAGS.has(str(value)):
					errors.append("%s: unknown world flag '%s'" % [where, value])


## "unlocks" duplicates the reverse of "prerequisites" for readability of the
## data files (GDD §16.4); both directions must agree.
static func _check_unlocks_match_prerequisites(nodes: Array, errors: PackedStringArray) -> void:
	var prereqs := {}
	var unlocks := {}
	for node_v: Variant in nodes:
		if typeof(node_v) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = node_v
		var id := str(node.get("id", ""))
		var p: Variant = node.get("prerequisites", [])
		var u: Variant = node.get("unlocks", [])
		prereqs[id] = p if typeof(p) == TYPE_ARRAY else []
		unlocks[id] = u if typeof(u) == TYPE_ARRAY else []
	for id: String in prereqs:
		for p: Variant in prereqs[id]:
			if unlocks.has(p) and not (unlocks[p] as Array).has(id):
				errors.append("node '%s' requires '%s' but '%s' does not list it in unlocks" % [id, p, p])
	for id: String in unlocks:
		for u: Variant in unlocks[id]:
			if prereqs.has(u) and not (prereqs[u] as Array).has(id):
				errors.append("node '%s' unlocks '%s' but '%s' does not require it" % [id, u, u])


static func _check_cycles(nodes: Array, errors: PackedStringArray) -> void:
	var graph := {}
	for node_v: Variant in nodes:
		if typeof(node_v) == TYPE_DICTIONARY:
			var node: Dictionary = node_v
			var prereqs: Variant = node.get("prerequisites", [])
			graph[str(node.get("id", ""))] = prereqs if typeof(prereqs) == TYPE_ARRAY else []
	# 0 = unvisited, 1 = on stack, 2 = done
	var state := {}
	for start: String in graph:
		if int(state.get(start, 0)) != 0:
			continue
		var stack: Array = [[start, 0]]
		state[start] = 1
		while not stack.is_empty():
			var frame: Array = stack[-1]
			var current: String = frame[0]
			var deps: Array = graph.get(current, [])
			var idx: int = frame[1]
			if idx >= deps.size():
				state[current] = 2
				stack.pop_back()
				continue
			frame[1] = idx + 1
			var dep := str(deps[idx])
			if not graph.has(dep):
				continue
			var dep_state := int(state.get(dep, 0))
			if dep_state == 1:
				errors.append("prerequisite cycle involving '%s' and '%s'" % [current, dep])
			elif dep_state == 0:
				state[dep] = 1
				stack.append([dep, 0])


static func _as_array(node: Dictionary, field: String, id: String, errors: PackedStringArray) -> Array:
	var v: Variant = node.get(field, [])
	if typeof(v) != TYPE_ARRAY:
		errors.append("node '%s': '%s' must be an array" % [id, field])
		return []
	return v


static func _is_valid_id(id: String) -> bool:
	var regex := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	return regex.search(id) != null


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
