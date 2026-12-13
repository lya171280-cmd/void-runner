extends ConditionLeaf
## SUCCESS while an uncollected shell exists; puts it on the blackboard.


func tick(actor: Node, blackboard: Blackboard) -> int:
	if actor:
		pass  # the addon passes its actor; the brain already holds the crab
	var brain: CrabBrain = blackboard.get_value("brain")
	if brain == null:
		return FAILURE
	var shell := brain.nearest_shell()
	if shell == null:
		return FAILURE
	blackboard.set_value("target", shell.global_position)
	return SUCCESS
