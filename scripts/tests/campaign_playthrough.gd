extends "res://scripts/tests/lighthouse_playthrough.gd"
## Continuous campaign input QA: main menu -> Pantai Latihan -> Peta -> Pulau 1 -> dock -> Peta -> Pulau 2 -> dock -> Peta -> Pulau 3
## (Tanjung Mercusuar: lantern altar, then dock) -> final chart (TAMAT), with save reinstatement. Same input-only rules as the
## island bots it extends (real InputEvents, no teleports, no state writes);
## menus, charts and pause panels are driven with real mouse clicks on the visible buttons. The bot only READS state.
##
## Entry: island_game._ready() constructs this node when `--qa-campaign` is present (before the title reads its save state),
## adds it under the SceneTree root (it survives every scene swap) and calls attach(game, user_args).
##   godot --headless --fixed-fps 60 --path . -- --qa-campaign --qa-campaign-slot=x --qa-campaign-stop=map2
##   godot --headless --fixed-fps 60 --path . -- --qa-campaign --qa-campaign-slot=x --qa-campaign-resume
## Flags: --qa-campaign-slot=<[A-Za-z0-9_-]{1,40}> private scratch under user://qa_campaign/<slot>/ (default run-<pid>-<unix>)
##   --qa-campaign-resume      keep the slot; start from the main menu with Lanjutkan dari Simpanan (needs an explicit slot)
##   --qa-campaign-stop=tutorial|map1|map2|map3|final   park there through the real UI (Keluar) and keep the slot
##   --qa-campaign-keep        keep the slot at exit; --qa-campaign-no-midrun skips the mid-island chart round trips
##   --qa-campaign-procedural=true|false  sets the menu checkbox; also --shots, --attempts=N, --seed=N (menu seed)
## IslandSave.save_path points at the scratch slot for the whole process; the real user://island_save.json is never touched.
## Refuses (exit 2) with --qa-no-save, --qa-playthrough, --qa-tidal-playthrough, --qa-baseline or a bad slot/stop.
## Exit 0 = pass (RESULT PASS line in the log), 1 = failure. Log + screenshots: res://tmp/closure-campaign/ (editor) or
## user://closure-campaign/ (export). Charts reached: map1 (after the tutorial), map2 (after Pulau 1), map3 (after Pulau 2), final = TAMAT (after Pulau 3; Main Ulang on all three islands must leave the save bytes untouched).

const SAVE := preload("res://scripts/world/island_save.gd")
const FLOW := preload("res://scripts/world/campaign_flow.gd")
const C_EDITOR_OUT_DIR := "res://tmp/closure-campaign/"
const C_EXPORT_OUT_DIR := "user://closure-campaign/"
const SCRATCH_ROOT := "user://qa_campaign/"
const CONFLICTS: Array[String] = ["--qa-no-save", "--qa-playthrough", "--qa-tidal-playthrough", "--qa-baseline"]
const STOPS: Array[String] = ["", "tutorial", "map1", "map2", "map3", "final"]
const BTN_NEW := "Mulai Petualangan"
const BTN_CONTINUE := "Lanjutkan dari Simpanan"
const BTN_INTRO := "Mulai Menjelajah"
const BTN_VOYAGE := "Kembali ke Peta Pelayaran"
const BTN_MENU := "Menu Utama"
const BTN_QUIT := "Keluar"

var _slot := ""
var _scratch_dir := ""
var _resume := false
var _stop_at := ""
var _keep := false
var _midrun := true
var _procedural := ""
var _config_error := ""

var _island := 0  ## 0 = tutorial/menus, 1/2 = island being played
var _booted := false
var _stop_now := false
var _chart := ""
var _came_from_roundtrip := false
var _final_state := 0
var _replay_bytes := PackedByteArray()
var _island_step := 0
var _step_island := 0
var _midrun_done: Dictionary = {}
var _midrun_expect: StringName = &""
var _reloads := 0
var _sim_total := 0.0
var _last_scene_id := 0
var _exit_button := ""
var _shot_prefix := ""
var _tc: Dictionary = {}


