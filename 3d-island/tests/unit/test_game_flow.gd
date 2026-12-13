extends GutTest
## The run/session state machine is now a real Godot State Chart
## (addons/godot_state_charts). These tests are the reason it exists: the old
## hand-rolled `enum State` had no way to test that pause→resume is legal and
## pause→clear is not.

var flow: GameFlow


func before_each() -> void:
	flow = GameFlow.new()
	add_child_autofree(flow)
	await wait_frames(1)


func test_chart_builds_with_every_phase() -> void:
	assert_true(flow.available, "Godot State Charts loaded")
	assert_eq(flow.current, "menu")


func test_start_moves_to_playing() -> void:
	flow.fire("start")
	await wait_frames(1)
	assert_eq(flow.current, "playing")


func test_pause_and_resume_round_trip() -> void:
	flow.fire("start")
	await wait_frames(1)
	flow.fire("pause")
	await wait_frames(1)
	assert_eq(flow.current, "paused")
	flow.fire("resume")
	await wait_frames(1)
	assert_eq(flow.current, "playing")


func test_illegal_transition_is_ignored() -> void:
	# a stage cannot "clear" straight from the menu: no such transition exists
	flow.fire("stage_cleared")
	await wait_frames(1)
	assert_eq(flow.current, "menu", "menu has no stage_cleared transition")


func test_clear_then_next_stage_returns_to_playing() -> void:
	flow.fire("start")
	await wait_frames(1)
	flow.fire("stage_cleared")
	await wait_frames(1)
	assert_eq(flow.current, "clear")
	flow.fire("next_stage")
	await wait_frames(1)
	assert_eq(flow.current, "playing")


func test_failure_paths_from_game_over() -> void:
	flow.fire("start")
	await wait_frames(1)
	flow.fire("stage_failed")
	await wait_frames(1)
	assert_eq(flow.current, "gameover")
	flow.fire("retry")
	await wait_frames(1)
	assert_eq(flow.current, "playing")
	flow.fire("stage_failed")
	await wait_frames(1)
	flow.fire("to_menu")
	await wait_frames(1)
	assert_eq(flow.current, "menu")


func test_phase_signal_reports_previous() -> void:
	var seen: Array = []
	flow.phase_changed.connect(func(now: String, prev: String) -> void: seen.append([prev, now]))
	flow.fire("start")
	await wait_frames(1)
	assert_eq(seen, [["menu", "playing"]])
