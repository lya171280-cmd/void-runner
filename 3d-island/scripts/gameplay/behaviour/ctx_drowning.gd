extends ConditionLeaf
## SUCCESS when the crab has fallen below the sea.


func tick(actor: Node, blackboard: Blackboard) -> int:
	if actor:
		pass  # the addon passes its actor; the brain already holds the crab
	var brain: CrabBrain = blackboard.get_value("brain")
	if brain == null:
		return FAILURE
	return SUCCESS if brain.is_drowning() else FAILURE
