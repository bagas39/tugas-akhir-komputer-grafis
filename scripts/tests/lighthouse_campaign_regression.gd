extends "res://scripts/tests/island_completion_regression.gd"
## Stages old disk saves and one late boss save, then uses production title/map, Interactor and dock collision.
## Teleporting positions the test player; real traversal and boss combat are covered by separate runners.

const UI := preload("res://scripts/ui/ui_theme.gd")


func _main() -> void:
	_suite = "lighthouse-campaign"
	guard_user_save()
	await _test_v3_voyage()
	await shutdown_cleanly()
	UI.release_resources()
	restore_user_save()
	print("lighthouse_campaign_regression: %d checks, %d failed" % [_checks, _failed.size()])
	quit(0 if _failed.is_empty() else 1)


func _test_v3_voyage() -> void:
	var first := _cleared_session("old_first_guard")
	var second := _cleared_session("old_second_guard")
	var old := {"version": 3, "active_island": 2, "at_voyage_map": true, "island_seed": "42",
		"procedural": true, "elapsed_seconds": 127.0, "first_island_session": first,
		"session": second, "player": {"hp": 67, "stamina": 43.0, "potions": 2}}
	var file := FileAccess.open(SAVE.save_path, FileAccess.WRITE)
	if not check(file != null, "raw v3 fixture can be staged"):
		return
	file.store_string(JSON.stringify(old))
	file.close()
	var old_bytes := FileAccess.get_file_as_bytes(SAVE.save_path)
	var title := (load(GAME_SCENE) as PackedScene).instantiate()
	root.add_child(title)
	current_scene = title
	await frames(4)
	var resume := visible_button(title.presentation, "Lanjutkan dari Simpanan")
	if not check(resume != null and not resume.disabled, "v3 campaign is offered at the title"):
		return
	resume.pressed.emit()
	var map := await await_campaign_scene(title.get_instance_id())
	if not check(map != null and map.name == &"VoyageMap", "old final save goes to the chart, not another boss fight"):
		return
	check(FileAccess.get_file_as_bytes(SAVE.save_path) == old_bytes, "opening a v3 save does not rewrite it")
	check(map.find_child("TitleLabel", true, false).text == "PETA PELAYARAN", "two cleared islands no longer show TAMAT")
	var action := map.find_child("ActionButton", true, false) as Button
	if not check(not action.disabled and action.text == "Berlayar", "the third island is selected and ready"):
		return
	var map_id := map.get_instance_id()
	SAVE.save_path += "/unwritable.json"
	action.pressed.emit()
	await frames(8)
	SAVE.save_path = SAVE.save_path.get_base_dir()
	check(current_scene == map and FileAccess.get_file_as_bytes(SAVE.save_path) == old_bytes,
		"failed fresh voyage leaves the chart and original v3 save intact")
	action.pressed.emit()
	var game := await await_replacement(map_id)
	if not check(game != null and game.island_index == 3, "sailing loads Tanjung Mercusuar"):
		return
	var saved := SAVE.read_save()
	check(saved.get("version") == 4 and saved.get("active_island") == 3, "successful voyage persists v4 before exploration")
	check(saved.get("completed_island_sessions") == {"1": first, "2": second}, "both completed sessions are preserved separately")
	check(resources_match(resources(game.player), 67, 43.0, 2), "HP, stamina and potions carry over unchanged")
	check(game.session.collected_ids.is_empty(), "Pulau 3 starts without earlier collectible IDs")
	check(game.player.global_position.distance_to(game.get_world_anchor(&"spawn")) < 0.5, "player lands on the third shore")
	var start_button := visible_button(game.presentation, "Mulai Menjelajah")
	if not check(start_button != null, "the migrated trip shows the Pulau 3 arrival screen"):
		return
	start_button.pressed.emit()
	check(await until(func(): return not paused, 2.0), "the arrival screen starts exploration")
	quiet_enemies()
	var mirror: Node3D = game.objectives.get_mirror_garden()
	var weights: Node3D = game.objectives.get_weight_room()
	check(await use(game, mirror.get_mirror_interactable(0), RING), "real E input rotates the opening mirror")
	check(await use(game, weights.get_crate_interactable(0), RING), "real E input moves the opening weight")
	var angles: Array[int] = mirror.get_angles()
	var slots: Array[int] = weights.get_slots()
	check(game.save_run(), "manual save stores progress before either puzzle is solved")
	var old_game := game.get_instance_id()
	game.continue_saved_run()
	game = await await_replacement(old_game)
	if not check(game != null and game.island_index == 3, "Continue restores the ongoing third-island run"):
		return
	check(game.objectives.get_mirror_garden().get_angles() == angles and game.objectives.get_weight_room().get_slots() == slots,
		"Continue restores real partial mirror and weight inputs")
	saved = SAVE.read_save()
	await _test_restored_beacon(game, saved)