# ======================================================================================================================
# Configuration (runs in _init so the scratch save is selected before the title reads Continue state)
# ======================================================================================================================

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var slot_given := false
	for arg in args:
		if CONFLICTS.has(arg):
			_config_error = "%s cannot be combined with --qa-campaign" % arg
		elif arg.begins_with("--qa-campaign-slot="):
			_slot = arg.get_slice("=", 1)
			slot_given = true
		elif arg == "--qa-campaign-resume":
			_resume = true
		elif arg.begins_with("--qa-campaign-stop="):
			_stop_at = arg.get_slice("=", 1)
		elif arg == "--qa-campaign-keep":
			_keep = true
		elif arg == "--qa-campaign-no-midrun":
			_midrun = false
		elif arg.begins_with("--qa-campaign-procedural="):
			_procedural = arg.get_slice("=", 1)
	if _config_error == "":
		if not slot_given:
			_slot = "run-%d-%d" % [OS.get_process_id(), int(Time.get_unix_time_from_system())]
		var pattern := RegEx.create_from_string("^[A-Za-z0-9_-]{1,40}$")
		if pattern.search(_slot) == null:
			_config_error = "bad --qa-campaign-slot '%s' (use 1-40 of A-Z a-z 0-9 _ -)" % _slot
		elif not STOPS.has(_stop_at):
			_config_error = "bad --qa-campaign-stop '%s' (tutorial|map1|map2|map3|final)" % _stop_at
		elif _resume and not slot_given:
			_config_error = "--qa-campaign-resume needs an explicit --qa-campaign-slot"
		elif _procedural != "" and _procedural != "true" and _procedural != "false":
			_config_error = "--qa-campaign-procedural must be true or false"
	if _config_error != "":
		return
	_scratch_dir = SCRATCH_ROOT + _slot
	SAVE.save_path = _scratch_dir + "/island_save.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_scratch_dir))
	if not _resume:
		SAVE.clear_save()


func attach(game_node: Node3D, args: PackedStringArray) -> void:
	if _config_error != "":
		printerr("[campaign QA] REFUSED: %s" % _config_error)
		get_tree().quit(2)
		return
	super.attach(game_node, args)
	OUT_DIR = C_EDITOR_OUT_DIR if OS.has_feature("editor") else C_EXPORT_OUT_DIR


func _keep_slot() -> bool:
	return _keep or _stop_at != ""


## Scratch cleanup after every save/quit path has finished (the runner leaves the tree last).
func _exit_tree() -> void:
	if _scratch_dir.is_empty() or _keep_slot():
		return
	var dir := DirAccess.open(_scratch_dir)
	if dir != null:
		for file in dir.get_files():
			if file.begins_with("island_save.json"):
				dir.remove(file)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_scratch_dir))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_ROOT))


# ======================================================================================================================
# Main loop: one phase per scene, every phase ends by navigating through the real UI
# ======================================================================================================================

func _run() -> void:
	await get_tree().physics_frame
	_start_frame = Engine.get_physics_frames()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_say("campaign QA: slot=%s resume=%s stop=%s keep=%s save=%s" % [
		_slot, _resume, _stop_at if _stop_at != "" else "-", _keep_slot(), ProjectSettings.globalize_path(SAVE.save_path)])
	_expect_pause = true
	await _wait_frames(30)
	while true:
		var scene := get_tree().current_scene
		var kind := _kind(scene)
		_begin_phase(scene)
		match kind:
			"title":
				await _phase_title()
			"tutorial":
				await _phase_tutorial()
			"map":
				await _phase_map()
			"island":
				await _phase_island()
			_:
				await _fail("unknown current scene %s" % [scene])
		await _settle()


func _kind(scene: Node) -> String:
	if scene == null:
		return ""
	if scene is Control:
		return "map"
	if scene.has_method(&"get_step_state"):
		return "tutorial"
	if scene.has_method(&"get_world_anchor"):
		return "title" if bool(scene.get("start_in_menu")) else "island"
	return ""


func _begin_phase(scene: Node) -> void:
	_sim_total += _now()
	_start_frame = Engine.get_physics_frames()
	_last_scene_id = scene.get_instance_id()
	_unbind()
	_pending.clear()
	_held.clear()
	_restart = false
	_react = true
	_allow_death = false
	_completed = false
	_gate_opened = false
	_paused_frames = 0
	_esc_sent = 0
	_expect_pause = true
	_explore_deaths = 0
	_b_act = &""
	_b_kind = &""
	_b_dodged = false
	_b_evade_dir = Vector3.ZERO


## A phase must have navigated away; wait for the replacement scene to be in the tree and quiet.
func _settle() -> void:
	var frames := 0
	while true:
		var scene := get_tree().current_scene
		if scene != null and scene.get_instance_id() != _last_scene_id and scene.is_inside_tree():
			break
		frames += 1
		if frames > 60 * 20:
			await _fail("phase ended but the scene never changed")
		await _tick()
	await _wait_frames(20)


func _unbind() -> void:
	_release_all()
	player = null
	camera = null
	session = null
	interactor = null
	terrain = null
	boss = null
	presentation = null
	symbol = null
	energy = null
	summit = null
	trials = null
	pump = null
	valves = null
	aqueduct = null


func _tick() -> void:
	await get_tree().physics_frame


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


# ======================================================================================================================
# Title
# ======================================================================================================================

func _phase_title() -> void:
	game = get_tree().current_scene
	presentation = game.get("presentation")
	_shot_prefix = "title"
	if _booted:
		await _fail("unexpected return to the title outside a QA navigation step")
	_booted = true
	var cont := await _wait_button(BTN_CONTINUE, 10.0, false)
	if cont == null:
		await _fail("main menu never showed '%s'" % BTN_CONTINUE)
	await _shot("00-main-menu")
	if _resume:
		if cont.disabled:
			await _fail("--qa-campaign-resume but the slot has no valid save (%s)" % SAVE.save_path)
		_say("resume: main menu -> %s" % BTN_CONTINUE)
		_came_from_roundtrip = true
		await _press_change(BTN_CONTINUE)
		return
	if not cont.disabled:
		await _fail("fresh slot unexpectedly offers a save in the main menu")
	await _apply_menu_options()
	_say("new campaign: main menu -> %s" % BTN_NEW)
	await _press_change(BTN_NEW)


