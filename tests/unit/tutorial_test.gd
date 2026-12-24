extends TestCase


func _model() -> GameModel:
	return GameModel.new(ContentDB.content)


func test_first_step_shows_immediately() -> void:
	var step := Tutorial.active_step(_model(), {})
	check_eq(step.get("id"), "tap_atom")


func test_steps_advance_with_progress_and_events() -> void:
	var m := _model()
	for i in 10:
		m.click()
	var step := Tutorial.active_step(m, {})
	check_eq(step.get("id"), "open_research", "tap step completed by energy")
	step = Tutorial.active_step(m, {"view_opened:research": true})
	check_eq(step.get("id"), "first_research")
	check(m.tutorial_done.has("tap_atom") and m.tutorial_done.has("open_research"))
	m.purchase("particle_resonance")
	check_eq(Tutorial.active_step(m, {}).get("id"), "automation")


func test_step_waits_for_show_condition() -> void:
	var m := _model()
	m.complete_tutorial_step("tap_atom")
	check(Tutorial.active_step(m, {}).is_empty(), "open_research hidden until affordable")


func test_dismissed_steps_are_skipped() -> void:
	var m := _model()
	for step in m.content.tutorial_steps():
		m.complete_tutorial_step(str(step["id"]))
	check(Tutorial.active_step(m, {}).is_empty())
