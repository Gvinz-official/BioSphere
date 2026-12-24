class_name GoalPanel
extends PanelContainer
## Current era and the next key discovery to aim for (GDD §22.1: the player
## always has a clear next goal), with progress toward its cost.

const FINAL_MILESTONE: String = "superstructures"
const PRESTIGE_ID: String = "evolution"
const UNIVERSAL_ID: String = "universal"

var model: GameModel
var _era: Label
var _goal: Label
var _progress: ProgressBar


func _init(p_model: GameModel) -> void:
	model = p_model


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	_era = Label.new()
	_era.theme_type_variation = "DimLabel"
	_era.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_era.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_era)
	_goal = Label.new()
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_goal)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(0, 8)
	_progress.max_value = 1.0
	col.add_child(_progress)
	get_viewport().size_changed.connect(_fit_width)
	_fit_width()
	refresh()


## Leaves room for the resource list and the menu button on narrow screens.
func _fit_width() -> void:
	_goal.custom_minimum_size.x = clampf(get_viewport_rect().size.x * 0.28, 220.0, 360.0)


## The first key node of the current era that is not yet researched.
static func goal_node(m: GameModel) -> String:
	for id in m.content.key_nodes_in_era(m.current_era()):
		if m.level(id) == 0:
			return id
	return ""


## Fraction of the goal's cost already held (the scarcest resource decides).
static func goal_progress(m: GameModel, node_id: String) -> float:
	var fraction := 1.0
	for cost in m.node_cost(node_id):
		var need: BigNumber = cost["amount"]
		var have := m.amount(cost["resource"])
		fraction = minf(fraction, clampf(have.div(need).to_float(), 0.0, 1.0) if not need.is_zero() else 1.0)
	return fraction


func refresh() -> void:
	var era_id := model.current_era()
	_era.text = tr(&"game.era").format({"name": tr(StringName(model.content.name_key("era", era_id)))})
	if model.unlocked_planet_ids().size() > 1:
		_era.text += " · " + tr(&"game.planet").format({
			"name": tr(StringName(model.content.name_key("planet", model.planet_id)))})
	var node_id := goal_node(model)
	if node_id.is_empty():
		if model.modifiers.milestones.has(FINAL_MILESTONE):
			_goal.text = tr(&"game.goal_universal") if model.can_prestige(UNIVERSAL_ID) else tr(&"game.goal_done")
		elif model.can_prestige(PRESTIGE_ID):
			_goal.text = tr(&"game.goal_prestige")
		else:
			_goal.text = ""
		_progress.visible = false
		return
	_goal.text = tr(&"game.goal") + ": " + tr(&"game.goal_next").format({
		"name": tr(StringName(model.content.name_key("node", node_id)))})
	_progress.visible = true
	_progress.value = goal_progress(model, node_id)