func _apply_menu_options() -> void:
	if _procedural == "":
		return
	var want := _procedural == "true"
	for node in get_tree().root.find_children("*", "CheckBox", true, false):
		var check := node as CheckBox
		if check.is_visible_in_tree():
			if check.button_pressed != want:
				await _click(check)
			if check.button_pressed != want:
				await _fail("menu procedural checkbox did not toggle")
			return
	await _fail("menu procedural checkbox not found")


## After Menu Utama: the fresh title scene with its menu up.
func _wait_title() -> void:
	var cont := await _wait_button(BTN_CONTINUE, 15.0, false)
	var scene := get_tree().current_scene
	if cont == null or _kind(scene) != "title":
		await _fail("Menu Utama did not lead to the title menu")
	game = scene
	presentation = game.get("presentation")
	_last_scene_id = scene.get_instance_id()


# ======================================================================================================================
# Tutorial (Pantai Latihan)
# ======================================================================================================================

func _phase_tutorial() -> void:
	game = get_tree().current_scene
	_island = 0
	_shot_prefix = "tut"
	_stage = "tutorial"
	await _enter_play()
	await _bind_tutorial()
	_say("tutorial at section %d" % game.section)
	await _play(_tutorial_stage)
	if _stop_now:
		await _park_tutorial()
		return


func _bind_tutorial() -> void:
	player = game.get_node_or_null(^"Player")
	camera = game.get_node_or_null(^"Camera3D")
	session = game.get("session")
	interactor = game.get("interactor")
	if player == null or camera == null or session == null or interactor == null:
		await _fail("tutorial is missing Player/Camera3D/session/interactor")
	_tc = game.get_script().get_script_constant_map()
	for key in ["FLAG_POS", "LOG_Z", "LEVER_POS", "POTION_POS", "DUMMY_POS", "BOAT_STATION_POS"]:
		if not _tc.has(key):
			await _fail("tutorial constant %s not found" % key)
	if not camera.is_mouse_captured():
		await _fail("camera mouse-look is not captured in the tutorial")
	_mouse_motion(Vector2(1.0, 0.0))
	await _step()
	_expect_pause = false


func _tutorial_stage() -> void:
	if game.section == 0:
		_stage = "tut_gerak"
		await _tut_look()
		if _restart:
			return
		await _walk_to(game.to_global(_tc["FLAG_POS"]), 1.5, true)
		await _tut_wait_section(1)
		if _restart:
			return
		if _stop_at == "tutorial":
			_stop_now = true
			return
	if game.section == 1:
		_stage = "tut_lompat"
		await _tut_section_one()
		if _restart:
			return
	if game.section == 2:
		_stage = "tut_tempur"
		await _tut_section_two()
		if _restart:
			return
	_stage = "tut_perahu"
	await _tut_boat()


## Real mouse motion both ways (the section needs about one radian of camera travel).
func _tut_look() -> void:
	_mouse_motion(Vector2(500.0, 0.0))
	await _wait(0.25)
	_mouse_motion(Vector2(-500.0, 0.0))
	await _wait(0.25)


func _tut_wait_section(index: int) -> void:
	var frames := 0
	while game.section < index:
		if _restart:
			return
		frames += 1
		if frames > 60 * 6:
			await _fail("tutorial section %d never completed; steps=%s" % [index - 1, game.get_step_state().keys()])
		await _step()
	_say("tutorial section %d complete" % (index - 1))
	await _expect_save("tutorial checkpoint %d" % index, {"active_island": 0, "tutorial_step": index})


func _tut_section_one() -> void:
	await _wait(1.4)  # gate 1 door sinks
	await _tut_cross_log()
	if _restart:
		return
	var potion := _find_pickup(&"tutorial_potion")
	if potion != null and game.potion_pickup.visible:
		await _walk_to(potion.global_position, 1.4, false)
		await _interact(potion, "tutorial potion", func() -> bool: return not game.potion_pickup.visible)
	await _walk_to(game.to_global(_tc["LEVER_POS"] + Vector3(0.0, 0.0, 1.6)), 0.6, false)
	var lever: Node3D = game.get("_lever_station")
	await _interact(lever, "gate lever", func() -> bool: return game.get_step_state().has(&"lever"))
	await _tut_wait_section(2)


