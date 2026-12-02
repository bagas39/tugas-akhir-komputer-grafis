extends SceneTree
## Run windowed, not headless: a real black fade and live hit testing are part of the contract.
## godot --path . --windowed --resolution 1280x720 --fixed-fps 60 --script res://scripts/tests/campaign_menu_regression.gd

const FLOW := preload("res://scripts/world/campaign_flow.gd")
const SAVE := preload("res://scripts/world/island_save.gd")
const UI := preload("res://scripts/ui/ui_theme.gd")

var _checks := 0
var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not UI.animated():
		printerr("This regression requires the real renderer")
		quit(2)
		return
	var old_path := SAVE.save_path
	SAVE.save_path = "user://menu_input_%d.json" % OS.get_process_id()
	var save := {"version": SAVE.VERSION, "active_island": 1, "at_voyage_map": true,
		"island_seed": 42, "procedural": false, "elapsed_seconds": 0.0,
		"session": {"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D.IDENTITY),
			"collected": {}, "killed": [], "puzzle_progress": {}},
		"player": {"hp": 100, "stamina": 100.0, "potions": 3}}
	_check(SAVE.write_save(save) == OK, "private test save is available")
	var parked := SAVE.read_save()
	var origin := Node.new()
	root.add_child(origin)
	current_scene = origin
	FLOW.open_map(origin, parked)
	var chart := await _await_scene(&"VoyageMap", 180)
	if _check(chart != null, "first voyage map opens"):
		await create_timer(UI.FADE_IN_TIME + 0.12).timeout
		await _click(_button(chart, "Menu Utama"))
		var title := await _await_scene(&"TheLostIsland", 180)
		if _check(title != null, "Menu Utama opens title"):
			var button := _button(title, "Lanjutkan dari Simpanan")
			if _check(button != null and not button.disabled, "Continue is visible and enabled upon title entry"):
				await _click(button)
				var next := await _await_scene(&"VoyageMap", 180)
				if _check(next != null, "first click at title entry resumes the saved chart without a retry"):
					_check(SAVE.read_save() == parked, "navigation does not mutate the parked save")
	SAVE.clear_save()
	SAVE.save_path = old_path
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	UI.release_resources()
	await create_timer(0.15, true, false, true).timeout
	print("campaign_menu_regression: %d checks, %d failed" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


func _await_scene(scene_name: StringName, frames: int) -> Node:
	for i in frames:
		if is_instance_valid(current_scene) and current_scene.name == scene_name:
			return current_scene
		await physics_frame
	return null


func _button(scene: Node, caption: String) -> Button:
	for item in scene.find_children("*", "Button", true, false):
		var button := item as Button
		if button.text == caption and button.is_visible_in_tree():
			return button
	return null


func _click(button: Button) -> void:
	if button == null:
		return
	var position := button.get_global_transform_with_canvas() * (button.size * 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = position
	press.global_position = position
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	var release := press.duplicate() as InputEventMouseButton
	release.button_mask = 0
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func _check(ok: bool, message: String) -> bool:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: " + message)
	return ok
