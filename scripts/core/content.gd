class_name Content
extends RefCounted
## Indexed, read-only view of validated content definitions.
##
## Built from the raw dictionaries produced by ContentDB.load_all(). Pure
## data access with no engine state, so simulations and tests can create
## their own instances.

var raw: Dictionary = {}

var _eras: Dictionary = {}
var _resources: Dictionary = {}
var _nodes: Dictionary = {}
var _era_order: Array[String] = []
var _resource_order: Array[String] = []
var _nodes_by_era: Dictionary = {}
var _tutorial: Array[Dictionary] = []


static func from_raw(data: Dictionary) -> Content:
	var c := Content.new()
	c.raw = data
	c._eras = _index(data.get("eras", []))
	c._resources = _index(data.get("resources", []))
	c._nodes = _index(data.get("research_nodes", []))
	for item: Variant in data.get("tutorial_steps", []):
		if typeof(item) == TYPE_DICTIONARY:
			c._tutorial.append(item)

	for id: String in c._eras:
		c._era_order.append(id)
	c._era_order.sort_custom(func(a: String, b: String) -> bool:
		return float(c._eras[a].get("order", 0)) < float(c._eras[b].get("order", 0)))

	for id: String in c._resources:
		c._resource_order.append(id)
	c._resource_order.sort_custom(func(a: String, b: String) -> bool:
		return float(c._resources[a].get("display_order", 0)) < float(c._resources[b].get("display_order", 0)))

	for id: String in c._nodes:
		var era := str(c._nodes[id].get("era_id", ""))
		if not c._nodes_by_era.has(era):
			c._nodes_by_era[era] = [] as Array[String]
		(c._nodes_by_era[era] as Array[String]).append(id)
	for era: String in c._nodes_by_era:
		(c._nodes_by_era[era] as Array[String]).sort_custom(func(a: String, b: String) -> bool:
			return float(c._nodes[a].get("display_order", 0)) < float(c._nodes[b].get("display_order", 0)))
	return c


func era(id: String) -> Dictionary:
	return _eras.get(id, {})


func resource(id: String) -> Dictionary:
	return _resources.get(id, {})


func node(id: String) -> Dictionary:
	return _nodes.get(id, {})


func has_node(id: String) -> bool:
	return _nodes.has(id)


func era_ids() -> Array[String]:
	return _era_order


func resource_ids() -> Array[String]:
	return _resource_order


func node_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _nodes:
		ids.append(id)
	return ids


func nodes_in_era(era_id: String) -> Array[String]:
	return _nodes_by_era.get(era_id, [] as Array[String])


func key_nodes_in_era(era_id: String) -> Array[String]:
	var out: Array[String] = []
	for id in nodes_in_era(era_id):
		if str(_nodes[id].get("category", "")) == "key":
			out.append(id)
	return out


func tutorial_steps() -> Array[Dictionary]:
	return _tutorial


## The resource produced by tapping the world object.
func click_resource_id() -> String:
	for id in _resource_order:
		if bool(_resources[id].get("clickable", false)):
			return id
	return ""


func name_key(kind: String, id: String) -> String:
	var def: Dictionary
	match kind:
		"era":
			def = era(id)
		"resource":
			def = resource(id)
		_:
			def = node(id)
	return str(def.get("name_key", id))


static func _index(items: Variant) -> Dictionary:
	var out := {}
	if typeof(items) != TYPE_ARRAY:
		return out
	for item: Variant in items:
		if typeof(item) == TYPE_DICTIONARY:
			var d: Dictionary = item
			var id := str(d.get("id", ""))
			if not id.is_empty():
				out[id] = d
	return out