## Sprint at the log and jump a little before contact; retries with other take-off distances if the log blocks us.
func _tut_cross_log() -> void:
	var log_z: float = _tc["LOG_Z"]
	var takeoffs: Array[float] = [log_z + 2.4, log_z + 3.0, log_z + 1.9, log_z + 3.6]
	for attempt in takeoffs.size():
		await _walk_to(game.to_global(Vector3(0.0, 0.0, log_z + 8.0)), 0.8, false)
		var jumped := false
		var frames := 0
		while frames < 60 * 4:
			frames += 1
			if _restart:
				return
			var here := player.global_position
			if here.z < log_z - 1.4:
				break
			_drive(game.to_global(Vector3(0.0, 0.0, log_z - 6.0)) - here, true)
			if not jumped and player.is_on_floor() and here.z <= takeoffs[attempt]:
				jumped = true
				_pulse(&"jump")
			await _step()
		_stop()
		if player.global_position.z < log_z - 1.4:
			_say("log crossed on attempt %d" % (attempt + 1))
			return
		_say("log jump attempt %d failed at %s" % [attempt + 1, player.global_position])
	await _fail("could not jump the practice log")


func _tut_section_two() -> void:
	await _wait(1.4)  # gate 2 door sinks
	await _walk_to(game.to_global(Vector3(0.0, 0.0, -34.0)), 1.0, true)
	await _walk_to(game.to_global(Vector3(0.0, 0.0, -45.0)), 1.0, true)
	var dummy_pos: Vector3 = _tc["DUMMY_POS"]
	await _walk_to(game.to_global(dummy_pos + Vector3(0.0, 0.0, 3.0)), 0.6, false)
	var dummy: Node3D = game.dummy
	await _attack_until(dummy, func() -> bool: return game.dummy.health.is_dead, "training board")
	if _restart:
		return
	await _tut_block()
	if _restart:
		return
	# One roll once the stamina allows it.
	var frames := 0
	while player.stamina < 30.0 and frames < 60 * 6:
		frames += 1
		await _step()
	_set_action(&"move_forward", true)
	_pulse(&"dodge")
	frames = 0
	while not game.get_step_state().has(&"dodge"):
		frames += 1
		if frames > 120:
			await _fail("dodge did not complete the dodge step")
		await _step()
	_stop()
	frames = 0
	while game.get_guard() == null:
		frames += 1
		if _restart:
			return
		if frames > 180:
			await _fail("the practice guard never appeared")
		await _step()
	# Enter the stone ring through its north gap so the guard can reach us.
	await _walk_to(game.to_global(Vector3(1.43, 0.0, -52.0)), 0.5, false)
	await _walk_to(game.to_global(Vector3(1.43, 0.0, -58.5)), 0.5, false)
	await _walk_to(game.to_global(Vector3(1.43, 0.0, -62.0)), 0.8, false)
	var guard: Node3D = game.get_guard()
	while guard != null and is_instance_valid(guard) and not guard.is_dead():
		if _restart:
			return
		await _fight(guard)
	frames = 0
	while not game.get_step_state().has(&"enemy"):
		frames += 1
		if frames > 120:
			await _fail("guard defeated but the enemy step is not marked")
		await _step()
	if player.get_health().current_health < player.get_health().max_health and player.potion_count > 0:
		_pulse(&"potion")
		await _wait(2.5)
	_say("tutorial combat done; steps=%s" % [game.get_step_state().keys()])


## Hold the real block button only once the last swing (and any queued press) has fully settled, and keep holding until the
## game itself counts the step (its block timer runs on physics delta, so slow attack prefs or hit-stop only stretch the hold).
func _tut_block() -> void:
	for attempt in 3:
		_stop()
		var settle := 0
		var calm := 0
		while calm < 12 and settle < 60 * 8:
			settle += 1
			calm = calm + 1 if (not player.is_attacking() and _pending.is_empty() and not player.is_dodging()) else 0
			await _step()
			if _restart:
				return
		_set_action(&"block", true)
		var blocking_frames := 0
		var held := 0
		while held < 60 * 6 and not game.get_step_state().has(&"block"):
			held += 1
			if player.is_blocking():
				blocking_frames += 1
			await _step()
			if _restart:
				return
		_set_action(&"block", false)
		if game.get_step_state().has(&"block"):
			_say("block step done on attempt %d after %d blocking frames" % [attempt + 1, blocking_frames])
			return
		_say("block attempt %d: %d blocking frames in %d held, stamina=%d attacking=%s" % [
			attempt + 1, blocking_frames, held, int(player.stamina), player.is_attacking()])
		await _wait(0.5)
	await _fail("holding block never completed the block step")


## Swing at a stationary target (training board) until `done`.
func _attack_until(target: Node3D, done: Callable, label: String, limit := 60.0) -> void:
	var start := _now()
	while not done.call():
		if _restart:
			_stop()
			return
		if _now() - start > limit:
			await _fail("could not finish '%s' within %d s" % [label, int(limit)])
		var to := _flat(target.global_position - player.global_position)
		if to.length() > 2.0:
			_drive(to, to.length() > 5.0)
		elif absf(angle_difference(player.rotation.y, atan2(to.x, to.z))) > 0.3:
			_drive(to, false)
		else:
			_stop()
			_swing()
		await _step()
	_stop()


