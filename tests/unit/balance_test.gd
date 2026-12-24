extends TestCase
## Pacing guards for the shipped content (GDD §4.3: first signs of life within
## about 15 minutes; Stage 2-3 proposal: a first campaign to the colonial
## network of about five hours and a faster run after each reset). Brackets are wide on
## purpose: they catch regressions, the real targets are set by playtests.


const FINAL: String = "multiverse"
const GALACTIC: String = "galactic"
const COLONIES: String = "colonies_established"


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
	var report := _run(0.0, FINAL)
	check(report.finished, "automation alone completes the campaign")
	check(report.time_of("milestone:first_life") / 60.0 <= 40.0, "idle path stays reasonable")
	check(report.time_of("milestone:" + FINAL) / 3600.0 <= 11.0,
		"idle campaign at %.1f h" % (report.time_of("milestone:" + FINAL) / 3600.0))


func test_first_campaign_length_and_era_order() -> void:
	var report := _run(3.0, FINAL)
	check(report.finished, "completes the campaign")
	var hours := report.time_of("milestone:" + FINAL) / 3600.0
	check(hours >= 6.0 and hours <= 10.0, "campaign at %.1f h" % hours)
	var eras := ContentDB.content.era_ids()
	var previous := 0.0
	for i in range(1, eras.size() + 1):
		# An era lasts from its unlock to the next one (the last: to the final milestone).
		var label := eras[i - 1]
		var t := report.time_of("era:" + eras[i]) if i < eras.size() else report.time_of("milestone:" + FINAL)
		check(t > previous, "era %s in order" % label)
		# No single era may take more than an hour for an active player.
		check(t - previous <= 3600.0, "era %s took %.0f min" % [label, (t - previous) / 60.0])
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


func test_planetary_reset_pays_off() -> void:
	var sim := ProgressionSimulator.new()
	sim.target_milestone = COLONIES
	sim.prestige_at = COLONIES
	sim.prestige_id = "planetary"
	sim.next_planet = "crucible"
	var report := sim.run(ContentDB.content, 14.0 * 3600.0)
	check(report.finished, "a second planet completes the campaign")
	check(not report.prestige_gains.is_empty() and report.prestige_gains[0] >= 8.0,
		"a planetary reset grants enough points for several nodes: %s" % str(report.prestige_gains))
	var first := report.run_time_of(1, "milestone:" + COLONIES)
	var second := report.run_time_of(2, "milestone:" + COLONIES)
	check(second < first, "the second planet is faster despite starting from the atom (%.0f vs %.0f min)" % [
		second / 60.0, first / 60.0])
	check(report.run_time_of(2, "milestone:first_life") / 60.0 <= 15.0, "life on the new planet comes quickly")


func test_universal_reset_pays_off() -> void:
	var sim := ProgressionSimulator.new()
	sim.target_milestone = GALACTIC
	sim.prestige_at = GALACTIC
	sim.prestige_id = "universal"
	var report := sim.run(ContentDB.content, 16.0 * 3600.0)
	check(report.finished, "a second universe reaches the galaxy again")
	check(not report.prestige_gains.is_empty() and report.prestige_gains[0] >= 5.0,
		"a universal reset grants a few points: %s" % str(report.prestige_gains))
	var first := report.run_time_of(1, "milestone:" + GALACTIC)
	var second := report.run_time_of(2, "milestone:" + GALACTIC)
	check(second < first * 0.85, "the second universe is faster (%.0f vs %.0f min)" % [second / 60.0, first / 60.0])


## The harshest planet must still be playable without any meta-progression.
func test_harshest_planet_completes_without_meta() -> void:
	var sim := ProgressionSimulator.new()
	sim.target_milestone = FINAL
	sim.start_planet = "nox"
	var report := sim.run(ContentDB.content, 12.0 * 3600.0)
	check(report.finished, "Nox reaches the multiverse in %.1f h" % (report.sim_seconds / 3600.0))
	check(report.time_of("milestone:first_life") / 60.0 <= 30.0, "life on Nox at %.0f min" % (report.time_of("milestone:first_life") / 60.0))


func test_every_node_is_reachable() -> void:
	var sim := ProgressionSimulator.new()
	sim.target_milestone = "" # keep playing after the campaign to reach optional nodes
	sim.clicks_per_sec = 3.0
	var report := sim.run(ContentDB.content, 10.0 * 3600.0)
	var picked_path := 0
	for id in ContentDB.content.node_ids():
		if ContentDB.content.node(id).has("exclusive_group"):
			picked_path += 1 if report.events.has("node:" + id) else 0
			continue
		check(report.events.has("node:" + id), "node '%s' never purchased" % id)
	check_eq(picked_path, 1, "exactly one path to intelligence per run")
	# Collecting must not stall (GDD §11.1): one run finds every common species.
	var m := sim.last_model
	for id in m.content.species_ids():
		if not Species.is_rare(m.content.entry(id)):
			check(m.is_discovered(id), "common species '%s' never appeared" % id)


func test_each_path_to_intelligence_completes_the_campaign() -> void:
	for path: String in ["social_primates", "ocean_minds", "hive_minds"]:
		var sim := ProgressionSimulator.new()
		sim.target_milestone = "planet_mature"
		sim.preferred_paths = [path] as Array[String]
		var report := sim.run(ContentDB.content, 12.0 * 3600.0)
		check(report.finished and report.events.has("node:" + path), "path %s completes" % path)
