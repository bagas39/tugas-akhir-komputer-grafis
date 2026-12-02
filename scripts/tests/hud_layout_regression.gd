extends "res://scripts/tests/island_completion_regression.gd"
## Exercises production UI at the requested window resolution. World teleport is fixture setup, not a playthrough.
## Use --shots to capture the game renderer into tmp/hud-audit/.

const UI := preload("res://scripts/ui/ui_theme.gd")
const CHART := preload("res://scripts/ui/voyage_map.gd")
const TRIAL := "res://scenes/world/beach_tutorial.tscn"
var _scratch := "user://hud_audit_%d.json" % OS.get_process_id()


func _main() -> void:
	var old_path := SAVE.save_path
	SAVE.save_path = _scratch
	_suite = "UI"
	await _test_tutorial()
	await _test_title()
	await _test_island(1)
	await _test_island(2)
	await _test_island(3)
	await _test_chart()
	await shutdown_cleanly()
	UI.release_resources()
	SAVE.clear_save()
	SAVE.save_path = old_path
	check(_checks >= 160, "all HUD states reached")
	print("hud_layout_regression: %d checks, %d failed" % [_checks, _failed.size()])
	quit(0 if _failed.is_empty() else 1)


func _test_tutorial() -> void:
	_suite = "Pantai Latihan"
	for i in 3:
		var scene: Node = (load(TRIAL) as PackedScene).instantiate()
		scene.campaign_save = {"tutorial_step": i}
		root.add_child(scene)
		await _focus_play(scene)
		var hud := scene.get_node(^"TutorialHud/Root")
		_screen("tutorial %d" % i, hud)
		_expect_text(hud, ["Nyawa", "Stamina", "Ramuan", ["Gerak & Pandang", "Lompat & Interaksi", "Dasar Pertempuran"][i]])
		if i == 1:
			check(await reach(scene, scene.get_node(^"World/LeverStation"), RING), "the practice lever presents a prompt")
			await frames(4)
			_expect_text(hud, ["Tarik tuas"])
		await _shot("tutorial-%d" % (i + 1))
		await end_game(scene)


