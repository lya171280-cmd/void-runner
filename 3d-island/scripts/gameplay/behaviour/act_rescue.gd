extends ActionLeaf
## Puts the crab back on the nearest island top (bot-only shortcut so the
## smoke test never loops inside a water respawn).


func tick(actor: Node, blackboard: Blackboard) -> int:
	if actor:
		pass  # the addon passes its actor; the brain already holds the crab
	var brain: CrabBrain = blackboard.get_value("brain")
	if brain == null or brain.world == null:
		return FAILURE
	var info := brain.world.nearest_island(brain.player.global_position)
	if info.is_empty():
		return FAILURE
	var top: Vector3 = info["top"]
	brain.player.call("respawn", top + Vector3(0, 1.2, 0))
	# FAILURE on purpose: the rescue is a *recovery* step, not a goal. Returning
	# SUCCESS here would make the outer Selector stop at this branch forever and
	# the crab would collect nothing after its first splash.
	return FAILURE
