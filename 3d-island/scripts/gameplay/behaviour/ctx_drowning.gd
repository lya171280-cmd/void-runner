extends ConditionLeaf
## SUCCESS when the crab has fallen below the sea.


func tick(actor: Node, blackboard: Blackboard) -> int:
	var brain: CrabBrain = blackboard.get_value("brain")
	if brain == null:
		return FAILURE
	return SUCCESS if brain.is_drowning() else FAILURE
