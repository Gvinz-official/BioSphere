extends SceneTree
## Balance report: godot --headless --path . --script res://tools/simulate.gd
## Prints when each era and milestone is reached for several click rates.


func _initialize() -> void:
	var content := Content.from_raw(ContentLoader.load_all())
	for cps: float in [0.0, 1.0, 3.0, 6.0]:
		var sim := ProgressionSimulator.new()
		sim.clicks_per_sec = cps
		var report := sim.run(content, 3.0 * 3600.0)
		print("=== %.0f taps/s: %s after %.1f min, %d purchases" % [
			cps, "finished" if report.finished else "NOT finished", report.sim_seconds / 60.0, report.purchases])
		print(report.summary())
	quit()
