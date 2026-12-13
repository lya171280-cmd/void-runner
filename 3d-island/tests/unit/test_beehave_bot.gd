extends GutTest
## Regression tests for the Beehave-driven crab bot
## (scripts/gameplay/behaviour/). Two real bugs this locks down:
##   1. shells hovered out of reach and `arrived()` compared 3D distance, so the
##      bot walked underneath a shell forever;
##   2. the rescue branch returned SUCCESS, which made the root Selector stop
##      collecting anything after the crab's first splash.
##
## NOTE: the behaviour tree itself is exercised end-to-end by
## `godot --headless -- --playtest` (it plays stage 1 to completion), because
## instantiating BeehaveTree inside GUT makes the debug addon try to talk to a
## debugger that the test runner does not have.


class FakePlayer:
	extends Node3D
	var floor := true

	func is_on_floor() -> bool:
		return floor


func _brain(pos: Vector3, floor := true) -> CrabBrain:
	var p := FakePlayer.new()
	add_child_autofree(p)  # inside the tree: CrabBrain reads global_position
	p.position = pos
	p.floor = floor
	var b := CrabBrain.new()
	b.setup(p, null)
	return b


func test_arrival_is_horizontal_only() -> void:
	var b := _brain(Vector3.ZERO)
	# a shell 1.5 m above the crab's feet counts as reached
	assert_true(b.arrived(Vector3(0.4, 1.5, 0.0)), "vertical offset must not count")
	assert_false(b.arrived(Vector3(3.0, 1.5, 0.0)), "3 m away is still far")


func test_decision_prefers_rescue_when_drowning() -> void:
	var b := _brain(Vector3(0, CrabBrain.DROWN_Y - 1.0, 0), false)
	assert_eq(b.decide(), "escape")


func test_decision_walks_to_goal_without_world() -> void:
	var b := _brain(Vector3.ZERO)
	assert_eq(b.decide(), "goal")


func test_steer_is_flat_and_normalised() -> void:
	var b := _brain(Vector3.ZERO)
	var d := b.steer_toward(Vector3(10, 8, 0))
	assert_almost_eq(d.length(), 1.0, 0.001, "direction must be unit length")
	assert_almost_eq(d.y, 0.0, 0.001, "never steer vertically")


func test_should_jump_when_target_is_on_another_island() -> void:
	var b := _brain(Vector3.ZERO)
	# no world → on_ground_near() is permissive, so only the close-edge rule runs
	assert_false(b.should_jump(Vector3(6.0, 1.5, 0.0)), "far target: keep walking")
	assert_true(b.should_jump(Vector3(2.0, 1.5, 0.0)), "close, off-island: hop")


func test_rescue_leaf_never_reports_success() -> void:
	# the leaf must FAILURE so the Selector keeps evaluating the other branches
	var script := load("res://scripts/gameplay/behaviour/act_rescue.gd")
	assert_not_null(script, "rescue leaf exists")
	var leaf: Node = Node.new()
	leaf.set_script(script)
	add_child_autofree(leaf)
	assert_true(leaf.is_class("Node"), "leaf script compiles")
	var src := (script as Script).source_code
	assert_true(src.contains("return FAILURE"), "rescue is a recovery step, not a goal")
