class_name ProgressionSimulator
extends RefCounted
## Plays the game with a simple bot to measure pacing (GDD §4.3, §22.2).
##
## The bot taps [member clicks_per_sec] times a second and, after each step,
## buys every affordable node: one-off discoveries first, then the cheapest
## repeatable levels. It approximates an attentive first-time player; it is a
## balance regression guard, not a model of every play style.

class Report:
	## Event id ("era:<id>", "milestone:<id>", "node:<id>") -> seconds when reached.
	var events: Dictionary = {}
	var finished: bool = false
	var sim_seconds: float = 0.0
	var purchases: int = 0

	func time_of(event_id: String) -> float:
		return float(events.get(event_id, INF))

	func summary() -> String:
		var lines := PackedStringArray()
		var keys := events.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(events[a]) < float(events[b]))
		for k: Variant in keys:
			var t := float(events[k])
			lines.append("%6.1f min  %s" % [t / 60.0, k])
		return "\n".join(lines)


var clicks_per_sec: float = 3.0
var step_sec: float = 1.0
## With clicks_per_sec == 0 (idle player), taps at this rate only until the
## first automatic production exists.
var idle_bootstrap_clicks_per_sec: float = 2.0
## Stop when this milestone is reached ("" = run until max time).
var target_milestone: String = "first_life"


func run(content: Content, max_seconds: float) -> Report:
	var report := Report.new()
	var model := GameModel.new(content)
	model.era_unlocked.connect(func(era_id: String) -> void:
		report.events["era:" + era_id] = model.play_time_sec)
	model.milestone_reached.connect(func(id: String) -> void:
		report.events["milestone:" + id] = model.play_time_sec)
	model.research_completed.connect(func(node_id: String, lvl: int) -> void:
		report.purchases += 1
		if lvl == 1:
			report.events["node:" + node_id] = model.play_time_sec)

	var click_budget := 0.0
	while model.play_time_sec < max_seconds:
		var cps := clicks_per_sec
		if cps <= 0.0 and model.rate(model.content.click_resource_id()).is_zero():
			cps = idle_bootstrap_clicks_per_sec
		click_budget += cps * step_sec
		while click_budget >= 1.0:
			model.click()
			click_budget -= 1.0
		model.tick(step_sec)
		_buy_all(model)
		if not target_milestone.is_empty() and model.milestone_times.has(target_milestone):
			report.finished = true
			break
	report.sim_seconds = model.play_time_sec
	return report


func _buy_all(model: GameModel) -> void:
	var bought := true
	var guard := 0
	while bought and guard < 200:
		guard += 1
		bought = false
		var best := ""
		var best_cost := INF
		for id in model.content.node_ids():
			if not model.can_purchase(id):
				continue
			if model.max_level(id) == 1:
				best = id
				break
			var c := _cost_weight(model, id)
			if c < best_cost:
				best_cost = c
				best = id
		if not best.is_empty():
			bought = model.purchase(best)


## Cheapest repeatable first, measured in seconds of production of each cost.
func _cost_weight(model: GameModel, id: String) -> float:
	var w := 0.0
	for cost in model.node_cost(id):
		var r := model.rate(cost["resource"])
		var a: BigNumber = cost["amount"]
		w += a.to_float() / maxf(r.to_float(), 0.01)
	return w
