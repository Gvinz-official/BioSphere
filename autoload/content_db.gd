extends Node
## Read-only registry of content definitions (GDD §16.4).
##
## Loads and validates data/ at startup and exposes it as a [Content].
## Saves store IDs only, never copies of definitions.

var errors: PackedStringArray = PackedStringArray()
var content: Content


func _ready() -> void:
	reload()


func reload() -> void:
	var raw := ContentLoader.load_all()
	errors = ContentValidator.validate(raw)
	content = Content.from_raw(raw)
	for e in errors:
		push_error("Content: " + e)


func is_valid() -> bool:
	return errors.is_empty()
