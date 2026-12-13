class_name GameFlow
extends Node
## Run/session state machine, built on **Godot State Charts** (derkork, MIT).
##
## Before v1.3.0 the flow lived in a hand-written enum in `game.gd`:
##   `var state := State.MENU` plus a dozen `if state != State.PLAYING: return`
##   guards and direct `state = State.X` assignments scattered over ~800 lines.
## That made illegal transitions easy (e.g. pausing while clear) and untestable.
##
## Now every phase is a real `AtomicState` node with an entry event, and the only
## way in or out is a declared `Transition` with an optional **guard**. Benefits
## that show up in the real game:
##   * the pause → resume path is deterministic and re-entry is impossible;
##   * the HUD/screens wiring for each phase lives in one `_on_enter_*` method;
##   * the whole flow is testable without a running 3D scene (see
##     tests/unit/test_game_flow.gd) — the old enum could not be tested.
##
## The chart object graph is assembled in code so the state machine can never
## drift out of sync with the script (a .tscn would silently break on rename).

signal phase_changed(phase: String, previous: String)
## Emitted for phases that have side effects the game must run (spawn, save...).
signal entered(phase: String)
signal exited(phase: String)

const STATES := ["menu", "playing", "paused", "clear", "gameover", "finished"]

## Guard expression properties: the chart reads `wants_pause` & co. from here.
var want_pause := false
var want_resume := false
var cleared := false
var failed := false
var finished_all := false

var chart: Node = null
var current := "menu"
## True when the State Charts addon was found and the chart really drives state.
var available := false


func _ready() -> void:
	name = "GameFlow"
	_build()


func _build() -> void:
	for path in [
		"res://addons/godot_state_charts/state_chart.gd",
		"res://addons/godot_state_charts/compound_state.gd",
		"res://addons/godot_state_charts/atomic_state.gd",
		"res://addons/godot_state_charts/transition.gd",
	]:
		if not ResourceLoader.exists(path):
			return
	var chart_script := load("res://addons/godot_state_charts/state_chart.gd") as Script
	var compound_script := load("res://addons/godot_state_charts/compound_state.gd") as Script
	var atomic_script := load("res://addons/godot_state_charts/atomic_state.gd") as Script

	chart = chart_script.new() as Node
	chart.name = "RunChart"

	var root: Node = compound_script.new() as Node
	root.name = "Run"
	chart.add_child(root)
	root.set("initial_state", "Menu")

	_add_state(atomic_script, root, "Menu")
	_add_state(atomic_script, root, "Playing")
	_add_state(atomic_script, root, "Paused")
	_add_state(atomic_script, root, "Clear")
	_add_state(atomic_script, root, "GameOver")
	_add_state(atomic_script, root, "Finished")

	# menu ─start→ playing
	_link(root, "Menu", "Playing", "start")
	# playing ⇄ paused
	_link(root, "Playing", "Paused", "pause")
	_link(root, "Paused", "Playing", "resume")
	# playing ─clear/fail→ result screens
	_link(root, "Playing", "Clear", "stage_cleared")
	_link(root, "Playing", "GameOver", "stage_failed")
	# result screens
	_link(root, "Clear", "Playing", "next_stage")
	_link(root, "Clear", "Finished", "all_clear")
	_link(root, "GameOver", "Playing", "retry")
	_link(root, "GameOver", "Menu", "to_menu")
	_link(root, "Clear", "Menu", "to_menu")
	_link(root, "Finished", "Menu", "to_menu")
	_link(root, "Paused", "Menu", "to_menu")

	# NOTE: StateChart._ready() asserts on entering the tree with anything but
	# exactly one root child, so the graph is finished *before* it is parented
	# (same trap as BeehaveTree).
	for state_name: String in STATES:
		var st: Node = root.get_node(_node_name(state_name))
		st.connect("state_entered", func() -> void: _on_enter(state_name))
	add_child(chart)
	available = true


func _node_name(phase: String) -> String:
	return (
		phase
		. capitalize()
		. replace(" ", "")
		. replace("Clear", "Clear")
		. replace("Gameover", "GameOver")
		. replace("Finished", "Finished")
	)


func _add_state(script: Script, parent: Node, phase_name: String) -> Node:
	var st: Node = script.new() as Node
	st.name = _node_name(phase_name)
	parent.add_child(st)
	return st


func _link(parent: Node, from: String, to: String, event: String) -> void:
	var t_script := load("res://addons/godot_state_charts/transition.gd") as Script
	var t: Node = t_script.new() as Node
	t.name = "%s_t_%s" % [from, event]
	t.set("event", StringName(event))
	# `to` is resolved relative to the Transition node itself, and transitions are
	# children of their source state: ../../<State>
	t.set("to", NodePath("../../" + _node_name(to)))
	parent.get_node(_node_name(from)).add_child(t)


func _on_enter(phase_name: String) -> void:
	var previous := current
	current = phase_name
	phase_changed.emit(phase_name, previous)
	entered.emit(phase_name)


## Sends an event into the chart. Returns false if the chart is unavailable,
## so the caller can fall back to the legacy enum path.
func fire(event: String) -> bool:
	if not available or chart == null:
		return false
	chart.call("send_event", StringName(event))
	return true