func _test_title() -> void:
	_suite = "Menu utama"
	var scene: Node = (load(GAME_SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var ui: Node = scene.presentation
	await create_timer(0.35).timeout
	_screen("menu", ui)
	_expect_text(ui, ["LOST ISLAND", "Mulai Petualangan", "Seed"])
	var menu_focus := ui.get_viewport().gui_get_focus_owner()
	check(menu_focus is Button and ui.is_ancestor_of(menu_focus), "the title menu opens with a focused button for keyboard play")
	var menu_checks := ui.find_children("*", "CheckBox", true, false)
	check(not menu_checks.is_empty() and (menu_checks[0] as Control).focus_mode == Control.FOCUS_ALL, "the procedural toggle is keyboard reachable")
	await _shot("menu")
	await end_game(scene)


func _test_island(index: int) -> void:
	_suite = "Pulau %d" % index
	var scene: Node = (load(GAME_SCENE) as PackedScene).instantiate()
	scene.island_index = index
	scene.start_in_menu = false
	scene.show_arrival_intro = true
	root.add_child(scene)
	var ui: Node = scene.presentation
	await create_timer(0.35).timeout
	_screen("intro", ui)
	_expect_text(ui, ["Mulai Menjelajah", ["KAPAL KARAM", "RERUNTUHAN PASANG", "TANJUNG MERCUSUAR"][index - 1]])
	if index >= 2:
		await _shot("intro-%d" % index)
	visible_button(ui, "Mulai Menjelajah").pressed.emit()
	await create_timer(0.9).timeout
	await _focus_play(scene)
	quiet_enemies()
	var field_root := ui.get_node(^"Hud")
	var health: Node = scene.player.get_health()
	scene.player.stamina_regen = 0.0
	scene.player.stamina = 37.0
	health.apply_damage(80)
	await frames(4)
	_screen("field", field_root)
	_expect_text(field_root, ["Nyawa 20/100", "Kritis", "Stamina 37/100", "Ramuan 3/5", "Teka-teki 0/2", "Artefak 0/3"])
	var vitals := field_root.get_node(^"IslandVitals") as Control
	var compass := field_root.get_node(^"IslandCompass") as Control
	check(not vitals.get_global_rect().intersects(compass.get_global_rect()), "vitals don't overlap the compass")
	var checkpoint: Node3D = scene.terrain.get_node(^"CampCheckpoint")
	check(await reach(scene, checkpoint, RING), "the real checkpoint exposes an interaction prompt")
	await frames(6)
	_expect_text(field_root, ["Aktifkan"])
	await _shot("hud-%d" % index)

	_key(KEY_M)
	await create_timer(0.4).timeout
	var map := ui.get_node(^"IslandMap") as Control
	check(map.is_visible_in_tree() and paused, "M opens the navigation map")
	_screen("island map", map)
	check(root.get_visible_rect().encloses((map.get_node(^"MapLegendPanel") as Control).get_global_rect()), "the map legend frame fits the window")
	_expect_text(map, ["Tutup", "Perkemahan", ["Pilar Simbol", "Rumah Pompa", "Kebun Cermin"][index - 1]])
	if index == 3:
		_expect_text(map, ["Ruang Pemberat", "Punggung Tebing", "Penjaga Mercusuar", "Api Mercusuar", "Dermaga"])
		if root.get_visible_rect().size.y >= 675.0:
			_expect_text(map, ["TUJUAN", "TANDA PETA"])
	await _shot("map-%d" % index)
	_key(KEY_ESCAPE)
	await create_timer(0.4).timeout
	check(not map.is_visible_in_tree(), "Escape returns from the navigation map")

	var camera: Camera3D = scene.get_node(^"Camera3D")
	camera.pause_game()
	await create_timer(0.35).timeout
	var panel: Control = camera.get_pause_panel()
	_screen("pause", panel)
	check(camera.get_resume_button().has_focus(), "the pause menu opens focused on Lanjutkan")
	check(not panel.find_children("*", "HSlider", true, false).is_empty(), "the pause menu exposes the volume slider")
	for slider: HSlider in panel.find_children("*", "HSlider", true, false):
		check(slider.focus_mode == Control.FOCUS_ALL, "pause volume slider is keyboard reachable")
	_expect_text(panel, ["JEDA", "Pengaturan", "Kembali ke Peta Pelayaran", "Simpan Progres"])
	if index == 1:
		await _shot("pause")
	visible_button(panel, "Pengaturan").pressed.emit()
	await create_timer(0.35).timeout
	_screen("settings", panel)
	check(panel.find_child("move_speed", true, false).has_focus(), "settings open focused on the first slider")
	_key(KEY_ESCAPE)
	await frames(3)
	check(panel.find_child("Resume", true, false).is_visible_in_tree() and paused, "Escape in settings returns to the pause menu")
	visible_button(panel, "Pengaturan").pressed.emit()
	await frames(3)
	_expect_text(panel, ["Sensitivitas", "Kamera", "Terapkan", "Reset Default", "Hit-stop"])
	var switch := panel.find_child("HitStop", true, false) as CheckButton
	check(switch != null and switch.is_visible_in_tree() and switch.get_theme_icon("checked").get_size() == Vector2(44, 24), "Hit-stop uses the brass toggle, not a Godot default")
	if index == 1:
		await _shot("settings")
	visible_button(panel, "Kembali").pressed.emit()
	camera.resume_game()
	await create_timer(0.27).timeout
	await _focus_play(scene)
	health.restore_full()

	var boss: Node = scene.boss
	var arena: Node = boss.get_arena()
	for id in ARTIFACTS:
		scene.session.claim(id, &"artifact")
		check(await use(scene, arena.consoles[id], SOCKET_OFFSETS), "arena socket exposes the real action")
	check(await use(scene, arena.altar, ALTAR_OFFSETS), "real altar activates boss HUD")
	check(await until(func(): return boss.get_mode_name() == &"fighting", 10.0), "boss begins phase one: %s" % boss.get_mode_name())
	boss.get_boss_health().apply_damage(217)
	check(await until(func(): return boss.phase == 2, 6.0), "boss reaches phase two")
	await frames(10)
	_screen("boss", field_root)
	_expect_text(field_root, ["Fase 2", "Nyawa 203/420", ["Penjaga Gerbang", "Penjaga Pasang", "Penjaga Mercusuar"][index - 1]])
	check(not vitals.get_global_rect().intersects((field_root.find_child("BossVitals", true, false) as Control).get_global_rect()), "boss panel doesn't overlap vitals")
	await _shot("boss-%d" % index)

	scene.player.get_health().apply_damage(10000)
	var dead_panel := ui.get(&"_dead_panel") as Control
	check(await until(func(): return dead_panel.is_visible_in_tree(), 1.5), "respawn panel appears while the player is down")
	_screen("respawn", field_root)
	_expect_text(field_root, ["KAU TUMBANG", "Kembali ke titik simpan"])
	if index == 1:
		await _shot("respawn")
	check(await until(func(): return not scene.player.is_dead(), 6.0), "respawn leaves the HUD ready again")
	if index == 3:
		# Boss falls -> beacon -> dock. Flags are set as fixture state; the compass must follow the exact order.
		scene.session.puzzle_progress[&"gatekeeper_defeated"] = true
		ui.call(&"_refresh_targets")
		check(ui.get(&"_targets").size() == 1 and ui.get(&"_targets")[0]["label"] == "Api Mercusuar", "after the boss the only goal is the beacon")
		scene.session.puzzle_progress[&"lighthouse_beacon_lit"] = true
		ui.call(&"_refresh_targets")
		check(ui.get(&"_targets").size() == 1 and ui.get(&"_targets")[0]["label"] == "Dermaga", "once the beacon burns the only goal is the dock")
	ui.show_completion(false)
	await create_timer(0.8).timeout
	_screen("outro", ui)
	_expect_text(ui, ["PULAU %d SELESAI" % index, "Kembali ke Peta Pelayaran", "Waktu", "Artefak"])
	if index >= 2:
		await _shot("outro-%d" % index)
	await end_game(scene)


func _test_chart() -> void:
	_suite = "Peta Pelayaran"
	var chart := CHART.new()
	chart.configure(PackedStringArray(["ready", "locked", "locked"]), 2)
	root.add_child(chart)
	await create_timer(0.3).timeout
	_screen("locked", chart)
	_expect_text(chart, ["PETA PELAYARAN", "Terkunci", "Reruntuhan Pasang"])
	await _shot("voyage-locked")
	chart.configure(PackedStringArray(["cleared", "cleared", "ready"]), 3, 3)
	await create_timer(2.4).timeout
	_screen("unlock", chart)
	_expect_text(chart, ["Berlayar", "Tanjung Mercusuar"])
	await _shot("voyage-open")
	chart.configure(PackedStringArray(["cleared", "cleared", "cleared"]), 3)
	await frames(4)
	_screen("cleared", chart)
	_expect_text(chart, ["TAMAT", "Main Ulang"])
	await _shot("voyage-cleared")
	await end_game(chart)


func _focus_play(scene: Node) -> void:
	await frames(6)
	if paused:
		scene.get_node(^"Camera3D").resume_game()
	await create_timer(0.3).timeout


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)


func _expect_text(node: Node, tokens: Array[String]) -> void:
	var all := ""
	for type in ["Label", "Button"]:
		for text: Control in node.find_children("*", type, true, false):
			if text.is_visible_in_tree():
				all += String(text.get(&"text")) + "\n"
	for token in tokens:
		check(token.to_lower() in all.to_lower(), "visible text: " + token)


func _screen(name: String, node: Node) -> void:
	var outside := PackedStringArray()
	var unstyled := PackedStringArray()
	var viewport_rect := root.get_visible_rect().grow(2.0)
	for type in ["Label", "Button", "LineEdit", "HSlider", "ProgressBar"]:
		for control: Control in node.find_children("*", type, true, false):
			if not control.is_visible_in_tree():
				continue
			var rect := control.get_global_rect()
			if not viewport_rect.encloses(rect) or (rect.size.x <= 0.0 or rect.size.y <= 0.0):
				outside.append(String(control.get(&"text")) if type == "Label" or type == "Button" else String(control.name))
			if control.get_theme_default_font() != UI.body_font():
				unstyled.append(String(control.name))
	check(outside.is_empty(), "%s widgets stay in the viewport: %s" % [name, outside])
	check(unstyled.is_empty(), "%s widgets inherit the game's typography: %s" % [name, unstyled])


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless" or not _args.has("--shots"):
		return
	await RenderingServer.frame_post_draw
	var dir := "res://tmp/hud-audit/%dx%d/" % [root.size.x, root.size.y]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	check(root.get_texture().get_image().save_png(dir + name + ".png") == OK, "captured " + name)
