extends ActionLeaf
## Walks (and hops) toward the `target` vector on the blackboard.

## Seconds without progress before the bot tries a hop, then a dash.
const STUCK_HOP := 0.55
const STUCK_DASH := 1.30

var _last_pos := Vector3.INF
var _stuck := 0.0


func tick(actor: Node, blackboard: Blackboard) -> int:
	if actor:
		pass  # the addon passes its actor; the brain already holds the crab
	var brain: CrabBrain = blackboard.get_value("brain")
	var target_pos: Variant = blackboard.get_value("target")
	if brain == null or target_pos == null:
		return FAILURE
	var p: Vector3 = target_pos
	if brain.arrived(p):
		return SUCCESS

	var pos: Vector3 = brain.player.global_position
	var dt: float = brain.player.get_physics_process_delta_time()
	if _last_pos != Vector3.INF and pos.distance_to(_last_pos) < 0.02:
		_stuck += dt
	else:
		_stuck = maxf(0.0, _stuck - dt * 2.0)
	_last_pos = pos

	var dir := brain.steer_toward(p)
	brain.player.call("bot_input", dir)
	if brain.should_jump(p):
		brain.player.call("queue_jump")
	elif _stuck > STUCK_HOP:
		# blocked by a crate, a shrine or the lip of an island: hop over it
		brain.player.call("queue_jump")
		if _stuck > STUCK_DASH:
			brain.player.call("bot_dash")
			_stuck = 0.0
	return RUNNING
