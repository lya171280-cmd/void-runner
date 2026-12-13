extends GutTest
## Verifies the level table is internally consistent: every stage has a start
## island, a goal index that exists, positive time, and gaps the crab can clear.

const MAX_JUMP_GAP := 4.6  # metres a plain running jump clears (JUMP_V 10.2, WALK 6.6)
const MAX_DASH_GAP := 7.0  # metres with dash-jump


func test_three_stages() -> void:
	assert_eq(StageData.count(), 3, "ثلاث مراحل")


func test_stage_fields() -> void:
	for i in StageData.count():
		var d := StageData.get_level(i)
		assert_true(d.has("id"), "stage %d has id" % i)
		assert_gt(float(d["time"]), 60.0, "stage %d time positive" % i)
		assert_gt(int(d["shells"]), 0, "stage %d wants shells" % i)


func test_goal_index_valid() -> void:
	for i in StageData.count():
		var d := StageData.get_level(i)
		var islands: Array = d["islands"]
		var goal := int(d["goal"])
		assert_true(goal >= 0 and goal < islands.size(), "stage %d goal index in range" % i)


func test_every_island_has_radius_and_height() -> void:
	for i in StageData.count():
		var islands: Array = StageData.get_level(i)["islands"]
		for k in islands.size():
			var row: Array = islands[k]
			assert_eq(row.size(), 4, "stage %d island %d has [x,z,r,y]" % [i, k])
			assert_gt(float(row[2]), 2.0, "stage %d island %d radius sane" % [i, k])


func test_gaps_are_jumpable() -> void:
	for i in StageData.count():
		var islands: Array = StageData.get_level(i)["islands"]
		for k in range(islands.size() - 1):
			var a: Array = islands[k]
			var b: Array = islands[k + 1]
			var dist := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).length()
			var gap := dist - float(a[2]) - float(b[2])
			assert_lt(gap, MAX_DASH_GAP, "stage %d: gap %d->%d = %.1f m" % [i, k, k + 1, gap])
			if k + 1 == int(StageData.get_level(i)["goal"]):
				pass  # the goal hop is allowed to need a dash
			else:
				assert_lt(
					gap,
					MAX_JUMP_GAP,
					"stage %d: hop %d->%d must not need a dash (%.1f m)" % [i, k, k + 1, gap]
				)


func test_stage_names_localised() -> void:
	var ar := StageData.stage_name(0)
	assert_true(ar.length() > 0, "nom non vide")
	assert_eq(StageData.stage_counter(0), "1/3")
