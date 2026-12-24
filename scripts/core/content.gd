class_name Content
extends RefCounted
## Indexed, read-only view of validated content definitions.
##
## Built from the raw dictionaries produced by ContentLoader.load_all(). Pure
## data access with no engine state, so simulations and tests can create
## their own instances.

var raw: Dictionary = {}

var _eras: Dictionary = {}
var _resources: Dictionary = {}
var _nodes: Dictionary = {}
var _meta: Dictionary = {}
var _entries: Dictionary = {}
var _biomes: Dictionary = {}
var _prestige: Dictionary = {}
var _planets: Dictionary = {}
var _specializations: Dictionary = {}
var _planet_order: Array[String] = []
var _achievements: Dictionary = {}
var _achievement_order: Array[String] = []
var _specialization_order: Array[String] = []
var _era_order: Array[String] = []
var _resource_order: Array[String] = []
var _entry_order: Array[String] = []
var _species_order: Array[String] = []
var _biome_order: Array[String] = []
var _nodes_by_era: Dictionary = {}
var _meta_by_prestige: Dictionary = {}
var _tutorial: Array[Dictionary] = []
var _thresholds: Array[BigNumber] = []
var _entry_sources: Dictionary = {} ## entry id -> research node id that discovers it


static func from_raw(data: Dictionary) -> Content:
	var c := Content.new()
	c.raw = data
	c._eras = _index(data.get("eras", []))
	c._resources = _index(data.get("resources", []))
	c._nodes = _index(data.get("research_nodes", []))
	c._meta = _index(data.get("meta_nodes", []))
	c._entries = _index(data.get("encyclopedia", []))
	c._biomes = _index(data.get("biomes", []))
	c._prestige = _index(data.get("prestige", []))
	c._planets = _index(data.get("planets", []))
	c._specializations = _index(data.get("colony_specializations", []))
	c._planet_order = _sorted_ids(c._planets, "order")
	c._achievements = _index(data.get("achievements", []))
	c._achievement_order = _ordered_ids(data.get("achievements", []))
	c._specialization_order = _ordered_ids(data.get("colony_specializations", []))
	for item: Variant in data.get("tutorial_steps", []):
		if typeof(item) == TYPE_DICTIONARY:
			c._tutorial.append(item)
	for t: Variant in data.get("territory_thresholds", []):
		c._thresholds.append(BigNumber.from_variant(t))

	c._era_order = _sorted_ids(c._eras, "order")
	c._resource_order = _sorted_ids(c._resources, "display_order")
	c._entry_order = _ordered_ids(data.get("encyclopedia", []))
	for id in c._entry_order:
		if Species.is_species(c.entry(id)):
			c._species_order.append(id)
	c._biome_order = _ordered_ids(data.get("biomes", []))
	c._nodes_by_era = _group(c._nodes, "era_id")
	c._meta_by_prestige = _group(c._meta, "prestige")
	for node_id: String in c._nodes:
		for effect_v: Variant in c._nodes[node_id].get("effects", []):
			var effect: Dictionary = effect_v
			if str(effect.get("type", "")) == "discover":
				c._entry_sources[str(effect.get("entry", ""))] = node_id
	return c


# --- Lookups -------------------------------------------------------------------

func era(id: String) -> Dictionary:
	return _eras.get(id, {})


func resource(id: String) -> Dictionary:
	return _resources.get(id, {})


func node(id: String) -> Dictionary:
	return _nodes.get(id, {})


func meta_node(id: String) -> Dictionary:
	return _meta.get(id, {})


func entry(id: String) -> Dictionary:
	return _entries.get(id, {})


func biome(id: String) -> Dictionary:
	return _biomes.get(id, {})


func prestige(id: String) -> Dictionary:
	return _prestige.get(id, {})


func planet(id: String) -> Dictionary:
	return _planets.get(id, {})


func achievement(id: String) -> Dictionary:
	return _achievements.get(id, {})


func achievement_ids() -> Array[String]:
	return _achievement_order


func specialization(id: String) -> Dictionary:
	return _specializations.get(id, {})


## Authored planets in campaign order; the first one is where a new game starts.
func planet_ids() -> Array[String]:
	return _planet_order


func starting_planet_id() -> String:
	return _planet_order[0] if not _planet_order.is_empty() else ""


## Colony specializations; the first is given to newly founded colonies.
func specialization_ids() -> Array[String]:
	return _specialization_order


func has_node(id: String) -> bool:
	return _nodes.has(id)


func has_meta_node(id: String) -> bool:
	return _meta.has(id)


func era_ids() -> Array[String]:
	return _era_order


func era_index(id: String) -> int:
	return _era_order.find(id)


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


func meta_nodes_for(prestige_id: String) -> Array[String]:
	return _meta_by_prestige.get(prestige_id, [] as Array[String])


func entry_ids() -> Array[String]:
	return _entry_order


## Entries that are living species with their own conditions (see [Species]).
func species_ids() -> Array[String]:
	return _species_order


## Research node whose effect discovers [param entry_id].
func entry_source(entry_id: String) -> String:
	return str(_entry_sources.get(entry_id, ""))


func biome_ids() -> Array[String]:
	return _biome_order


func prestige_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _prestige:
		ids.append(id)
	return ids


func territory_thresholds() -> Array[BigNumber]:
	return _thresholds


func tutorial_steps() -> Array[Dictionary]:
	return _tutorial


## The resource whose production this run opens new territories (GDD §7.2).
func territory_resource_id() -> String:
	for id in _resource_order:
		if bool(_resources[id].get("spreads_territory", false)):
			return id
	return ""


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
		"meta":
			def = meta_node(id)
		"entry":
			def = entry(id)
		"biome":
			def = biome(id)
		"prestige":
			def = prestige(id)
		"planet":
			def = planet(id)
		"specialization":
			def = specialization(id)
		"achievement":
			def = achievement(id)
		_:
			def = node(id)
	return str(def.get("name_key", id))


# --- Internals -----------------------------------------------------------------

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


static func _sorted_ids(index: Dictionary, order_field: String) -> Array[String]:
	var ids: Array[String] = []
	for id: String in index:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return float(index[a].get(order_field, 0)) < float(index[b].get(order_field, 0)))
	return ids


static func _ordered_ids(items: Variant) -> Array[String]:
	var ids: Array[String] = []
	if typeof(items) == TYPE_ARRAY:
		for item: Variant in items:
			if typeof(item) == TYPE_DICTIONARY:
				ids.append(str((item as Dictionary).get("id", "")))
	return ids


static func _group(index: Dictionary, field: String) -> Dictionary:
	var out := {}
	for id: String in index:
		var key := str(index[id].get(field, ""))
		if not out.has(key):
			out[key] = [] as Array[String]
		(out[key] as Array[String]).append(id)
	for key: String in out:
		(out[key] as Array[String]).sort_custom(func(a: String, b: String) -> bool:
			return float(index[a].get("display_order", 0)) < float(index[b].get("display_order", 0)))
	return out
