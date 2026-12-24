class_name ResourcePanel
extends PanelContainer
## Unlocked resources with amounts and production per second (GDD §8.1:
## only what is unlocked is shown; the list grows with progress).
##
## Once the list gets long, only resources that matter now are shown (the
## current and previous era, anything a researchable node in the current era
## costs, the resource that spreads territories, prestige currencies); a
## toggle reveals the rest.

const COMPACT_AFTER: int = 9

var model: GameModel
var _grid: GridContainer
var _rows: Dictionary = {} ## id -> {amount: Label, rate: Label}
var _shown: Array[String] = []
var _show_all: bool = false
var _toggle: Button


func _init(p_model: GameModel) -> void:
	model = p_model


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 2)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	col.add_child(_grid)
	_toggle = Button.new()
	_toggle.name = "ResourcesToggle"
	_toggle.flat = true
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.add_theme_font_size_override("font_size", UiTheme.font(14))
	_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_toggle.pressed.connect(_on_toggle_pressed)
	col.add_child(_toggle)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	refresh()


func _on_locale_changed(_code: String) -> void:
	_rebuild()


func _on_toggle_pressed() -> void:
	_show_all = not _show_all
	refresh()


## Resources worth showing right now (all of them when the list is short).
func visible_ids() -> Array[String]:
	var unlocked := model.unlocked_resource_ids()
	if _show_all or unlocked.size() <= COMPACT_AFTER:
		return unlocked
	var current := model.content.era_index(model.current_era())
	var needed := {}
	for node_id in model.content.nodes_in_era(model.current_era()):
		if model.node_state(node_id) == GameModel.NodeState.AVAILABLE:
			for cost in model.node_cost(node_id):
				needed[cost["resource"]] = true
	var out: Array[String] = []
	for id in unlocked:
		var def := model.content.resource(id)
		if bool(def.get("persistent", false)) or bool(def.get("spreads_territory", false)) or needed.has(id) \
				or model.content.era_index(str(def.get("era_id", ""))) >= current - 1:
			out.append(id)
	return out


func refresh() -> void:
	var visible := visible_ids()
	var total := model.unlocked_resource_ids().size()
	_toggle.visible = total > COMPACT_AFTER
	_toggle.text = tr(&"game.resources_less") if _show_all else tr(&"game.resources_all").format({"count": total})
	if visible != _shown:
		_shown = visible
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
		amount.add_theme_font_size_override("font_size", UiTheme.font(20 if _shown.size() <= COMPACT_AFTER else 17))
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
