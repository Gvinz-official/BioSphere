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
	"discover": {"entry": "entry"},
	"unlock_biome": {"biome": "biome"},
	"convert": {"from": "resource", "to": "resource", "share": "number", "ratio": "number"},
	"cost_multiplier": {"era": "era", "factor": "number"},
	"starting_resource": {"resource": "resource", "amount": "number"},
	"prestige_gain": {"prestige": "prestige", "factor": "number"},
	"colony_slot": {"count": "number"},
	"colony_max_level": {"amount": "number"},
	"colony_growth": {"factor": "number"},
	"colony_output": {"specialization": "specialization", "factor": "number"},
}

## Effects a planet may carry: its character is a set of production factors.
const PLANET_EFFECTS: PackedStringArray = ["multiply_production", "multiply_click"]

## Effects that only make sense on meta nodes, and those only on research nodes.
const META_ONLY_EFFECTS: PackedStringArray = ["starting_resource", "prestige_gain", "cost_multiplier"]
const RESEARCH_ONLY_EFFECTS: PackedStringArray = [
	"unlock_era", "world_flag", "milestone", "discover", "unlock_biome", "colony_slot",
]

## Encyclopedia categories (GDD §11.1).
const ENTRY_CATEGORIES: PackedStringArray = [
	"elements", "planetary", "microorganisms", "fungi", "plants", "animals", "sapient", "technology", "cosmic",
]

## World states the planet view knows how to show (GDD §7.3).
const WORLD_FLAGS: PackedStringArray = [
	"atoms", "molecules", "dust_cloud", "accretion", "planet_formed", "crust",
	"atmosphere", "oceans", "lightning", "life_signs", "microbial_mats", "oxygen_sky",
	"vegetation", "fauna", "settlements", "cities", "orbital", "launches", "space_station",
	"moon_base", "dyson_swarm", "galaxy", "ring_world", "stellar_engine",
	"galaxy_cluster", "pocket_universes",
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
	"milestone": {"id": "id"},
	"territories_at_least": {"count": "number"},
	"prestige_unlocked": {"prestige": "prestige"},
	"colonies_at_least": {"count": "number"},
}

const ERA_FIELDS: PackedStringArray = ["id", "order", "name_key", "desc_key"]
const RESOURCE_FIELDS: PackedStringArray = ["id", "era_id", "name_key", "desc_key", "display_order"]
const NODE_FIELDS: PackedStringArray = [
	"id", "era_id", "category", "costs", "prerequisites", "effects", "unlocks",
	"display_order", "name_key", "desc_key",
]
const META_FIELDS: PackedStringArray = [
	"id", "prestige", "costs", "prerequisites", "effects", "unlocks", "display_order",
	"name_key", "desc_key",
]
const ENTRY_FIELDS: PackedStringArray = ["id", "category", "era_id", "name_key", "desc_key"]
const BIOME_FIELDS: PackedStringArray = ["id", "name_key", "desc_key", "color", "bonus"]
const PRESTIGE_FIELDS: PackedStringArray = [
	"id", "currency", "unlock_milestone", "gain", "reset_eras", "name_key", "desc_key",
]
const PLANET_FIELDS: PackedStringArray = ["id", "order", "name_key", "desc_key", "effects", "visual"]
const SPECIALIZATION_FIELDS: PackedStringArray = ["id", "name_key", "desc_key", "color"]
const LOCALIZED_GROUPS: PackedStringArray = [
	"eras", "resources", "research_nodes", "meta_nodes", "encyclopedia", "biomes", "prestige",
	"planets", "colony_specializations", "achievements",
]
const ACHIEVEMENT_FIELDS: PackedStringArray = ["id", "name_key", "desc_key", "condition", "tiers"]


static var _ID_REGEX: RegEx = RegEx.create_from_string("^[a-z][a-z0-9_]*$")


class Refs:
	var eras: Dictionary = {}
	var resources: Dictionary = {}
	var nodes: Dictionary = {}
	var entries: Dictionary = {}
	var biomes: Dictionary = {}
	var prestige: Dictionary = {}
	var specializations: Dictionary = {}
	var planets: Dictionary = {}


