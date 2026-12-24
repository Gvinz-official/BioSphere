class_name ResourcePanel
extends PanelContainer
## Unlocked resources with amounts and production per second (GDD §8.1:
## only what is unlocked is shown; the list grows with progress).

var model: GameModel
var _grid: GridContainer
var _rows: Dictionary = {} ## id -> {amount: Label, rate: Label}
var _shown: Array[String] = []


func _init(p_model: GameModel) -> void:
	model = p_model


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 2)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	refresh()


func _on_locale_changed(_code: String) -> void:
	_rebuild()


func refresh() -> void:
	var unlocked := model.unlocked_resource_ids()
	if unlocked != _shown:
		_shown = unlocked
		_rebuild()
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		(row["amount"] as Label).text = LocalizationManager.format_number(model.amount(id))
		var r := model.rate(id)
		(row["rate"] as Label).text = "" if r.is_zero() else tr(&"game.per_sec").format({"amount": LocalizationManager.format_number(r)})


func _rebuild() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_rows = {}
	for id in _shown:
		var name_label := Label.new()
		name_label.text = tr(StringName(model.content.name_key("resource", id)))
		name_label.theme_type_variation = "DimLabel"
		name_label.tooltip_text = tr(StringName(str(model.content.resource(id).get("desc_key", ""))))
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		var amount := Label.new()
		amount.add_theme_font_size_override("font_size", 20)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amount.custom_minimum_size = Vector2(80, 0)
		var rate := Label.new()
		rate.theme_type_variation = "DimLabel"
		rate.custom_minimum_size = Vector2(70, 0)
		for l: Label in [name_label, amount, rate]:
			_grid.add_child(l)
		_rows[id] = {"amount": amount, "rate": rate}
	refresh_values_only()


func refresh_values_only() -> void:
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		(row["amount"] as Label).text = LocalizationManager.format_number(model.amount(id))
