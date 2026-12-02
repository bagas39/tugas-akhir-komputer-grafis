extends SceneTree
## Title boot probe: the title must not build the playable island (terrain, AI, objectives, boss, session).
## C:/Godot/godot.exe --headless --path . --script res://scripts/tests/title_latency_regression.gd
## Optional: -- --baseline measures start_in_menu=false for comparison (no assertions on time).

const SAVE := preload("res://scripts/world/island_save.gd")
const GAME_SCENE := "res://scenes/world/island_game.tscn"

var _failures := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL title_latency: " + message)


func _main() -> void:
	var baseline := OS.get_cmdline_user_args().has("--baseline")
	var manual := OS.get_cmdline_user_args().has("--playtest")
	var original_path := SAVE.save_path
	var scratch := "user://title_latency_%d.json" % OS.get_process_id()
	SAVE.save_path = scratch
	var packed := load(GAME_SCENE) as PackedScene
	var started := Time.get_ticks_msec()
	var game: Node = packed.instantiate()
	game.start_in_menu = not baseline
	root.add_child(game)
	current_scene = game
	await process_frame
	var elapsed := Time.get_ticks_msec() - started
	if not baseline:
		_check(game.get("terrain") == null and game.get("session") == null and game.get("boss") == null, "title built playable island state")
		for name in ["World", "Session", "Enemies", "BossEncounter", "Objectives", "CentralPassage", "Landmarks", "Interactor"]:
			_check(game.get_node_or_null(NodePath(name)) == null, "title contains " + name)
		var ui: Node = game.get("presentation")
		_check(ui != null and bool(ui.get("_menu_panel").visible), "menu panel not visible")
		if manual and ui != null:
			_check(SAVE.save_path == "user://manual_playtest/island_save.json", "manual playtest did not isolate the save")
			_check((ui.get("_menu_continue") as Button).disabled != SAVE.has_save(), "Continue reflects the manual playtest slot")
	print("title_latency/%s: %d ms, %d nodes, %d failed" % ["baseline" if baseline else "title", elapsed, _count(game), _failures])
	game.free()
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(scratch + suffix):
			DirAccess.remove_absolute(scratch + suffix)
	SAVE.save_path = original_path
	quit(1 if _failures > 0 else 0)


func _count(node: Node) -> int:
	var total := 1
	for child in node.get_children():
		total += _count(child)
	return total