## [param content] holds the group arrays produced by ContentLoader.load_all().
static func validate(content: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var resources: Array = content.get("resources", [])
	var nodes: Array = content.get("research_nodes", [])
	var metas: Array = content.get("meta_nodes", [])

	var refs := Refs.new()
	refs.eras = _collect_ids(content.get("eras", []), "era", ERA_FIELDS, errors)
	refs.resources = _collect_ids(resources, "resource", RESOURCE_FIELDS, errors)
	refs.nodes = _collect_ids(nodes, "research node", NODE_FIELDS, errors)
	refs.entries = _collect_ids(content.get("encyclopedia", []), "encyclopedia entry", ENTRY_FIELDS, errors)
	refs.biomes = _collect_ids(content.get("biomes", []), "biome", BIOME_FIELDS, errors)
	refs.prestige = _collect_ids(content.get("prestige", []), "prestige", PRESTIGE_FIELDS, errors)
	var meta_ids := _collect_ids(metas, "meta node", META_FIELDS, errors)
	refs.specializations = _collect_ids(content.get("colony_specializations", []), "colony specialization",
			SPECIALIZATION_FIELDS, errors)
	refs.planets = _collect_ids(content.get("planets", []), "planet", PLANET_FIELDS, errors)

	for era_v: Variant in content.get("eras", []):
		if typeof(era_v) == TYPE_DICTIONARY and (era_v as Dictionary).has("music") \
				and not MusicSynth.has_mood(str((era_v as Dictionary)["music"])):
			errors.append("era '%s': unknown music mood '%s'" % [(era_v as Dictionary).get("id"), (era_v as Dictionary)["music"]])

	for res: Variant in resources:
		if typeof(res) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = res
		if r.has("era_id") and not refs.eras.has(r["era_id"]):
			errors.append("resource '%s': unknown era '%s'" % [r.get("id"), r["era_id"]])

	var milestones := {}
	var discovered := {}
	for node_v: Variant in nodes:
		if typeof(node_v) != TYPE_DICTIONARY:
			continue
		_validate_node(node_v, refs, refs.nodes, false, errors)
		for effect_v: Variant in (node_v as Dictionary).get("effects", []):
			if typeof(effect_v) == TYPE_DICTIONARY:
				var effect: Dictionary = effect_v
				if str(effect.get("type", "")) == "milestone":
					milestones[str(effect.get("id", ""))] = true
				elif str(effect.get("type", "")) == "discover":
					discovered[str(effect.get("entry", ""))] = true
	for meta_v: Variant in metas:
		if typeof(meta_v) != TYPE_DICTIONARY:
			continue
		var meta: Dictionary = meta_v
		_validate_node(meta, refs, meta_ids, true, errors)
		if meta.has("prestige") and not refs.prestige.has(meta["prestige"]):
			errors.append("meta node '%s': unknown prestige '%s'" % [meta.get("id"), meta["prestige"]])

	_check_cycles(nodes, errors)
	_check_cycles(metas, errors)
	_check_unlocks_match_prerequisites(nodes, errors)
	_check_unlocks_match_prerequisites(metas, errors)
	_check_exclusive_groups(nodes, errors)

	var clickable := 0
	var spreading := 0
	for res: Variant in resources:
		if typeof(res) == TYPE_DICTIONARY:
			var r: Dictionary = res
			if bool(r.get("clickable", false)):
				clickable += 1
			if bool(r.get("spreads_territory", false)):
				spreading += 1
	if not resources.is_empty() and clickable != 1:
		errors.append("exactly one resource must be clickable (found %d)" % clickable)

	_validate_entries(content.get("encyclopedia", []), refs, discovered, errors)
	_validate_species(content, refs, discovered, errors)
	_validate_biomes(content, refs, spreading, errors)
	_validate_prestige(content.get("prestige", []), refs, resources, milestones, errors)
	_validate_planets(content.get("planets", []), refs, milestones, errors)
	_validate_specializations(content.get("colony_specializations", []), refs, errors)
	_validate_achievements(content.get("achievements", []), refs, milestones, errors)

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
			_validate_condition(step[field], "tutorial step '%s' %s" % [sid, field], refs, errors)
	return errors


## Every name_key/desc_key referenced by content must exist in [param table].
static func validate_localization(content: Dictionary, table: Dictionary, locale: String) -> PackedStringArray:
	var errors := PackedStringArray()
	for group: String in LOCALIZED_GROUPS:
		for item_v: Variant in content.get(group, []):
			if typeof(item_v) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = item_v
			for key_field: String in ["name_key", "desc_key", "title_key", "button_key", "confirm_key", "opens_key", "done_key", "tree_key"]:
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


static func _validate_node(node: Dictionary, refs: Refs, own_ids: Dictionary, is_meta: bool,
		errors: PackedStringArray) -> void:
	var id := str(node.get("id", "?"))
	var kind := "meta node" if is_meta else "node"
	if not is_meta:
		if node.has("era_id") and not refs.eras.has(node["era_id"]):
			errors.append("node '%s': unknown era '%s'" % [id, node["era_id"]])
		if node.has("category") and not NODE_CATEGORIES.has(str(node["category"])):
			errors.append("node '%s': unknown category '%s'" % [id, node["category"]])
		if node.has("exclusive_group") and not _is_valid_id(str(node["exclusive_group"])):
			errors.append("node '%s': exclusive_group must be lower_snake_case" % id)
	if node.has("display_order") and not _is_number(node["display_order"]):
		errors.append("%s '%s': display_order must be a number" % [kind, id])
	if node.has("max_level") and (not _is_number(node["max_level"]) or int(node["max_level"]) < 1):
		errors.append("%s '%s': max_level must be >= 1" % [kind, id])
	if node.has("cost_growth") and (not _is_number(node["cost_growth"]) or float(node["cost_growth"]) < 1.0):
		errors.append("%s '%s': cost_growth must be >= 1" % [kind, id])
	if node.has("position"):
		var pos: Variant = node["position"]
		if typeof(pos) != TYPE_ARRAY or (pos as Array).size() != 2 or not _is_number(pos[0]) or not _is_number(pos[1]):
			errors.append("%s '%s': position must be [column, row]" % [kind, id])

	for cost_v: Variant in _as_array(node, "costs", id, errors):
		if typeof(cost_v) != TYPE_DICTIONARY:
			errors.append("%s '%s': cost entries must be objects" % [kind, id])
			continue
		var cost: Dictionary = cost_v
		if not refs.resources.has(cost.get("resource", "")):
			errors.append("%s '%s': cost uses unknown resource '%s'" % [kind, id, cost.get("resource")])
		var amount := BigNumber.from_variant(cost.get("amount"))
		if amount.is_zero() or amount.is_negative():
			errors.append("%s '%s': cost amount must be positive" % [kind, id])

	for field: String in ["prerequisites", "prerequisites_any", "unlocks"]:
		for ref: Variant in _as_array(node, field, id, errors):
			if not own_ids.has(ref):
				errors.append("%s '%s': %s references unknown node '%s'" % [kind, id, field, ref])
			elif str(ref) == id:
				errors.append("%s '%s': %s references itself" % [kind, id, field])

	for effect_v: Variant in _as_array(node, "effects", id, errors):
		if typeof(effect_v) != TYPE_DICTIONARY:
			errors.append("%s '%s': effects must be objects" % [kind, id])
			continue
		var effect: Dictionary = effect_v
		var type := str(effect.get("type", ""))
		if not EFFECT_SCHEMAS.has(type):
			errors.append("%s '%s': unknown effect type '%s'" % [kind, id, type])
			continue
		if is_meta and RESEARCH_ONLY_EFFECTS.has(type):
			errors.append("meta node '%s': effect '%s' is only allowed on research nodes" % [id, type])
		elif not is_meta and META_ONLY_EFFECTS.has(type):
			errors.append("node '%s': effect '%s' is only allowed on meta nodes" % [id, type])
		var schema: Dictionary = EFFECT_SCHEMAS[type]
		for param: String in schema:
			if not effect.has(param):
				errors.append("%s '%s': effect '%s' missing '%s'" % [kind, id, type, param])
				continue
			var problem := _check_ref(str(schema[param]), effect[param], refs)
			if not problem.is_empty():
				errors.append("%s '%s': effect '%s'.%s %s" % [kind, id, type, param, problem])


## Returns an empty string when [param value] is a valid reference of [param kind].
static func _check_ref(kind: String, value: Variant, refs: Refs) -> String:
	match kind:
		"number":
			if not _is_number(value) and not (typeof(value) == TYPE_STRING and BigNumber.parse(value).log10() > -INF):
				return "must be numeric"
		"resource":
			if not refs.resources.has(value):
				return "unknown resource '%s'" % value
		"era":
			if not refs.eras.has(value):
				return "unknown era '%s'" % value
		"node":
			if not refs.nodes.has(value):
				return "unknown node '%s'" % value
		"entry":
			if not refs.entries.has(value):
				return "unknown encyclopedia entry '%s'" % value
		"biome":
			if not refs.biomes.has(value):
				return "unknown biome '%s'" % value
		"prestige":
			if not refs.prestige.has(value):
				return "unknown prestige '%s'" % value
		"specialization":
			if not refs.specializations.has(value):
				return "unknown colony specialization '%s'" % value
		"planet":
			if not refs.planets.has(value):
				return "unknown planet '%s'" % value
		"world_flag":
			if not WORLD_FLAGS.has(str(value)):
				return "unknown world flag '%s'" % value
		"id":
			if not _is_valid_id(str(value)):
				return "must be lower_snake_case"
	return ""


static func _validate_entries(entries: Array, refs: Refs, discovered: Dictionary, errors: PackedStringArray) -> void:
	for entry_v: Variant in entries:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_v
		var id := str(entry.get("id", "?"))
		if entry.has("category") and not ENTRY_CATEGORIES.has(str(entry["category"])):
			errors.append("encyclopedia entry '%s': unknown category '%s'" % [id, entry["category"]])
		if entry.has("era_id") and not refs.eras.has(entry["era_id"]):
			errors.append("encyclopedia entry '%s': unknown era '%s'" % [id, entry["era_id"]])
		if not discovered.has(id) and not entry.has("requires"):
			errors.append("encyclopedia entry '%s': no research node discovers it" % id)


## Species conditions must be reachable in one run (see [Species]).
static func _validate_species(content: Dictionary, refs: Refs, discovered: Dictionary, errors: PackedStringArray) -> void:
	var era_order := {}
	for era_v: Variant in content.get("eras", []):
		if typeof(era_v) == TYPE_DICTIONARY:
			era_order[str((era_v as Dictionary).get("id", ""))] = float((era_v as Dictionary).get("order", 0))
	var node_defs := {}
	for node_v: Variant in content.get("research_nodes", []):
		if typeof(node_v) == TYPE_DICTIONARY:
			node_defs[str((node_v as Dictionary).get("id", ""))] = node_v
	var biome_count := maxi((content.get("biomes", []) as Array).size(), 1)
	# Territories go to the least used biome, so each gets an equal share.
	var max_per_biome := (content.get("territory_thresholds", []) as Array).size() / biome_count
	for entry_v: Variant in content.get("encyclopedia", []):
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		_validate_art(entry_v, errors)
		if not (entry_v as Dictionary).has("requires"):
			continue
		var entry: Dictionary = entry_v
		var id := str(entry.get("id", "?"))
		if typeof(entry["requires"]) != TYPE_DICTIONARY:
			errors.append("species '%s': requires must be an object" % id)
			continue
		var req: Dictionary = entry["requires"]
		if not entry.has("art"):
			errors.append("species '%s': has no art" % id)
		if discovered.has(id):
			errors.append("species '%s': also discovered by a research node" % id)
		var nodes: Array = _as_array(req, "nodes", id, errors)
		if nodes.is_empty():
			errors.append("species '%s': requires at least one research node" % id)
		var groups := {}
		for node: Variant in nodes:
			if not refs.nodes.has(node):
				errors.append("species '%s': unknown node '%s'" % [id, node])
				continue
			var def: Dictionary = node_defs[str(node)]
			if float(era_order.get(str(def.get("era_id", "")), 0)) > float(era_order.get(str(entry.get("era_id", "")), 0)):
				errors.append("species '%s': node '%s' belongs to a later era" % [id, node])
			var group := str(def.get("exclusive_group", ""))
			if not group.is_empty():
				if groups.has(group):
					errors.append("species '%s': needs two exclusive nodes of '%s'" % [id, group])
				groups[group] = true
		if req.has("planet") and not refs.planets.has(req["planet"]):
			errors.append("species '%s': unknown planet '%s'" % [id, req["planet"]])
		var biomes: Variant = req.get("biomes", {})
		if typeof(biomes) != TYPE_DICTIONARY:
			errors.append("species '%s': biomes must be an object" % id)
			continue
		for biome: Variant in (biomes as Dictionary):
			if not refs.biomes.has(biome):
				errors.append("species '%s': unknown biome '%s'" % [id, biome])
			var count: Variant = biomes[biome]
			if not _is_number(count) or int(count) < 1 or int(count) > max_per_biome:
				errors.append("species '%s': biome count must be 1..%d" % [id, max_per_biome])


static func _validate_art(entry: Dictionary, errors: PackedStringArray) -> void:
	if not entry.has("art"):
		return
	var id := str(entry.get("id", "?"))
	if typeof(entry["art"]) != TYPE_DICTIONARY:
		errors.append("entry '%s': art must be an object" % id)
		return
	var art: Dictionary = entry["art"]
	if not Species.ART_SHAPES.has(str(art.get("shape", ""))):
		errors.append("entry '%s': unknown art shape '%s'" % [id, art.get("shape", "")])
	var colors: Array = _as_array(art, "colors", id, errors)
	if colors.size() != 2 or colors.any(func(c: Variant) -> bool: return not Color.html_is_valid(str(c))):
		errors.append("entry '%s': art needs two html colors" % id)
	if art.has("features"):
		for feature: Variant in _as_array(art, "features", id, errors):
			if not Species.ART_FEATURES.has(str(feature)):
				errors.append("entry '%s': unknown art feature '%s'" % [id, feature])


## Every planet but the starting one gives its species forms (SpeciesVariants).
static func _validate_life(id: String, item: Dictionary, is_start: bool, errors: PackedStringArray) -> void:
	var life: Variant = item.get("life", {})
	if typeof(life) != TYPE_DICTIONARY:
		errors.append("planet '%s': life must be an object" % id)
		return
	var groups := {}
	for t: Variant in (life as Dictionary).get("traits", []):
		if not SpeciesVariants.TRAITS.has(t):
			errors.append("planet '%s': unknown life trait '%s'" % [id, t])
		else:
			groups[SpeciesVariants.TRAITS[t]] = true
	if not is_start and groups.size() < SpeciesVariants.TRAIT_COUNT:
		errors.append("planet '%s': life needs traits of at least %d groups" % [id, SpeciesVariants.TRAIT_COUNT])


static func _validate_biomes(content: Dictionary, refs: Refs, spreading: int, errors: PackedStringArray) -> void:
	for biome_v: Variant in content.get("biomes", []):
		if typeof(biome_v) != TYPE_DICTIONARY:
			continue
		var biome: Dictionary = biome_v
		var id := str(biome.get("id", "?"))
		var color: Variant = biome.get("color", [])
		if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3:
			errors.append("biome '%s': color must be [r, g, b]" % id)
		var bonus: Variant = biome.get("bonus", {})
		if typeof(bonus) != TYPE_DICTIONARY:
			errors.append("biome '%s': bonus must be an object" % id)
		else:
			var b: Dictionary = bonus
			if not refs.resources.has(b.get("resource", "")):
				errors.append("biome '%s': bonus uses unknown resource '%s'" % [id, b.get("resource")])
			if not _is_number(b.get("per_territory")) or float(b.get("per_territory", 0)) <= 0.0:
				errors.append("biome '%s': bonus.per_territory must be positive" % id)
	var thresholds: Array = content.get("territory_thresholds", [])
	var previous := BigNumber.zero()
	for t: Variant in thresholds:
		var value := BigNumber.from_variant(t)
		if not value.gt(previous):
			errors.append("territory thresholds must be positive and increasing")
			break
		previous = value
	if not (content.get("biomes", []) as Array).is_empty() and spreading != 1:
		errors.append("exactly one resource must spread territories (found %d)" % spreading)


static func _validate_prestige(items: Array, refs: Refs, resources: Array, milestones: Dictionary,
		errors: PackedStringArray) -> void:
	var persistent := {}
	for res: Variant in resources:
		if typeof(res) == TYPE_DICTIONARY and bool((res as Dictionary).get("persistent", false)):
			persistent[str((res as Dictionary).get("id", ""))] = true
	for item_v: Variant in items:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_v
		var id := str(item.get("id", "?"))
		if item.has("currency") and not persistent.has(item["currency"]):
			errors.append("prestige '%s': currency '%s' must be a persistent resource" % [id, item["currency"]])
		if item.has("unlock_milestone") and not milestones.has(item["unlock_milestone"]):
			errors.append("prestige '%s': no research node grants milestone '%s'" % [id, item["unlock_milestone"]])
		var gain: Variant = item.get("gain", {})
		if typeof(gain) != TYPE_DICTIONARY:
			errors.append("prestige '%s': gain must be an object" % id)
		else:
			var g: Dictionary = gain
			if not refs.resources.has(g.get("resource", "")):
				errors.append("prestige '%s': gain uses unknown resource '%s'" % [id, g.get("resource")])
			if BigNumber.from_variant(g.get("divisor", 0)).lte(BigNumber.zero()):
				errors.append("prestige '%s': gain.divisor must be positive" % id)
			var exponent := float(g.get("exponent", 0))
			if not _is_number(g.get("exponent")) or exponent <= 0.0 or exponent > 1.0:
				errors.append("prestige '%s': gain.exponent must be in (0, 1]" % id)
		if item.has("depth_bonus") and (not _is_number(item["depth_bonus"]) or float(item["depth_bonus"]) < 0.0):
			errors.append("prestige '%s': depth_bonus must be a non-negative number" % id)
		var bonus: Variant = item.get("milestone_bonus", {})
		if typeof(bonus) != TYPE_DICTIONARY:
			errors.append("prestige '%s': milestone_bonus must be an object" % id)
		else:
			for m: String in (bonus as Dictionary):
				if not milestones.has(m):
					errors.append("prestige '%s': milestone_bonus uses unknown milestone '%s'" % [id, m])
				if not _is_number(bonus[m]) or float(bonus[m]) < 0.0:
					errors.append("prestige '%s': milestone_bonus.%s must be a non-negative number" % [id, m])
		for field: String in ["reset_meta", "reset_currencies"]:
			var list: Variant = item.get(field, [])
			if typeof(list) != TYPE_ARRAY:
				errors.append("prestige '%s': %s must be an array" % [id, field])
				continue
			for v: Variant in list:
				if field == "reset_meta" and not refs.prestige.has(v):
					errors.append("prestige '%s': reset_meta has unknown prestige '%s'" % [id, v])
				elif field == "reset_currencies" and not persistent.has(v):
					errors.append("prestige '%s': reset_currencies has '%s', which is not a prestige currency" % [id, v])
				elif str(v) == id or str(v) == str(item.get("currency", "")):
					errors.append("prestige '%s': %s must not clear its own tree or currency" % [id, field])
		if bool(item.get("changes_planet", false)) and bool(item.get("resets_planet", false)):
			errors.append("prestige '%s': changes_planet and resets_planet exclude each other" % id)
		var eras: Variant = item.get("reset_eras", [])
		if typeof(eras) != TYPE_ARRAY or (eras as Array).is_empty():
			errors.append("prestige '%s': reset_eras must be a non-empty array" % id)
		else:
			for e: Variant in eras:
				if not refs.eras.has(e):
					errors.append("prestige '%s': reset_eras has unknown era '%s'" % [id, e])


## A procedural template's generator (GDD §12.2): controlled pools only, every
## factor positive, favoured and penalised ranges on the right side of 1.
static func _validate_generator(id: String, gen_v: Variant, refs: Refs, milestones: Dictionary, errors: PackedStringArray) -> void:
	if typeof(gen_v) != TYPE_DICTIONARY:
		errors.append("planet '%s': generator must be an object" % id)
		return
	var gen: Dictionary = gen_v
	var milestone := str(gen.get("depth_milestone", ""))
	if milestone.is_empty() or not milestones.has(milestone):
		errors.append("planet '%s': generator.depth_milestone must be a milestone a node grants" % id)
	for pool_name: String in ["bonus_pool", "penalty_pool"]:
		var pool: Variant = gen.get(pool_name, [])
		if typeof(pool) != TYPE_ARRAY or (pool as Array).is_empty():
			errors.append("planet '%s': generator.%s must be a non-empty array" % [id, pool_name])
			continue
		for entry_v: Variant in pool:
			var entry: Dictionary = entry_v if typeof(entry_v) == TYPE_DICTIONARY else {}
			var problem := _check_ref("resource", entry.get("resource"), refs)
			if not problem.is_empty():
				errors.append("planet '%s': generator.%s %s" % [id, pool_name, problem])
			var lo := float(entry.get("min", 0.0)) if _is_number(entry.get("min")) else -1.0
			var hi := float(entry.get("max", 0.0)) if _is_number(entry.get("max")) else -1.0
			var ok := lo > 1.0 and hi >= lo if pool_name == "bonus_pool" else lo > 0.0 and hi >= lo and hi < 1.0
			if not ok:
				errors.append("planet '%s': generator.%s '%s' has an invalid factor range" % [id, pool_name, entry.get("resource")])
	for count_name: String in ["bonus_count", "penalty_count", "sea_level"]:
		var r: Variant = gen.get(count_name, [])
		if typeof(r) != TYPE_ARRAY or (r as Array).size() != 2 or not _is_number(r[0]) or not _is_number(r[1]) or float(r[0]) > float(r[1]):
			errors.append("planet '%s': generator.%s must be [min, max]" % [id, count_name])
	var floor_v: Variant = gen.get("penalty_floor")
	if not _is_number(floor_v) or float(floor_v) <= 0.0 or float(floor_v) >= 1.0:
		errors.append("planet '%s': generator.penalty_floor must be between 0 and 1" % id)
	var palettes: Variant = gen.get("palettes", [])
	if typeof(palettes) != TYPE_ARRAY or (palettes as Array).is_empty():
		errors.append("planet '%s': generator.palettes must be a non-empty array" % id)


static func _validate_planets(items: Array, refs: Refs, milestones: Dictionary, errors: PackedStringArray) -> void:
	var first := ""
	var first_order := INF
	for item_v: Variant in items:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_v
		var id := str(item.get("id", "?"))
		if _is_number(item.get("order")) and float(item["order"]) < first_order:
			first_order = float(item["order"])
			first = id
		var milestone := str(item.get("unlock_milestone", ""))
		if not milestone.is_empty() and not milestones.has(milestone):
			errors.append("planet '%s': no research node grants milestone '%s'" % [id, milestone])
		if item.has("unlock_visited") and (not _is_number(item["unlock_visited"]) or int(item["unlock_visited"]) < 0
				or int(item["unlock_visited"]) >= items.size()):
			errors.append("planet '%s': unlock_visited must be between 0 and the number of other planets" % id)
		var visual: Variant = item.get("visual", {})
		if typeof(visual) != TYPE_DICTIONARY:
			errors.append("planet '%s': visual must be an object" % id)
		else:
			for key: String in ["ocean_color", "land_color", "atmosphere_color"]:
				var c: Variant = (visual as Dictionary).get(key, [])
				if typeof(c) != TYPE_ARRAY or (c as Array).size() != 3:
					errors.append("planet '%s': visual.%s must be [r, g, b]" % [id, key])
		if item.has("generator"):
			_validate_generator(id, item["generator"], refs, milestones, errors)
		var effects: Variant = item.get("effects", [])
		if typeof(effects) != TYPE_ARRAY:
			errors.append("planet '%s': effects must be an array" % id)
			continue
		for effect_v: Variant in effects:
			var effect: Dictionary = effect_v if typeof(effect_v) == TYPE_DICTIONARY else {}
			var type := str(effect.get("type", ""))
			if not PLANET_EFFECTS.has(type):
				errors.append("planet '%s': effect '%s' is not allowed on planets" % [id, type])
				continue
			var schema: Dictionary = EFFECT_SCHEMAS[type]
			for param: String in schema:
				var problem := _check_ref(str(schema[param]), effect.get(param), refs)
				if not problem.is_empty():
					errors.append("planet '%s': effect '%s'.%s %s" % [id, type, param, problem])
	if not first.is_empty():
		var start: Dictionary = {}
		for item_v: Variant in items:
			if typeof(item_v) == TYPE_DICTIONARY and str((item_v as Dictionary).get("id", "")) == first:
				start = item_v
		if not str(start.get("unlock_milestone", "")).is_empty() or int(start.get("unlock_visited", 0)) > 1:
			errors.append("planet '%s': the starting planet must not need a milestone" % first)
	for item_v: Variant in items:
		if typeof(item_v) == TYPE_DICTIONARY:
			var planet := str((item_v as Dictionary).get("id", "?"))
			_validate_life(planet, item_v, planet == first, errors)


static func _validate_achievements(items: Array, refs: Refs, milestones: Dictionary, errors: PackedStringArray) -> void:
	for item_v: Variant in items:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_v
		var id := str(item.get("id", "?"))
		var tiers: Variant = item.get("tiers", [])
		if typeof(tiers) != TYPE_ARRAY or (tiers as Array).is_empty():
			errors.append("achievement '%s': tiers must be a non-empty array" % id)
		else:
			var previous := 0.0
			for t: Variant in tiers:
				if not _is_number(t) or float(t) <= previous:
					errors.append("achievement '%s': tiers must be positive and increasing" % id)
					break
				previous = float(t)
		var cond_v: Variant = item.get("condition", {})
		if typeof(cond_v) != TYPE_DICTIONARY:
			errors.append("achievement '%s': condition must be an object" % id)
			continue
		var cond: Dictionary = cond_v
		var type := str(cond.get("type", ""))
		if not Achievements.CONDITION_SCHEMAS.has(type):
			errors.append("achievement '%s': unknown condition '%s'" % [id, type])
			continue
		var schema: Dictionary = Achievements.CONDITION_SCHEMAS[type]
		for param: String in schema:
			if not cond.has(param):
				errors.append("achievement '%s': condition missing '%s'" % [id, param])
				continue
			var problem := _check_ref(str(schema[param]), cond[param], refs)
			if not problem.is_empty():
				errors.append("achievement '%s': condition %s %s" % [id, param, problem])
		if cond.has("id") and type.begins_with("milestone") and not milestones.has(str(cond["id"])):
			errors.append("achievement '%s': no research node grants milestone '%s'" % [id, cond["id"]])


static func _validate_specializations(items: Array, refs: Refs, errors: PackedStringArray) -> void:
	for item_v: Variant in items:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = item_v
		var id := str(item.get("id", "?"))
		var color: Variant = item.get("color", [])
		if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3:
			errors.append("colony specialization '%s': color must be [r, g, b]" % id)
		var has_effect := _is_number(item.get("growth_per_level")) and float(item["growth_per_level"]) > 0.0
		for field: String in ["produces", "multiplies"]:
			var list: Variant = item.get(field, [])
			if typeof(list) != TYPE_ARRAY:
				errors.append("colony specialization '%s': %s must be an array" % [id, field])
				continue
			for e_v: Variant in list:
				var e: Dictionary = e_v if typeof(e_v) == TYPE_DICTIONARY else {}
				if not refs.resources.has(e.get("resource", "")):
					errors.append("colony specialization '%s': %s uses unknown resource '%s'" % [id, field, e.get("resource")])
				var key := "amount" if field == "produces" else "per_level"
				if not _is_number(e.get(key)) or float(e.get(key, 0)) <= 0.0:
					errors.append("colony specialization '%s': %s.%s must be positive" % [id, field, key])
				has_effect = true
		if not has_effect:
			errors.append("colony specialization '%s' has no effect" % id)


## Nodes sharing an exclusive_group are mutually exclusive paths (GDD §6.5):
## they must be in one era and nothing may require more than one of them.
static func _check_exclusive_groups(nodes: Array, errors: PackedStringArray) -> void:
	var group_of := {}
	var era_of_group := {}
	for node_v: Variant in nodes:
		if typeof(node_v) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = node_v
		var group := str(node.get("exclusive_group", ""))
		if group.is_empty():
			continue
		group_of[str(node.get("id", ""))] = group
		var era := str(node.get("era_id", ""))
		if era_of_group.has(group) and era_of_group[group] != era:
			errors.append("exclusive group '%s' spans several eras" % group)
		era_of_group[group] = era
	for node_v: Variant in nodes:
		if typeof(node_v) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = node_v
		var seen := {}
		for p: Variant in node.get("prerequisites", []):
			var group := str(group_of.get(str(p), ""))
			if group.is_empty():
				continue
			if seen.has(group):
				errors.append("node '%s' requires two paths of exclusive group '%s'" % [node.get("id"), group])
			seen[group] = true


static func _validate_condition(cond_v: Variant, where: String, refs: Refs, errors: PackedStringArray) -> void:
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
		var kind := str(schema[param])
		if kind == "number" and not _is_number(cond[param]):
			errors.append("%s: '%s' must be a number" % [where, param])
			continue
		var problem := _check_ref(kind, cond[param], refs)
		if not problem.is_empty():
			errors.append("%s: %s" % [where, problem])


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
		var any: Variant = node.get("prerequisites_any", [])
		var all: Array = (p as Array).duplicate() if typeof(p) == TYPE_ARRAY else []
		if typeof(any) == TYPE_ARRAY:
			all.append_array(any)
		prereqs[id] = all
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
			var deps: Array = (prereqs as Array).duplicate() if typeof(prereqs) == TYPE_ARRAY else []
			var any: Variant = node.get("prerequisites_any", [])
			if typeof(any) == TYPE_ARRAY:
				deps.append_array(any)
			graph[str(node.get("id", ""))] = deps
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
	return _ID_REGEX.search(id) != null


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
