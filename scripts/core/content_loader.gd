class_name ContentLoader
extends RefCounted
## Reads content JSON from data/. Each file is a JSON object; the array under
## the group name ("eras", "resources", ...) is merged across files in name order.

const SOURCES: Dictionary = {
	"eras": "res://data/eras",
	"resources": "res://data/resources",
	"research_nodes": "res://data/research_nodes",
	"tutorial_steps": "res://data/tutorial",
	"encyclopedia": "res://data/encyclopedia",
	"biomes": "res://data/biomes",
	"territory_thresholds": "res://data/biomes",
	"meta_nodes": "res://data/meta_nodes",
	"prestige": "res://data/prestige",
	"planets": "res://data/planets",
	"colony_specializations": "res://data/colonies",
	"achievements": "res://data/achievements",
}


static func load_all() -> Dictionary:
	var content := {}
	for group: String in SOURCES:
		var items: Array = []
		var dir_path: String = SOURCES[group]
		var files := DirAccess.get_files_at(dir_path)
		files.sort()
		for file_name in files:
			# Exported builds may list "*.remap" variants; normalize.
			var clean := file_name.trim_suffix(".remap")
			if clean.get_extension() != "json":
				continue
			var path := dir_path.path_join(clean)
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(parsed) != TYPE_DICTIONARY:
				push_error("Content: %s is not a JSON object" % path)
				continue
			var arr: Variant = (parsed as Dictionary).get(group, [])
			if typeof(arr) == TYPE_ARRAY:
				items.append_array(arr)
			else:
				push_error("Content: %s: '%s' must be an array" % [path, group])
		content[group] = items
	return content
