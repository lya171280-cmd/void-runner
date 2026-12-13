class_name CrabBrain
extends RefCounted
## Pure decision logic for a bot-controlled crab, driven by a **Beehave**
## behaviour tree (addons/beehave).
##
## The tree lives in `scripts/gameplay/behaviour/crab_bot.tscn` and only calls
## into this object through the `BotContext` leaves, so the *decision* rules are
## plain, testable GDScript with no scene dependencies:
##
##   Selector
##     ├─ Sequence "escape the sea"      → if drowning: dash back to nearest top
##     ├─ Sequence "grab a shell"        → if shell in sight: walk + jump to it
##     └─ Sequence "go to the goal"      → otherwise: walk + jump to the shrine
##
## Why this matters for the game: it powers the automated smoke test
## (`-- --playtest`) AND gives the level designer a "play the level for me"
## switch, which caught the 8 m gap that no human jump could clear.

const ARRIVE := 1.1
const JUMP_LEAD := 2.2
const DROWN_Y := -6.0

var player: Node3D  # usually CrabPlayer; Node3D so tests can stub it
var world: IslandWorld
## Blackboard-backed state, mirrored here so tests can read it.
var decided := "idle"


func setup(p: Node3D, w: IslandWorld) -> void:
	player = p
	world = w


# ------------------------------------------------------------------ queries
func is_drowning() -> bool:
	return player != null and player.global_position.y < DROWN_Y


func nearest_shell() -> Node3D:
	if world == null:
		return null
	var best: Node3D = null
	var best_d := INF
	for i in world.level_root.get_child_count():
		var c := world.level_root.get_child(i)
		if c is ShellPickup and not (c as ShellPickup).is_taken():
			var d := player.global_position.distance_to((c as Node3D).global_position)
			if d < best_d:
				best_d = d
				best = c
	return best


func goal_node() -> Node3D:
	return world.goal if world else null


## True when the crab stands on the same island as `point` (horizontal test
## against the island table, so it also works when the island is smaller than
## the shell's offset).
func on_ground_near(point: Vector3) -> bool:
	if player == null or not player.call("is_on_floor"):
		return false
	if world == null:
		return false
	var info := world.nearest_island(player.global_position)
	if info.is_empty():
		return true
	var centre: Vector3 = info["center"]
	var radius: float = info["radius"]
	return Vector2(point.x - centre.x, point.z - centre.z).length() < radius + 0.6


## Movement vector (camera independent: bot walks in world space) toward a point.
func steer_toward(point: Vector3) -> Vector2:
	var d := point - player.global_position
	return Vector2(d.x, d.z).limit_length(1.0)


func should_jump(point: Vector3) -> bool:
	var flat := (
		Vector2(point.x - player.global_position.x, point.z - player.global_position.z).length()
	)
	# jump when close to the edge of the current island and the target is beyond
	if not on_ground_near(point) and flat < 3.0:
		return true
	if not player.is_on_floor():
		# mid-air: double jump if falling and still short of the goal
		if (player.get("velocity") as Vector3).y < -2.0 and flat > 1.2:
			return true
	return false


func arrived(point: Vector3) -> bool:
	# horizontal test: shells hover ~1.5 m above the sand, so a 3D distance
	# check would report "far" while the crab is already standing under it
	var flat := (
		Vector2(point.x - player.global_position.x, point.z - player.global_position.z).length()
	)
	return flat < ARRIVE


## One-shot decision string used by the bot driver and by tests.
func decide() -> String:
	if player == null:
		return "idle"
	if is_drowning():
		decided = "escape"
		return decided
	var shell := nearest_shell()
	if shell != null:
		decided = "shell"
		return decided
	decided = "goal"
	return decided
