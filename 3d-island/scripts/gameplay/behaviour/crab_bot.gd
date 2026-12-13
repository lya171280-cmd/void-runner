extends Node
class_name CrabBot
## Attaches a Beehave behaviour tree to the crab. Used by:
##   * the automated smoke test (`godot -- --playtest`), and
##   * the "bot demo" flag for level balancing.
##
## The tree is built in code (no .tscn needed) so it always matches the leaves
## that ship with the project. If Beehave is missing the bot simply does
## nothing and the game keeps working.

const LEAF_DIR := "res://scripts/gameplay/behaviour/"

var brain: CrabBrain
var tree: Node = null


func setup(player: CrabPlayer, world: IslandWorld) -> void:
	brain = CrabBrain.new()
	brain.setup(player, world)


func _ready() -> void:
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	# The tree ticks itself once built; nothing to do here except keep the
	# brain pointing at a live goal/shell list.
	pass


const PATHS := {
	"tree": "res://addons/beehave/nodes/beehave_tree.gd",
	"board": "res://addons/beehave/blackboard.gd",
	"selector": "res://addons/beehave/nodes/composites/selector.gd",
	"sequence": "res://addons/beehave/nodes/composites/sequence.gd",
}


## Loads a Beehave script by path. ClassDB.class_exists() returns false for
## these because the addon classes are not `@global_class` in 4.8, so we load
## the script that defines the class instead of instantiating by name.
func _script(key: String) -> Script:
	var path: String = PATHS.get(key, "")
	if path == "":
		return null
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Script


## Builds: Selector[ Sequence[ drowning, rescue ], Sequence[ shell?, seek ], goal ]
func build_tree() -> bool:
	var tree_script := _script("tree")
	var board_script := _script("board")
	var sel_script := _script("selector")
	var seq_script := _script("sequence")
	if tree_script == null or board_script == null or sel_script == null or seq_script == null:
		return false
	if tree != null:
		return true

	# BeehaveTree requires a Blackboard *sibling* named/typed Blackboard and
	# resolves `actor` from its parent, so the rig is:
	#   CrabBot
	#     ├─ Board (Blackboard)
	#     └─ CrabTree (BeehaveTree)
	#          └─ Root (Selector) ...
	var board: Node = board_script.new() as Node
	board.name = "Board"
	add_child(board)

	tree = tree_script.new() as Node
	tree.name = "CrabTree"
	tree.set("process_thread", 1)  # ProcessThread.PHYSICS
	tree.set("process_thread", 1)  # ProcessThread.PHYSICS
	tree.set("blackboard", board)  # must be set or the tree spawns its own board

	# CRITICAL ORDER: BeehaveTree._ready() runs the moment it enters the scene
	# tree and takes get_child(0) as its root, so the selector and its leaves
	# must already be attached *before* we add the tree to the scene.
	var selector: Node = sel_script.new() as Node
	selector.name = "Root"
	tree.add_child(selector)

	# --- branch 1: drowning → rescue
	var drown_seq: Node = seq_script.new() as Node
	drown_seq.name = "Rescue"
	selector.add_child(drown_seq)
	drown_seq.add_child(_leaf("ctx_drowning.gd", "IsDrowning"))
	drown_seq.add_child(_leaf("act_rescue.gd", "Rescue"))

	# --- branch 2: a shell exists → walk to it
	var shell_seq: Node = seq_script.new() as Node
	shell_seq.name = "Collect"
	selector.add_child(shell_seq)
	shell_seq.add_child(_leaf("ctx_shell_visible.gd", "ShellInSight"))
	shell_seq.add_child(_leaf("act_seek_target.gd", "SeekShell"))

	# --- branch 3: everything collected → go to the shrine
	selector.add_child(_leaf("act_go_goal.gd", "GoGoal"))

	# Only now hand the finished tree to the scene graph.
	add_child(tree)
	board.set_value("brain", brain)
	return true


func _leaf(file: String, node_name: String) -> Node:
	var script := load(LEAF_DIR + file) as Script
	var n := Node.new()
	n.name = node_name
	n.set_script(script)
	return n
