class_name ProgressionSimulator
extends RefCounted
## Plays the game with a simple bot to measure pacing (GDD §4.3, §22.2).
##
## The bot taps [member clicks_per_sec] times a second and, after each step,
## buys every affordable node: one-off discoveries first, then the cheapest
## repeatable levels. It approximates an attentive first-time player; it is a
## balance regression guard, not a model of every play style.
##
## Optionally the bot performs a prestige reset at [member prestige_at] and
## spends the currency on meta nodes (cheapest first), so repeat runs can be
## measured too. Once the early eras are done the step grows up to
## [member max_step_sec] while nothing is affordable, to keep long runs fast.

class Report:
	## Event id ("era:<id>", "milestone:<id>", "node:<id>") -> seconds when reached.
	var events: Dictionary = {}
	var finished: bool = false
	var sim_seconds: float = 0.0
	var purchases: int = 0
	var prestiges: int = 0
	var prestige_gains: Array[float] = []
	## Run number (1 = first run) -> {event id -> seconds since that run started}.
	var runs: Dictionary = {}

	func run_time_of(run: int, event_id: String) -> float:
		return float((runs.get(run, {}) as Dictionary).get(event_id, INF))

	func time_of(event_id: String) -> float:
		return float(events.get(event_id, INF))

	func summary() -> String:
		var lines := PackedStringArray()
		var keys := events.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(events[a]) < float(events[b]))
		for k: Variant in keys:
			var t := float(events[k])
			lines.append("%6.1f min  %s" % [t / 60.0, k])
		for run: int in runs:
			if run > 1:
				var r: Dictionary = runs[run]
				var parts := PackedStringArray()
				for k: String in r:
					if k.begins_with("milestone:"):
						parts.append("%s %.1f" % [k.trim_prefix("milestone:"), float(r[k]) / 60.0])
				lines.append("  run %d (min from reset): %s" % [run, ", ".join(parts)])
		if not prestige_gains.is_empty():
			lines.append("  prestige currency gained: %s" % str(prestige_gains))
		return "\n".join(lines)


var clicks_per_sec: float = 3.0
var step_sec: float = 1.0
## With clicks_per_sec == 0 (idle player), taps at this rate only until the
## first automatic production exists.
var idle_bootstrap_clicks_per_sec: float = 2.0
## Stop when this milestone is reached ("" = run until max time).
var target_milestone: String = "first_life"
## Milestone after which the bot resets ("" = never), and how many times.
var prestige_at: String = ""
var prestige_id: String = "evolution"
var max_prestiges: int = 1
var max_step_sec: float = 20.0
## Exclusive paths the bot picks when it has the choice (others are skipped).
var preferred_paths: Array[String] = []
## Adaptive stepping starts once this era is unlocked.
var adaptive_after_era: String = "early_ecosystems"
## Specialization the bot gives colony N (cycled); empty keeps the default.
var colony_plan: Array[String] = ["extraction", "infrastructure", "science", "support"]
## Planet chosen when the prestige changes planets ("" = keep the current one).
var next_planet: String = ""
## Planet the first run is played on ("" = the starting planet).
var start_planet: String = ""
## Seed and depth of the first run's world when [member start_planet] is procedural.
var start_world_seed: int = 0
var start_world_depth: int = 0
## The model of the last run, for diagnostics.
var last_model: GameModel


func run(content: Content, max_seconds: float) -> Report:
	var report := Report.new()
	var model := GameModel.new(content)
	if not start_planet.is_empty():
		model.planet_id = start_planet
		model.world_seed = start_world_seed
		model.world_depth = start_world_depth
		model.world_seed_depth = start_world_depth
		model._rebuild()
	last_model = model
	var run_index := [1]
	report.runs[1] = {}
	var record := func(event_id: String) -> void:
		if not report.events.has(event_id):
			report.events[event_id] = model.play_time_sec
		var r: Dictionary = report.runs[run_index[0]]
		if not r.has(event_id):
			r[event_id] = model.run_time_sec
	model.era_unlocked.connect(func(era_id: String) -> void: record.call("era:" + era_id))
	model.milestone_reached.connect(func(id: String) -> void: record.call("milestone:" + id))
	model.research_completed.connect(func(node_id: String, lvl: int) -> void:
		report.purchases += 1
		if lvl == 1:
			record.call("node:" + node_id))

	var click_budget := 0.0
	var step := step_sec
	while model.play_time_sec < max_seconds:
		var cps := clicks_per_sec
		if cps <= 0.0 and model.rate(model.content.click_resource_id()).is_zero():
			cps = idle_bootstrap_clicks_per_sec
		click_budget += cps * step
		var clicks := int(click_budget)
		click_budget -= clicks
		if clicks > 0:
			# Batched taps: identical to tapping one by one within a step.
			var gain := model.click_gain().mul_float(clicks - 1)
			model.click()
			model._produce(content.click_resource_id(), gain)
			model.total_clicks += clicks - 1
		model.tick(step)
		_plan_colonies(model)
		_buy_all(model)
		if not prestige_at.is_empty() and report.prestiges < max_prestiges \
				and model.modifiers.milestones.has(prestige_at) and model.can_prestige(prestige_id):
			report.prestige_gains.append(model.prestige_gain(prestige_id).to_float())
			model.perform_prestige(prestige_id, next_planet if model.prestige_changes_planet(prestige_id) else "")
			report.prestiges += 1
			record.call("prestige:%d" % report.prestiges)
			run_index[0] += 1
			report.runs[run_index[0]] = {}
			_buy_meta(model)
			continue
		if not target_milestone.is_empty() and model.modifiers.milestones.has(target_milestone) \
				and (prestige_at.is_empty() or report.prestiges >= max_prestiges):
			report.finished = true
			break
		step = _next_step(model)
	report.sim_seconds = model.play_time_sec
	return report


func _next_step(model: GameModel) -> float:
	if adaptive_after_era.is_empty() or not model.is_era_unlocked(adaptive_after_era):
		return step_sec
	var soonest := max_step_sec
	for id in model.content.node_ids():
		if model.node_state(id) == GameModel.NodeState.AVAILABLE:
			soonest = minf(soonest, model.seconds_until_affordable(id))
	return clampf(soonest, step_sec, max_step_sec)


func _plan_colonies(model: GameModel) -> void:
	if colony_plan.is_empty():
		return
	for i in model.colony_count():
		var spec := colony_plan[i % colony_plan.size()]
		if model.colony_spec(i) != spec:
			model.set_colony_specialization(i, spec)


func _buy_meta(model: GameModel) -> void:
	var bought := true
	while bought:
		bought = false
		var best := ""
		var best_cost := INF
		for id in model.content.meta_nodes_for(prestige_id):
			if not model.can_purchase_meta(id):
				continue
			var c := (model.meta_cost(id)[0]["amount"] as BigNumber).to_float()
			if c < best_cost:
				best_cost = c
				best = id
		if not best.is_empty():
			bought = model.purchase_meta(best)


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
			if not preferred_paths.is_empty() and model.content.node(id).has("exclusive_group") \
					and not preferred_paths.has(id):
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
