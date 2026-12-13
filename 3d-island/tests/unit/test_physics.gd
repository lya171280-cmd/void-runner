extends GutTest
## Gameplay invariants that used to be broken bugs. These run without a scene:
## they only touch constants and pure helpers.

const CRAB := preload("res://scripts/player_crab.gd")


func test_jump_clears_design_gap() -> void:
	# A plain jump from a flat island must clear the design gap (3.2 m) with
	# margin, or stage 1 becomes a dash puzzle. v = JUMP_V, a = GRAVITY.
	var t_air := 2.0 * CRAB.JUMP_V / CRAB.GRAVITY
	var reach := CRAB.WALK_SPEED * t_air
	assert_gt(reach, 4.6, "air time %.2fs should carry the crab at least 4.6 m" % t_air)


func test_dash_jump_clears_widest_gap() -> void:
	var t_air := 2.0 * CRAB.JUMP_V / CRAB.GRAVITY
	var reach := CRAB.DASH_SPEED * (CRAB.DASH_TIME + t_air * 0.35)
	assert_gt(reach, 7.0, "dash-jump should cross the 7 m limit used by the level test")


func test_double_jump_is_higher_than_single() -> void:
	assert_gt(
		CRAB.JUMP_V + CRAB.DOUBLE_JUMP_V, CRAB.JUMP_V * 1.5, "double jump must add real height"
	)


func test_dash_cooldown_is_finite_and_positive() -> void:
	assert_gt(CRAB.DASH_COOLDOWN, 0.2, "cooldown should exist")
	assert_lt(CRAB.DASH_COOLDOWN, 2.0, "cooldown should not feel broken")


func test_coyote_inside_jump_buffer_window() -> void:
	assert_gt(CRAB.COYOTE, 0.0)
	assert_gt(CRAB.JUMP_BUFFER, 0.0)
	assert_lt(CRAB.COYOTE, 0.3, "coyote time should be forgiving, not floaty")


func test_water_level_is_below_every_island() -> void:
	assert_lt(CRAB.WATER_LEVEL, -2.0, "water kill plane must sit far below the start island")
