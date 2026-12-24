class_name Tutorial
extends RefCounted
## Sequential, data-driven hints (GDD §4.2): one new mechanic at a time.
##
## Steps run in file order. A step is shown once its show_when condition holds
## and finishes when complete_when holds or the player dismisses it. Session
## events (opened views, planet rotation) are passed in [param events].


## Marks every step whose completion condition already holds, then returns
## the step to display, or an empty dictionary when nothing should be shown.
static func active_step(model: GameModel, events: Dictionary) -> Dictionary:
	for step in model.content.tutorial_steps():
		var id := str(step.get("id", ""))
		if model.tutorial_done.has(id):
			continue
		if evaluate(step.get("complete_when", {}), model, events):
			model.complete_tutorial_step(id)
			continue
		if evaluate(step.get("show_when", {}), model, events):
			return step
		return {}
	return {}


static func evaluate(cond_v: Variant, model: GameModel, events: Dictionary) -> bool:
	if typeof(cond_v) != TYPE_DICTIONARY:
		return false
	var cond: Dictionary = cond_v
	match str(cond.get("type", "")):
		"always":
			return true
		"resource_at_least":
			return model.amount(str(cond.get("resource", ""))).gte(BigNumber.from_variant(cond.get("amount", 0)))
		"research_level":
			return model.level(str(cond.get("node", ""))) >= int(cond.get("level", 1))
		"can_afford":
			return model.can_purchase(str(cond.get("node", "")))
		"world_flag":
			return model.has_flag(str(cond.get("flag", "")))
		"view_opened":
			return bool(events.get("view_opened:" + str(cond.get("view", "")), false))
		"world_rotated":
			return bool(events.get("world_rotated", false))
		"milestone":
			return model.milestone_times.has(str(cond.get("id", "")))
		"territories_at_least":
			return model.territories.size() >= int(cond.get("count", 0))
		"prestige_unlocked":
			return model.is_prestige_unlocked(str(cond.get("prestige", "")))
		"colonies_at_least":
			return model.colony_count() >= int(cond.get("count", 0))
	return false
