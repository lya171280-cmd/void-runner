extends ActionLeaf
## Walks toward the goal shrine once every shell is collected.


func tick(actor: Node, blackboard: Blackboard) -> int:
	if actor:
		pass  # the addon passes its actor; the brain already holds the crab
	var brain: CrabBrain = blackboard.get_value("brain")
	if brain == null or brain.goal_node() == null:
		return FAILURE
	var p := brain.goal_node().global_position
	if brain.arrived(Vector3(p.x, brain.player.global_position.y, p.z)):
		brain.player.call("bot_input", Vector2.ZERO)
		return SUCCESS
	brain.player.call("bot_input", brain.steer_toward(p))
	if brain.should_jump(p):
		brain.player.call("queue_jump")
	return RUNNING