func _tut_boat() -> void:
	_stage = "tut_perahu"
	for waypoint: Vector3 in [Vector3(1.43, 0.0, -62.0), Vector3(1.43, 0.0, -70.0), Vector3(1.43, 0.0, -78.5),
			Vector3(1.0, 0.0, -84.0), Vector3(0.0, 0.0, -91.0)]:
		await _walk_to(game.to_global(waypoint), 0.8 if waypoint.z > -80.0 else 1.0, waypoint.z < -85.0)
		if _restart:
			return
	var boat: Node3D = game.get("_boat_station")
	await _walk_to(game.to_global(_tc["BOAT_STATION_POS"] + Vector3(0.0, 0.0, 2.2)), 0.6, false)
	await _interact(boat, "boat to the voyage chart", func() -> bool: return game.is_finished())
	_stop()
	_say("tutorial finished; sailing to the chart")


func _park_tutorial() -> void:
	_release_all()
	_expect_pause = true
	await _tap_key(KEY_ESCAPE)
	var waited := 0
	while not (camera.get_pause_panel().visible and get_tree().paused):
		waited += 1
		if waited > 120:
			await _fail("Esc did not open the tutorial pause panel")
		await _tick()
	_say("PARKED in the tutorial after section 1 (save step 1)")
	_exit_button = BTN_QUIT
	await _finish(true)


# ======================================================================================================================
# Voyage chart
# ======================================================================================================================

func _phase_map() -> void:
	_island = 0
	_shot_prefix = "chart"
	_stage = "chart"
	var map := get_tree().current_scene
	await _wait_frames(30)
	var save: Dictionary = SAVE.read_save()
	if save.is_empty():
		await _fail("chart shown but the slot has no valid save")
	var active := int(save["active_island"])
	var current: Dictionary = save["session"]
	var done_now := _cleared(current)
	if active == 3 and done_now:
		_chart = "final"
	elif active == 2 and done_now:
		_chart = "map3"
	elif active == 1 and done_now:
		_chart = "map2"
	elif active == 1 and _initial(current):
		_chart = "map1"
	else:
		_chart = "midrun"
	var island_wanted := 3 if (active == 3 or _chart == "map3") else (2 if (active == 2 or _chart == "map2") else 1)
	if not bool(save["at_voyage_map"]) or int(save["tutorial_step"]) != 0:
		await _fail("chart %s but save is not parked at the map (at_voyage_map=%s tutorial_step=%s)" % [_chart, save["at_voyage_map"], save["tutorial_step"]])
	var completed: Variant = save.get("completed_island_sessions")
	if not completed is Dictionary or save.has("first_island_session"):
		await _fail("save is not canonical v4: completed_island_sessions missing or first_island_session present")
	var want_done := {"map1": [], "map2": [], "map3": ["1"], "final": ["1", "2"]}
	if _chart != "midrun":
		var keys: Array = (completed as Dictionary).keys()
		keys.sort()
		if keys != want_done[_chart]:
			await _fail("chart %s: completed_island_sessions keys %s, expected %s" % [_chart, keys, want_done[_chart]])
		for key: String in want_done[_chart]:
			if not _cleared((completed as Dictionary)[key]):
				await _fail("chart %s: completed_island_sessions[%s] is not a cleared session" % [_chart, key])
	var title := map.find_child("TitleLabel", true, false) as Label
	var wanted_title := "TAMAT" if _chart == "final" else "PETA PELAYARAN"
	if title == null or title.text != wanted_title:
		await _fail("chart title is '%s', expected '%s'" % [title.text if title != null else "<none>", wanted_title])
	var name_label := map.find_child("IslandNameLabel", true, false) as Label
	if name_label == null or not name_label.text.begins_with("Pulau %d" % island_wanted):
		await _fail("chart focus is '%s', expected Pulau %d" % [name_label.text if name_label != null else "<none>", island_wanted])
	if _chart == "midrun" and _midrun_expect != &"" and not (current["collected"] as Dictionary).has(String(_midrun_expect)):
		await _fail("parked mid-island save lost %s" % _midrun_expect)
	_say("chart '%s' (active=%d island_completed=%s) focus=%s" % [_chart, active, done_now, name_label.text])
	await _shot("chart-%s" % _chart)
	if _stop_at == _chart:
		await _park_at_title()
		return
	if _chart == "final":
		await _final_chart(map)
		return
	if not _came_from_roundtrip:
		await _roundtrip()
		return
	_came_from_roundtrip = false
	var action := map.find_child("ActionButton", true, false) as Button
	if action == null or action.disabled:
		await _fail("chart action button is missing or disabled")
	_say("chart action: '%s'" % action.text)
	await _press_change(action.text)


