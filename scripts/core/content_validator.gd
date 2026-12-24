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
