extends Node
class_name HintDirector
## In-game hints, authored in **Dialogue Manager**'s `.dialogue` format
## (`res://dialogue/hints.dialogue`) and rendered through the existing HUD.
##
## Why a dialogue script instead of hard-coded strings: the level hints are
## localised Arabic text that used to live inside `game.gd` as literals. Keeping
## them in a `.dialogue` file means they can be rewritten (or translated) without
## touching code, and the same resource can later drive a real speech-balloon
## character. Everything degrades gracefully: if the addon or the resource is
## missing, `available` stays false and the caller falls back to a plain toast.

const DIALOGUE_PATH := "res://dialogue/hints.dialogue"

var available := false
var _dm: Node = null
var _res: Resource = null
var _hud: Node = null
var _seen: Dictionary = {}


func setup(hud: Node) -> void:
	_hud = hud
	var script := "res://addons/dialogue_manager/dialogue_manager.gd"
	if not ResourceLoader.exists(script) or not ResourceLoader.exists(DIALOGUE_PATH):
		return
	var s := load(script) as Script
	_res = load(DIALOGUE_PATH)
	if s == null or _res == null:
		return
	_dm = s.new() as Node
	_dm.name = "DialogueManager"
	add_child(_dm)
	available = true


## Shows the lines under `title` once (repeat = true forces it again).
func play(title: String, repeat := false) -> void:
	if not available:
		return
	if _seen.has(title) and not repeat:
		return
	_seen[title] = true
	var line: Variant = await _dm.call("get_next_dialogue_line", _res, title)
	if line == null:
		return
	var responses: Array = line.get("responses")
	var text := ""
	for r in responses:
		var t: String = r.get("text")
		if t != "":
			text += ("\n" if text != "" else "") + t
	if text != "" and _hud and is_instance_valid(_hud):
		_hud.call("show_hint", text)


func reset() -> void:
	_seen.clear()
