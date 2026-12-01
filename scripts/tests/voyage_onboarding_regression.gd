extends "res://scripts/tests/tidal_campaign_regression.gd"
## Fresh campaign exercises the real practice controls. Separate scratch storage from the two-island fixture.

const SHOT_DIR := "res://tmp/voyage-campaign/"
var _scratch := "user://voyage_onboarding_%d.json" % OS.get_process_id()


func _main() -> void:
	_suite = "onboarding"
	var old_path := SAVE.save_path
	SAVE.save_path = _scratch
	SAVE.clear_save()
	await _play_tutorial()
	await shutdown_cleanly()
	SAVE.clear_save()
	SAVE.save_path = old_path
	check(_checks >= 10, "all onboarding checks reached")
	print("voyage_onboarding_regression: %d checks, %d failed" % [_checks, _failed.size()])
	quit(0 if _failed.is_empty() else 1)


func _title() -> Node:
	var title := (load(GAME_SCENE) as PackedScene).instantiate()
	root.add_child(title)
	current_scene = title
	return title


func _press_action(action: StringName, down: bool) -> void:
	var event := InputMap.action_get_events(action)[0].duplicate() as InputEvent
	if event is InputEventKey:
		(event as InputEventKey).pressed = down
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		button.pressed = down
		button.position = root.get_visible_rect().size * 0.5
		button.global_position = button.position
		button.button_mask = (1 << (button.button_index - 1)) if down else 0
	Input.parse_input_event(event)


func _tap_action(action: StringName) -> void:
	_press_action(action, true)
	await frames(2)
	_press_action(action, false)