## Menu Utama -> main menu (Continue available) -> Lanjutkan dari Simpanan -> the same chart.
func _roundtrip() -> void:
	_say("save round trip: %s -> %s" % [BTN_MENU, BTN_CONTINUE])
	await _press_change(BTN_MENU)
	await _wait_title()
	var cont := _find_button(BTN_CONTINUE, false)
	if cont == null or cont.disabled:
		await _fail("main menu does not offer Continue although the chart save is parked")
	_came_from_roundtrip = true
	await _press_change(BTN_CONTINUE)


## Final chart: round trip, Main Ulang on all three islands (each replay must leave the save bytes untouched), then park.
func _final_chart(map: Node) -> void:
	if _final_state == 0:
		_final_state = 1
		await _roundtrip()
		return
	if _final_state > 1:
		await _expect_save_unchanged()
	if _final_state > 3:
		await _park_at_title()
		return
	var island := _final_state
	_final_state += 1
	_replay_bytes = FileAccess.get_file_as_bytes(SAVE.save_path)
	await _open_replay(map, island)


func _open_replay(map: Node, island: int) -> void:
	var pick := map.find_child("IslandButton%d" % island, true, false) as Button
	if pick == null:
		await _fail("chart has no IslandButton%d" % island)
	await _click(pick)
	var action := map.find_child("ActionButton", true, false) as Button
	if action == null or action.text != "Main Ulang":
		await _fail("cleared Pulau %d should offer 'Main Ulang', got '%s'" % [island, action.text if action != null else "<none>"])
	_say("replay Pulau %d through '%s'" % [island, action.text])
	await _press_change(action.text)


func _expect_save_unchanged() -> void:
	if FileAccess.get_file_as_bytes(SAVE.save_path) != _replay_bytes:
		await _fail("replay/back-out modified the campaign save bytes")
	_say("save bytes unchanged after replay")


func _park_at_title() -> void:
	await _press_change(BTN_MENU)
	await _wait_title()
	var cont := _find_button(BTN_CONTINUE, false)
	if cont == null or cont.disabled:
		await _fail("main menu does not offer Continue at the end of the run")
	_say("%s at chart '%s'" % ["PARKED" if _stop_at != "" else "CAMPAIGN COMPLETE: final chart verified", _chart])
	_exit_button = BTN_QUIT
	await _finish(true)


func _cleared(session_state: Variant) -> bool:
	if not session_state is Dictionary:
		return false
	var progress: Variant = (session_state as Dictionary).get("puzzle_progress", {})
	return progress is Dictionary and bool((progress as Dictionary).get("island_completed", false))


func _initial(session_state: Dictionary) -> bool:
	return (session_state["collected"] as Dictionary).is_empty() and (session_state["killed"] as Array).is_empty()


# ======================================================================================================================
# Islands
# ======================================================================================================================

func _phase_island() -> void:
	game = get_tree().current_scene
	_island = int(game.island_index)
	_shot_prefix = "i%d" % _island
	_stage = "island_enter"
	await _enter_play()
	if _island != _step_island:
		_island_step = 0
		_step_island = _island
	await _bind()
	_expect_pause = false
	if game.is_replay():
		await _phase_replay()
		return
	await _expect_save("island %d entry" % _island, {"active_island": _island, "at_voyage_map": false})
	_say("island %d bound: start pos=%s hp=%d potions=%d artifacts=%d" % [_island, player.global_position,
		player.get_health().current_health, player.potion_count, session.count_kind(&"artifact")])
	if _midrun_expect != &"":
		if not session.is_collected(_midrun_expect):
			await _fail("resumed island lost %s" % _midrun_expect)
		var checkpoint: Vector3 = session.checkpoint_transform.origin
		if _flat(player.global_position - checkpoint).length() > 3.0:
			await _fail("resumed island: player %s is not at the saved checkpoint %s" % [player.global_position, checkpoint])
		_say("mid-island save reinstated: %s kept, standing at checkpoint '%s'" % [_midrun_expect, session.checkpoint_id])
		_midrun_expect = &""
		_reloads += 1
		_deaths += 1  # lets _follow() join its road at the nearest point, like after a respawn
	await _shot("00-start")
	var steps: Array = _island_steps()
	while _island_step < steps.size():
		var step: Variant = steps[_island_step]
		_island_step += 1
		if step is Callable:
			await _play(step)
		elif _midrun and not _midrun_done.has(_island):
			_midrun_done[_island] = true
			_midrun_expect = &"forest_artifact"
			_say("mid-island: Esc -> %s -> Lanjutkan" % BTN_VOYAGE)
			await _pause_to_map()
			return
	await _island_ending()
	await _press_change(BTN_VOYAGE)


func _island_steps() -> Array:
	if _island == 3:
		return [_stage_mirror_garden, "midrun", _stage_weight_room, _stage_cliff_ridge, _stage_lighthouse_boss]
	if _island == 2:
		return [_stage_pump_house, "midrun", _stage_valve_array, _stage_aqueduct, _stage_tidal_boss]
	return [_stage_spawn_potion, _stage_symbol_puzzle, "midrun", _stage_energy_puzzle, _stage_summit, _stage_boss]


