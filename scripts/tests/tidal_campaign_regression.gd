extends "res://scripts/tests/island_completion_regression.gd"
## Integration fixture: imports a late Pulau 1 state, enters the real dock trigger,
## takes the actual voyage, and checks resumption of Pulau 2 from scratch disk storage.

const TIDAL_SCRATCH := "user://tidal_campaign_regression.json"
const CACHE := &"tidal_cache"

func _main() -> void:
	_suite = "campaign"
	var old_path := SAVE.save_path
	SAVE.save_path = TIDAL_SCRATCH
	SAVE.clear_save()
	await _test_voyage()
	await shutdown_cleanly()
	SAVE.save_path = TIDAL_SCRATCH
	SAVE.clear_save()
	SAVE.save_path = old_path
	check(_checks >= 47, "voyage ran through all checkpoints")
	print("tidal_campaign_regression: %d checks, %d failed" % [_checks, _failed.size()])
	quit(0 if _failed.is_empty() else 1)


func _test_voyage() -> void:
	var state := {
		"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D.IDENTITY),
		"collected": {"forest_artifact": "artifact", "energy_artifact": "artifact", "summit_artifact": "artifact", "viewpoint_cache": "potion"},
		"killed": ["pack0_guard"],
		"puzzle_progress": {"symbol_pillars": true, "energy_path": true, "summit_shortcut": true,
			"gatekeeper_started": true, "gatekeeper_defeated": true, "gatekeeper_gate_open": true},
	}
	var legacy := {"version": 1, "island_seed": 42, "procedural": true, "elapsed_seconds": 61.5,
		"session": state, "player": {"hp": 63, "stamina": 52.0, "potions": 2}}
	check(SAVE.write_save(legacy) == OK, "v1 save still loads")
	var first := load_game(SAVE.read_save())
	first.player.stamina_regen = 0.0
	check(first.island_index == 1, "legacy save resumes Pulau 1")
	first.travel_to_next_island()
	check(SAVE.read_save().get("active_island") == 1, "boss victory alone does not allow sailing")
	await frames(8)
	check(await until(func(): return first.boss.get_status().contains("terbuka"), 3.0), "restored Pulau 1 gate is fully open")
	await teleport(first, first.boss.to_global(Vector3(0, 0.2, -21)))
	check(await until(func(): return first.session.puzzle_progress.get(SAVE.KEY_ISLAND_COMPLETED, false), 2.0), "real dock entry completes Pulau 1")
	var before := SAVE.read_save()
	check(before.get("active_island") == 1 and before["session"]["puzzle_progress"].get("island_completed", false), "dock first saves Pulau 1")
	var sail := visible_button(first.presentation, "Berlayar ke Pulau 2")
	if not check(sail != null, "only a cleared Pulau 1 offers the voyage"):
		return
	SAVE.save_path = "user://tidal_campaign_regression.json/missing.json"
	sail.pressed.emit()
	await frames(8)
	SAVE.save_path = TIDAL_SCRATCH
	check(is_instance_valid(first) and paused and SAVE.read_save() == before, "failed destination save never leaves Pulau 1 or replaces valid progress")
	var first_id := first.get_instance_id()
	sail.pressed.emit()
	var second := await await_replacement(first_id)
	if not check(second != null and second.island_index == 2, "successful voyage loads Pulau 2"):
		return
	var travel_save := SAVE.read_save()
	check(travel_save.get("active_island") == 2, "destination committed to disk before fade")
	check(travel_save.get("first_island_session") == before["session"], "first island progress remains unchanged across voyage")
	check(resources_match(travel_save["player"], 63, 52.0, 2), "voyage carries exact player resources")
	check(second.session.collected_ids.is_empty() and not second.session.puzzle_progress.get(&"symbol_pillars", false) and not second.session.puzzle_progress.get(&"energy_path", false), "new island starts with its own objectives")
	check(second.player.global_position.distance_to(second.get_world_anchor(&"spawn")) < 0.5, "player first lands at the second dock")
	await create_timer(1.0).timeout
	var landing := visible_button(second.presentation, "Mulai Menjelajah")
	if not check(landing != null, "voyage presents the arrival intro"):
		return
	landing.pressed.emit()
	check(await until(func(): return not paused, 3.0), "arrival button resumes exploration")
	quiet_enemies()
	var validation: Dictionary = second.terrain.last_report
	check(validation.get("ok", false), "tidal route geometry and solid clearance: %s" % [validation.get("errors", [])])
	var collision: Dictionary = second.terrain.probe_collision()
	check(collision["checked"] > 20 and collision["missed"] == 0, "tidal routes and anchors have physics collision")
	var aqueduct: Node3D = second.objectives.get_aqueduct()
	var high_artifact: Node3D = aqueduct.get_artifact()
	var beneath := high_artifact.global_position
	beneath.y = 0.1
	await teleport(second, beneath)
	check(second.interactor.get_target() != high_artifact, "ground-level interact cannot collect the high aqueduct artifact")
	var shrine: Node3D = second.terrain.get_node("EnergyCheckpoint")
	check(await use(second, shrine), "Pulau 2 puzzle checkpoint works with the real interactor")
	var pickup: Node3D = pickup_census(second).get(CACHE, [null])[0]
	if not check(pickup != null, "optional island reward exists"):
		return
	check(await use(second, pickup), "optional supply is collectable")
	check(second.session.is_collected(CACHE) and not pickup.visible, "supply is one-time")
	second.player.global_position = Vector3(-110, -4.0, 30)
	check(await until(func(): return second.player.is_dead(), 1.0), "leaving the seabed triggers an ordinary checkpoint death")
	check(await until(func(): return not second.player.is_dead() and not second.session.is_respawn_pending(), 5.0), "field death respawns on Pulau 2")
	check(second.player.global_position.distance_to(second.session.checkpoint_transform.origin) < 0.5, "field death returns to the island-local checkpoint")
	check(second.save_run(), "progress writes with Pulau 2 active")
	var previous := SAVE.read_save()
	var bad := previous.duplicate(true)
	bad.erase("first_island_session")
	check(SAVE.write_save(bad) != OK and SAVE.read_save() == previous, "invalid voyage payload cannot replace the last good save")
	var second_id := second.get_instance_id()
	second.continue_saved_run()
	var resumed := await await_replacement(second_id)
	if not check(resumed != null and resumed.island_index == 2, "Continue loads the active island rather than Pulau 1"):
		return
	check(resumed.session.is_collected(CACHE) and resumed.session.checkpoint_id == &"energy_checkpoint", "Continue preserves Pulau 2 checkpoint and supply")
	check(SAVE.read_save().get("first_island_session") == before["session"], "Pulau 2 autosave keeps prior-island progress")
	await create_timer(1.0).timeout
	quiet_enemies()
	var boss: Node3D = resumed.boss
	var arena: Node3D = boss.get_arena()
	for id in ARTIFACTS:
		resumed.session.claim(id, &"artifact") # The input playthrough separately earns all three.
		check(await use(resumed, arena.consoles[id], SOCKET_OFFSETS), "tidal socket accepts %s" % id)
	resumed.player.stamina_regen = 0.0
	resumed.player.get_health().current_health = 68
	resumed.player.stamina = 49.0
	resumed.player.potion_count = 2
	check(await use(resumed, arena.altar, ALTAR_OFFSETS), "the real altar starts Penjaga Pasang")
	check(await until(func(): return boss.get_mode_name() == &"fighting", 8.0), "Penjaga Pasang reaches combat")
	check(snapshot_is(boss.get_snapshot(), 68, 49.0, 2), "tidal altar records exact HP, stamina and ramuan")
	resumed.player.potion_count = 0
	check(await kill_player(resumed), "death during the tidal boss retries")
	check(await until(func(): return boss.get_mode_name() == &"rearmed", 6.0), "tidal boss returns dormant for retry")
	check(resources_match(resources(resumed.player), 68, 49.0, 2), "tidal retry restores original resources, not a fresh heal")
	check(await use(resumed, arena.altar, ALTAR_OFFSETS), "tidal altar restarts the attempt")
	boss.get_boss_health().apply_damage(boss.get_boss_health().current_health)
	check(await until(func(): return boss.get_status().contains("terbuka"), 9.0), "tidal victory fully opens the dock gate")
	await frames(4)
	await teleport(resumed, boss.to_global(Vector3(0, 0.2, -21.0)))
	check(await until(func(): return resumed.session.puzzle_progress.get(SAVE.KEY_ISLAND_COMPLETED, false), 3.0), "real tidal dock completes the second island")
	check(visible_button(resumed.presentation, "Berlayar ke Pulau 2") == null, "tidal ending does not loop back to its own voyage")
	var finished_save := SAVE.read_save()
	check(finished_save.get("active_island") == 2 and finished_save["session"]["puzzle_progress"].get("island_completed", false), "disk preserves second-island completion")
	await end_game(resumed)
	var finished := load_game(finished_save)
	check(finished.island_index == 2 and paused and visible_button(finished.presentation, "Run Baru (Pulau 1)") != null, "continued campaign shows the second ending with a new-run option")
	await end_game(finished)