func _test_restored_beacon(game: Node, saved: Dictionary) -> void:
	var start: Vector3 = game.get_world_anchor(&"boss_checkpoint")
	var dock: Vector3 = game.boss.to_global(Vector3(0, 0.2, -21.0))
	saved["session"] = {"checkpoint_id": "gatekeeper_gate", "checkpoint_transform": SAVE.encode_transform(Transform3D(Basis.IDENTITY, start)),
		"collected": {"forest_artifact": "artifact", "energy_artifact": "artifact", "summit_artifact": "artifact"},
		"killed": [], "puzzle_progress": {"gatekeeper_defeated": true, "gatekeeper_gate_open": true}}
	check(SAVE.write_save(saved) == OK, "a valid save between victory and beacon activation can be restored")
	var before := game.get_instance_id()
	game.continue_saved_run()
	game = await await_replacement(before)
	if not check(game != null and game.island_index == 3, "Continue restores progress in Tanjung Mercusuar"):
		return
	quiet_enemies()
	check(await until(func(): return not game.boss.get_status().contains("gerbang membuka"), 4.0), "restored victory gate is fully open before the dock")
	var arrived := [false]
	game.boss.get_arena().dock_entered.connect(func(body: Node3D) -> void:
		arrived[0] = body == game.player or arrived[0])
	await teleport(game, dock)
	check(await until(func(): return arrived[0], 1.0), "the player really enters the dock sensor before activating the beacon")
	check(not game.session.puzzle_progress.get(SAVE.KEY_ISLAND_COMPLETED, false), "the dock does not finish the campaign with a dark beacon")
	var beacon: Node3D = game.boss.get_beacon_console()
	if not check(beacon != null and await use(game, beacon, RING), "E activates the restored beacon console"):
		return
	check(SAVE.read_save()["session"]["puzzle_progress"].get("lighthouse_beacon_lit", false), "lighting the beacon persists immediately")
	var lit_id := game.get_instance_id()
	game.continue_saved_run()
	game = await await_replacement(lit_id)
	if not check(game != null and game.session.puzzle_progress.get(SAVE.KEY_LIGHTHOUSE_BEACON_LIT, false), "Continue restores the lit beacon"):
		return
	quiet_enemies()
	check(await until(func(): return game.boss.get_arena().gate_body.get_children().all(func(c): return not (c is CollisionShape3D) or c.disabled), 4.0), "restored lit-beacon gate is fully open before the dock")
	await frames(4)
	await teleport(game, dock)
	if not check(await until(func(): return game.session.puzzle_progress.get(SAVE.KEY_ISLAND_COMPLETED, false), 3.0),
		"actual dock entry after lighting the beacon completes Pulau 3"):
		return
	visible_button(game.presentation, "Kembali ke Peta Pelayaran").pressed.emit()
	var ending := await await_campaign_scene(game.get_instance_id())
	check(ending != null and ending.find_child("TitleLabel", true, false).text == "TAMAT", "only the final dock grants TAMAT")


func _cleared_session(guard_id: String) -> Dictionary:
	return {"checkpoint_id": "camp", "checkpoint_transform": SAVE.encode_transform(Transform3D.IDENTITY),
		"collected": {}, "killed": [guard_id], "puzzle_progress": {"gatekeeper_defeated": true,
		"gatekeeper_gate_open": true, "island_completed": true}}