func _bind() -> void:
	if _island == 3:
		await _bind_lighthouse()
	elif _island == 2:
		await super._bind()
	else:
		await _bind_first()


func _bind_first() -> void:
	player = game.get_node_or_null(^"Player")
	camera = game.get_node_or_null(^"Camera3D")
	session = game.get("session")
	interactor = game.get("interactor")
	terrain = game.get("terrain")
	boss = game.get("boss")
	presentation = game.get("presentation")
	var objectives: Node = game.get("objectives")
	if player == null or camera == null or session == null or interactor == null or terrain == null or boss == null or objectives == null:
		await _fail("island_game is missing Player/Camera3D/session/interactor/terrain/boss/objectives")
	symbol = objectives.get_node_or_null(^"SymbolPillars")
	energy = objectives.get_node_or_null(^"EnergyPath")
	summit = objectives.get_node_or_null(^"SummitRoute")
	if symbol == null or energy == null or summit == null:
		await _fail("objective roots SymbolPillars/EnergyPath/SummitRoute not found")
	if get_tree().get_nodes_in_group(&"player").is_empty():
		await _fail("player is not in group `player`")
	boss.completed.connect(func() -> void: _completed = true)
	boss.get_arena().gate_opened.connect(func() -> void: _gate_opened = true)
	if get_tree().paused or camera.is_paused():
		await _fail("game is paused at start of play")
	if not camera.is_mouse_captured():
		await _fail("camera mouse-look is not captured; mouse motion would be ignored")
	_mouse_motion(Vector2(1.0, 0.0))
	await _step()


## Plays through any intro card with a real click, then waits for an unpaused, mouse-captured scene.
func _enter_play() -> void:
	var scene := get_tree().current_scene
	var cooldown := 0
	_expect_pause = true
	for i in 60 * 15:
		var cam := scene.get_node_or_null(^"Camera3D")
		if cam != null and cam.has_method(&"is_mouse_captured") and not get_tree().paused and cam.is_mouse_captured():
			await _wait_frames(30)
			return
		cooldown -= 1
		if cooldown <= 0:
			var button := _find_button(BTN_INTRO, true)
			if button != null:
				await _click(button)
				cooldown = 45
		await _tick()
	await _fail("scene never reached active play (paused=%s)" % get_tree().paused)


## Esc -> pause panel -> Kembali ke Peta Pelayaran.
func _pause_to_map() -> void:
	_release_all()
	var cam := camera
	_expect_pause = true
	await _tap_key(KEY_ESCAPE)
	var waited := 0
	while not (cam.get_pause_panel().visible and get_tree().paused):
		waited += 1
		if waited > 120:
			await _fail("Esc did not open the pause panel")
		await _tick()
	await _press_change(BTN_VOYAGE)


## Main Ulang entry: fresh unmodified island, then straight back out to the chart without touching the save.
func _phase_replay() -> void:
	_stage = "replay"
	_say("replay of Pulau %d: fresh island, artifacts=%d, floor=%s" % [_island, session.count_kind(&"artifact"), player.is_on_floor()])
	await _wait(1.0)
	if session.count_kind(&"artifact") != 0 or not player.is_on_floor():
		await _fail("replay did not start on a fresh island")
	await _shot("00-replay")
	await _pause_to_map()


func _island_ending() -> void:
	_stage = "ending"
	_allow_death = false
	_say("boss defeated; waiting for the gate")
	var waited := 0
	while not _gate_opened:
		waited += 1
		if waited > 60 * 20:
			await _fail("gate never finished opening after the boss fell")
		await _step()
	await _shot("12-gate-open")
	if _island == 3:
		var status: String = boss.get_status().to_lower()
		if not status.contains("nyalakan suar mercusuar"):
			await _fail("after the gate opened the boss status is '%s', expected the lantern prompt" % boss.get_status())
		await _stage_beacon()
	else:
		await _walk_to(boss.to_global(Vector3(0, 0, -10.0)), 1.5, false)
	var dock := boss.to_global(Vector3(0, 0, -21.5))
	var frames := 0
	while not _completed:
		frames += 1
		if frames > 60 * 25:
			await _fail("dock trigger never fired (player %s, dock %s)" % [player.global_position, dock])
		var to := _flat(dock - player.global_position)
		if to.length() > 0.8:
			_drive(to, false)
		else:
			_stop()
		await _step()
	_stop()
	_expect_pause = true
	await _wait(1.5)
	var overlay: bool = presentation != null and bool(presentation.get("_completed"))
	await _shot("13-ending")
	if not overlay:
		await _fail("boss.completed fired but the presentation shows no completion screen")
	var problem := _check_ending()
	if problem != "":
		await _fail(problem)
	_say("ENDING of Pulau %d reached: completion screen shown" % _island)


