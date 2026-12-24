extends SceneTree
## Balance report: godot --headless --path . --script res://tools/simulate.gd
## Prints when each era and milestone is reached: the full first campaign (to
## the colonial network) for several tap rates, a run that resets at sapience,
## and a run that performs a Planetary Reset and plays a second planet.
## Pass "-- --nodes" to also list every node purchase.

const FINAL: String = "colonies_established"


func _initialize() -> void:
	var content := Content.from_raw(ContentLoader.load_all())
	var verbose := OS.get_cmdline_user_args().has("--nodes")
	for cps: float in [0.0, 3.0]:
		_report("first campaign, %.0f taps/s" % cps, content, cps, "", "evolution", "", verbose)
	_report("reset at sapience, 3 taps/s", content, 3.0, "sapience", "evolution", "", verbose)
	_report("planetary reset to Crucible, 3 taps/s", content, 3.0, FINAL, "planetary", "crucible", verbose)
	_report("planetary reset to Thalassa, 3 taps/s", content, 3.0, FINAL, "planetary", "thalassa", verbose)
	quit()


func _report(title: String, content: Content, cps: float, prestige_at: String, prestige_id: String,
		planet: String, verbose: bool) -> void:
	var sim := ProgressionSimulator.new()
	sim.clicks_per_sec = cps
	sim.target_milestone = FINAL
	sim.prestige_at = prestige_at
	sim.prestige_id = prestige_id
	sim.next_planet = planet
	var report := sim.run(content, 16.0 * 3600.0)
	print("=== %s: %s after %.1f min, %d purchases" % [
		title, "finished" if report.finished else "NOT finished", report.sim_seconds / 60.0, report.purchases])
	for line in report.summary().split("\n"):
		if verbose or not line.contains("node:"):
			print(line)
