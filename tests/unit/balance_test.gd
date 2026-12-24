extends TestCase
## Pacing guards for the shipped content (GDD §4.3: first signs of life within
## about 15 minutes). Brackets are wide on purpose: they catch regressions,
## the real target is set by playtests.


func _run(clicks_per_sec: float) -> ProgressionSimulator.Report:
	var sim := ProgressionSimulator.new()
	sim.clicks_per_sec = clicks_per_sec
	return sim.run(ContentDB.content, 2.0 * 3600.0)


func test_active_player_reaches_life_in_about_fifteen_minutes() -> void:
	var report := _run(3.0)
	check(report.finished, "reaches first life")
	var minutes := report.time_of("milestone:first_life") / 60.0
	check(minutes >= 10.0 and minutes <= 20.0, "first life at %.1f min" % minutes)
	check(report.time_of("era:planetogenesis") < report.time_of("era:abiogenesis"))


func test_idle_player_has_no_dead_end() -> void:
	var report := _run(0.0)
	check(report.finished, "automation alone reaches first life")
	check(report.time_of("milestone:first_life") / 60.0 <= 40.0, "idle path stays reasonable")


func test_every_node_is_reachable() -> void:
	var sim := ProgressionSimulator.new()
	sim.target_milestone = ""
	sim.clicks_per_sec = 3.0
	var report := sim.run(ContentDB.content, 2.0 * 3600.0)
	for id in ContentDB.content.node_ids():
		check(report.events.has("node:" + id), "node '%s' never purchased" % id)