func _check_ending() -> String:
	if _island == 3:
		return _check_lighthouse_ending()
	if _island == 2:
		return super._check_ending()
	if not bool(session.puzzle_progress.get(&"island_completed", false)):
		return "boss.completed fired but puzzle_progress[island_completed] is not set"
	var title: Label = presentation.get("_end_title")
	if title == null or title.text != "PULAU 1 SELESAI":
		return "completion screen title is '%s', expected PULAU 1 SELESAI" % [title.text if title != null else "<none>"]
	var voyage: Button = presentation.get("_voyage_button")
	if voyage == null or not voyage.is_visible_in_tree() or voyage.text != BTN_VOYAGE:
		return "Pulau 1 ending must let the player return to the voyage chart"
	return ""


func _attack_cfg(kind: StringName) -> Dictionary:
	if _island == 3:
		return _lighthouse_attack_cfg(kind)
	if _island == 2:
		return super._attack_cfg(kind)
	return ENC.ATTACKS[kind] if ENC.ATTACKS.has(kind) else {}


func _pause_length() -> float:
	if _island == 2:
		return super._pause_length()
	return ENC.PAUSE_PHASE_TWO if boss.phase == 2 else ENC.PAUSE_PHASE_ONE


# ======================================================================================================================
# Real UI input
# ======================================================================================================================

func _find_button(text: String, enabled_only: bool) -> Button:
	for node in get_tree().root.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text == text and button.is_visible_in_tree() and not (enabled_only and button.disabled):
			return button
	return null


func _wait_button(text: String, seconds: float, enabled_only := true) -> Button:
	for i in int(seconds * 60.0):
		var button := _find_button(text, enabled_only)
		if button != null:
			return button
		await _tick()
	return null


## Real left click (motion, press, release) at the control's centre in window coordinates.
func _click(control: Control) -> void:
	_release_all()
	var position: Vector2 = get_tree().root.get_final_transform() * control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	await _tick()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = position
	down.global_position = position
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	await _tick()
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = position
	up.global_position = position
	up.button_mask = 0
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await _tick()


func _tap_key(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	await _tick()
	await _tick()
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await _tick()


## Clicks the visible enabled button and waits for the active scene to be replaced. Game bindings are dropped first: the
## old scene is freed by the navigation.
func _press_change(text: String) -> void:
	var old_id := get_tree().current_scene.get_instance_id()
	var button := await _wait_button(text, 10.0)
	if button == null:
		await _fail("button '%s' not found or disabled" % text)
		return
	_unbind()
	_say("click '%s'" % text)
	await _click(button)
	for i in 60 * 8:
		var scene := get_tree().current_scene
		if scene != null and scene.get_instance_id() != old_id:
			return
		await _tick()
	await _fail("first click on '%s' did not navigate" % text)


# ======================================================================================================================
# Save checks, reporting
# ======================================================================================================================

func _expect_save(label: String, want: Dictionary) -> Dictionary:
	var save: Dictionary = SAVE.read_save()
	if save.is_empty():
		await _fail("%s: slot save is missing or invalid (%s)" % [label, SAVE.save_path])
	for key in want:
		if save.get(key) != want[key]:
			await _fail("%s: save[%s]=%s, expected %s" % [label, key, save.get(key), want[key]])
	return save


func _shot(label: String) -> void:
	await super._shot("%s-%s" % [_shot_prefix, label])


func _fail(reason: String) -> void:
	if _restart:
		return  # unwinding after a death; the stage will be re-entered
	_release_all()
	var alive := is_instance_valid(player)
	var where := player.global_position if alive else Vector3.ZERO
	var hp: Variant = player.get_health().current_health if alive and player.get_health() != null else "?"
	_say("FAIL stage=%s pos=%s hp=%s reason=%s" % [_stage, where, hp, reason])
	await _finish(false)


func _finish(ok: bool) -> void:
	_release_all()
	var artifacts := -1
	if is_instance_valid(session):
		artifacts = session.count_kind(&"artifact")
	_say("RESULT %s | sim %.1f s | chart=%s kills=%d boss_attempts=%d deaths=%d reloads=%d | artifacts(last island)=%d | slot=%s" % [
		"PASS" if ok else "FAIL", _sim_total + _now(), _chart if _chart != "" else "-", _kills, _boss_attempts,
		_deaths - _reloads, _reloads, artifacts, _slot])
	var file := FileAccess.open(OUT_DIR + "run.log", FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_log) + "\n")
		file.close()
	var tree := get_tree()
	var code := 0 if ok else 1
	var scene := tree.current_scene
	if ok and _exit_button != "":
		# Real quit flow: click the button and let the game shut itself down.
		var button := _find_button(_exit_button, true)
		if button != null:
			await _click(button)
			for i in 60 * 3:
				await _tick()
	var pres: Variant = scene.get("presentation") if scene != null and not scene is Control else null
	if pres != null and is_instance_valid(pres as Object):
		(pres as Object).call(&"request_quit", code)
		if not bool((pres as Object).get("_quitting")):
			(pres as Object).call(&"request_quit", code)
	elif scene != null:
		FLOW.quit(scene, code)
	else:
		tree.quit(code)
	while true:
		await tree.physics_frame
