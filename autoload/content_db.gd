extends Node
## Read-only registry of content definitions (GDD §16.4).
##
## Loads every JSON file under data/eras, data/resources and
## data/research_nodes, validates them with [ContentValidator] and exposes
## lookups by stable ID. Saves store IDs only, never copies of definitions.

const SOURCES: Dictionary = {
	"eras": "res://data/eras",
	"resources": "res://data/resources",
	"research_nodes": "res://data/research_nodes",
}

var errors: PackedStringArray = PackedStringArray()

var _eras: Dictionary = {}
var _resources: Dictionary = {}
var _nodes: Dictionary = {}
var _content: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	_content = load_all()
	errors = ContentValidator.validate(_content)
	_eras = _index(_content["eras"])
	_resources = _index(_content["resources"])
	_nodes = _index(_content["research_nodes"])
	for e in errors:
		push_error("Content: " + e)


func is_valid() -> bool:
	return errors.is_empty()


func raw_content() -> Dictionary:
	return _content


## Reads all content files. Each file is a JSON object whose array under the
## group name ("eras", "resources", "research_nodes") is merged in.
static func load_all() -> Dictionary:
	var content := {}
	for group: String in SOURCES:
		var items: Array = []
		var dir_path: String = SOURCES[group]
		var files := DirAccess.get_files_at(dir_path)
		files.sort()
		for file_name in files:
			# Exported builds list "*.json.remap"/".import" variants; normalize.
			var clean := file_name.trim_suffix(".remap")
			if clean.get_extension() != "json":
				continue
			var path := dir_path.path_join(clean)
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(parsed) != TYPE_DICTIONARY:
				push_error("Content: %s is not a JSON object" % path)
				continue
			var root: Dictionary = parsed
			var arr: Variant = root.get(group, [])
			if typeof(arr) == TYPE_ARRAY:
				items.append_array(arr)
			else:
				push_error("Content: %s: '%s' must be an array" % [path, group])
		content[group] = items
	return content


func get_era(id: String) -> Dictionary:
	return _eras.get(id, {})


func get_resource_def(id: String) -> Dictionary:
	return _resources.get(id, {})


func get_node_def(id: String) -> Dictionary:
	return _nodes.get(id, {})


func era_ids_ordered() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _eras:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return float(_eras[a].get("order", 0)) < float(_eras[b].get("order", 0)))
	return ids


func resource_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _resources:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return float(_resources[a].get("display_order", 0)) < float(_resources[b].get("display_order", 0)))
	return ids


func node_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _nodes:
		ids.append(id)
	return ids


static func _index(items: Array) -> Dictionary:
	var out := {}
	for item: Variant in items:
		if typeof(item) == TYPE_DICTIONARY:
			var d: Dictionary = item
			var id := str(d.get("id", ""))
			if not id.is_empty():
				out[id] = d
	return out
