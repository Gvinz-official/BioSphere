extends TestCase
## Pacing guards for the shipped content (GDD §4.3: first signs of life within
## about 15 minutes; Stage 2 proposal: a first planetary campaign of a few
## hours and a faster run after each Evolution Reset). Brackets are wide on
## purpose: they catch regressions, the real targets are set by playtests.


func _run(clicks_per_sec: float, target: String, prestige_at: String = "") -> ProgressionSimulator.Report:
	var sim := ProgressionSimulator.new()
	sim.clicks_per_sec = clicks_per_sec
	sim.target_milestone = target
	sim.prestige_at = prestige_at
	return sim.run(ContentDB.content, 12.0 * 3600.0)


func test_active_player_reaches_life_in_about_fifteen_minutes() -> void:
	var report := _run(3.0, "first_life")
	check(report.finished, "reaches first life")
	var minutes := report.time_of("milestone:first_life") / 60.0
	check(minutes >= 10.0 and minutes <= 20.0, "first life at %.1f min" % minutes)
	check(report.time_of("era:planetogenesis") < report.time_of("era:abiogenesis"))


func test_idle_player_has_no_dead_end() -> void:
	var report := _run(0.0, "planet_mature")
	check(report.finished, "automation alone completes the planet")
	check(report.time_of("milestone:first_life") / 60.0 <= 40.0, "idle path stays reasonable")
	check(report.time_of("milestone:planet_mature") / 3600.0 <= 8.0,
		"idle campaign at %.1f h" % (report.time_of("milestone:planet_mature") / 3600.0))


func test_first_campaign_length_and_era_order() -> void:
	var report := _run(3.0, "planet_mature")
	check(report.finished, "completes the planet")
	var hours := report.time_of("milestone:planet_mature") / 3600.0
	check(hours >= 2.5 and hours <= 6.0, "campaign at %.1f h" % hours)
	var previous := 0.0
	for era_id: String in ContentDB.content.era_ids().slice(1):
		var t := report.time_of("era:" + era_id)
		check(t > previous, "era %s in order" % era_id)
		# No single era may take more than an hour for an active player.
		check(t - previous <= 3600.0, "era %s took %.0f min" % [era_id, (t - previous) / 60.0])
		previous = t


func test_evolution_reset_pays_off() -> void:
	var report := _run(3.0, "planet_mature", "sapience")
	check(report.finished, "a second run completes the planet")
	check_eq(report.prestiges, 1)
	check(not report.prestige_gains.is_empty() and report.prestige_gains[0] >= 2.0,
		"reset at sapience grants a few points: %s" % str(report.prestige_gains))
	var first := report.run_time_of(1, "milestone:sapience")
	var second := report.run_time_of(2, "milestone:sapience")
	check(second < first * 0.85, "second run reaches sapience faster (%.0f vs %.0f min)" % [second / 60.0, first / 60.0])


func test_every_node_is_reachable() -> void:
	var sim := ProgressionSimulator.new()
	sim.target_milestone = "" # keep playing after the campaign to reach optional nodes
	sim.clicks_per_sec = 3.0
	var report := sim.run(ContentDB.content, 8.0 * 3600.0)
	var picked_path := 0
	for id in ContentDB.content.node_ids():
		if ContentDB.content.node(id).has("exclusive_group"):
			picked_path += 1 if report.events.has("node:" + id) else 0
			continue
		check(report.events.has("node:" + id), "node '%s' never purchased" % id)
	check_eq(picked_path, 1, "exactly one path to intelligence per run")


func test_each_path_to_intelligence_completes_the_campaign() -> void:
	for path: String in ["social_primates", "ocean_minds", "hive_minds"]:
		var sim := ProgressionSimulator.new()
		sim.target_milestone = "planet_mature"
		sim.preferred_paths = [path] as Array[String]
		var report := sim.run(ContentDB.content, 12.0 * 3600.0)
		check(report.finished and report.events.has("node:" + path), "path %s completes" % path)