func _mouse(delta: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_visible_rect().size * 0.5
	event.global_position = event.position
	event.relative = delta
	event.screen_relative = delta
	Input.parse_input_event(event)


func _turn_toward(camera: Camera3D, direction: Vector3) -> void:
	var goal := atan2(-direction.x, -direction.z)
	var delta := angle_difference(camera.get_yaw(), goal)
	_mouse(Vector2(-delta / camera.mouse_sensitivity, 0))


func _screenshot(name: String) -> void:
	if DisplayServer.get_name() == "headless" or not _args.has("--shots"):
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	check(root.get_texture().get_image().save_png(SHOT_DIR + name + ".png") == OK, "rendered %s" % name)


func _play_tutorial() -> void:
	var title := _title()
	visible_button(title.presentation, "Mulai Petualangan").pressed.emit()
	var tutorial := await await_scene(&"BeachTutorial")
	if not check(tutorial != null and SAVE.read_save().get("active_island") == 0, "Game Baru boots into tutorial, not an island"):
		return
	await create_timer(0.6).timeout
	if paused:
		tutorial.get_node(^"Camera3D").get_resume_button().pressed.emit()
	await _screenshot("pantai-latihan")
	_mouse(Vector2(2, 0)) # first event after capture is intentionally dropped
	await frames(2)
	_mouse(Vector2(1.6 / float(tutorial.get_node(^"Camera3D").mouse_sensitivity), 0))
	await frames(4)
	check(await _walk(tutorial, Vector3(0, 0, 8)), "reaches the flag on foot using camera-relative controls")
	if not check(await until(func(): return tutorial.section == 1 and tutorial.is_gate_open(0), 3.0), "movement and camera lessons open the first gate: %s" % tutorial.get_step_state()):
		return
	check(SAVE.read_save().get("tutorial_step") == 1, "practice checkpoint written before crossing the gate")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await create_timer(0.25).timeout
	var tutorial_id := tutorial.get_instance_id()
	(tutorial.find_child("MenuJudul", true, false) as Button).pressed.emit()
	title = await await_campaign_scene(tutorial_id)
	if not check(title != null and visible_button(title, "Lanjutkan dari Simpanan") != null, "leave tutorial through its pause menu"):
		return
	await create_timer(0.5).timeout
	visible_button(title.presentation, "Lanjutkan dari Simpanan").pressed.emit()
	tutorial = await await_scene(&"BeachTutorial")
	if not check(tutorial != null and tutorial.section == 1 and tutorial.is_gate_open(0), "Continue restores the tutorial section without repeating movement"):
		return
	await create_timer(0.65).timeout
	var camera: Camera3D = tutorial.get_node(^"Camera3D")
	if paused:
		camera.get_resume_button().pressed.emit()
	var player: CharacterBody3D = tutorial.get_node(^"Player")
	check(await _walk(tutorial, Vector3(0, 0, -9.6)), "approaches the practice log")
	_press_action(&"move_forward", true)
	await _tap_action(&"jump")
	var crossed := await until(func(): return player.position.z < -13.3, 1.3)
	_press_action(&"move_forward", false)
	if not check(crossed, "Space physically jumps over the log"):
		return
	await frames(12)
	if not check(await _interact(tutorial, ^"World/LeverStation"), "E operates the real practice lever"):
		return
	if not check(await until(func(): return tutorial.section == 2 and tutorial.is_gate_open(1), 3.0), "jump and interact open the combat gate"):
		return
	if not check(await _walk(tutorial, Vector3(0, 0, -35)) and await _walk(tutorial, Vector3(0, 0, -45)), "walks through the newly opened combat gate"):
		return
	await _screenshot("latihan-tempur")
	var dummy: Node3D = tutorial.get_node(^"World/PapanLatihan")
	var dummy_health: Node = dummy.get_node(^"Health")
	var attack_spot := Vector3(dummy.position.x, 0, dummy.position.z + 1.28)
	check(await _walk(tutorial, attack_spot), "reaches striking range of the practice board")
	if not check(await _attack(tutorial, dummy, dummy_health), "LMB destroys the practice board with real hits"):
		return
	await until(func(): return not player.is_attacking(), 1.0)
	_press_action(&"block", true)
	await frames(68)
	_press_action(&"block", false)
	await _tap_action(&"dodge")
	if not check(await until(func(): return is_instance_valid(tutorial.get_guard()), 3.0), "block and dodge unlock the practice opponent: %s" % tutorial.get_step_state()):
		return
	var guard: Node3D = tutorial.get_guard()
	var guard_health := guard.get_node(^"Health")
	check(await _walk(tutorial, Vector3(0, 0, -61.0)), "advances into the combat yard")
	if not check(await _attack(tutorial, guard, guard_health), "defeats the live practice opponent"):
		return
	var before := SAVE.read_save()
	SAVE.save_path = _scratch + "/missing.json"
	var reached_boat := await _interact(tutorial, ^"World/BoatStation")
	SAVE.save_path = _scratch
	if not check(reached_boat, "can use the boat after the live practice fight"):
		return
	check(current_scene == tutorial and SAVE.read_save() == before, "failed tutorial completion keeps the checkpoint and the boat usable")
	await _tap_action(&"interact")
	var chart := await await_scene(&"VoyageMap")
	if not check(chart != null and SAVE.read_save().get("at_voyage_map") == true, "tutorial completion saves and returns to the chart"):
		return
	await create_timer(2.2).timeout
	await _screenshot("peta-pelayaran")
	check(chart_button(chart, "ActionButton").text == "Berlayar", "Pulau 1 is selected and open after tutorial")
	chart_button(chart, "IslandButton2").pressed.emit()
	check(chart_button(chart, "ActionButton").disabled, "Pulau 2 is still locked after tutorial")
	chart_button(chart, "IslandButton1").pressed.emit()
	var chart_id := chart.get_instance_id()
	chart_button(chart, "ActionButton").pressed.emit()
	var first := await await_replacement(chart_id)
	check(first != null and first.island_index == 1 and visible_button(first.presentation, "Mulai Menjelajah") != null, "selecting Pulau 1 starts its intro")
	check(SAVE.read_save().get("active_island") == 1 and SAVE.read_save().get("at_voyage_map") == false, "landing does not send Continue back to the tutorial")
	# Let the production fade complete before the fixture frees every root child.
	if DisplayServer.get_name() != "headless":
		await create_timer(0.55).timeout


func _walk(scene: Node, target: Vector3, tolerance := 0.35) -> bool:
	var camera: Camera3D = scene.get_node(^"Camera3D")
	var player: CharacterBody3D = scene.get_node(^"Player")
	for i in 720:
		var offset := target - player.position
		offset.y = 0.0
		if offset.length() <= tolerance:
			_press_action(&"move_forward", false)
			return true
		if i % 5 == 0:
			_turn_toward(camera, offset)
		if i == 0:
			_press_action(&"move_forward", true)
		await physics_frame
	_press_action(&"move_forward", false)
	return false


func _interact(tutorial: Node, path: NodePath) -> bool:
	var item: Node3D = tutorial.get_node(path)
	if not await _walk(tutorial, item.position + Vector3(0, 0, 1.4)):
		return false
	var interactor: Node = tutorial.get_node(^"Interactor")
	if not await until(func(): return interactor.get_target() == item, 0.6):
		return false
	await _tap_action(&"interact")
	return true


func _attack(tutorial: Node, enemy: Node3D, health: Node) -> bool:
	var camera: Camera3D = tutorial.get_node(^"Camera3D")
	var player: CharacterBody3D = tutorial.get_node(^"Player")
	for i in 100:
		if not is_instance_valid(health) or health.current_health <= 0:
			return true
		var heading := enemy.position - player.position
		heading.y = 0.0
		_turn_toward(camera, heading)
		_press_action(&"move_forward", heading.length() > 1.2)
		await _tap_action(&"attack")
		_press_action(&"move_forward", false)
		await frames(8)
	return false
