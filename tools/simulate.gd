extends SceneTree
## Balance report: godot --headless --path . --script res://tools/simulate.gd
## Prints when each era and milestone is reached: the full first campaign (to
## the colonial network) for several tap rates, a run that resets at sapience,
## runs that perform a Planetary or Universal Reset and play on, and one
## first run (no meta-progression) on every planet, unknown worlds at
## several depths included.
## Pass "-- --nodes" to also list every node purchase.

const FINAL: String = "superstructures"
const GALACTIC: String = "galactic"
const COLONIES: String = "colonies_established"


func _initialize() -> void:
	var content := Content.from_raw(ContentLoader.load_all())
	var verbose := OS.get_cmdline_user_args().has("--nodes")
	for cps: float in [0.0, 3.0]:
		_report("first campaign, %.0f taps/s" % cps, content, cps, "", "evolution", "", verbose)
	_report("reset at sapience, 3 taps/s", content, 3.0, "sapience", "evolution", "", verbose)
	_report("planetary reset to Crucible, 3 taps/s", content, 3.0, COLONIES, "planetary", "crucible", verbose)
	_report("planetary reset to Thalassa, 3 taps/s", content, 3.0, COLONIES, "planetary", "thalassa", verbose)
	_report("universal reset, 3 taps/s", content, 3.0, GALACTIC, "universal", "", verbose)
	for planet in content.planet_ids():
		_report("first run on %s, 3 taps/s" % planet, content, 3.0, "", "evolution", "", false, planet)
	for depth: int in [3, 6, 10]:
		_report("unknown world seed 777 at depth %d, 3 taps/s" % depth, content, 3.0, "", "evolution", "", false,
			"procedural", 777, depth)
	quit()


func _report(title: String, content: Content, cps: float, prestige_at: String, prestige_id: String,
		planet: String, verbose: bool, start_planet: String = "", seed: int = 0, depth: int = 0) -> void:
	var sim := ProgressionSimulator.new()
	sim.clicks_per_sec = cps
	sim.target_milestone = FINAL
	sim.prestige_at = prestige_at
	sim.prestige_id = prestige_id
	sim.next_planet = planet
	sim.start_planet = start_planet
	sim.start_world_seed = seed
	sim.start_world_depth = depth
	var report := sim.run(content, 16.0 * 3600.0)
	print("=== %s: %s after %.1f min, %d purchases" % [
		title, "finished" if report.finished else "NOT finished", report.sim_seconds / 60.0, report.purchases])
	for line in report.summary().split("\n"):
		if verbose or not line.contains("node:"):
			print(line)
