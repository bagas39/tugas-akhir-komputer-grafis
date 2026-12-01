extends "res://scripts/tests/island_playthrough.gd"
## Reruntuhan Pasang (Pulau 2) full-run playthrough bot. Same input-only rules as the Island 1 bot it extends: only real
## InputEventKey / InputEventMouseButton / InputEventMouseMotion events through Input.parse_input_event, no teleports, no
## state writes. Route: spawn -> Rumah Pompa (switch puzzle) -> forest artifact -> back via spawn -> Katup Pasang (valve
## puzzle) -> energy artifact -> Akuaduk (ramp, four real sprint jumps, artifact, lever, return ramp) -> summit_boss route ->
## Gatekeeper arena (3 sockets, altar, real combat with retries via the inherited _boss_fight) -> dock -> ending.
##   Editor:  C:/Godot/godot.exe --headless --fixed-fps 60 --path . res://scenes/world/island_game.tscn -- --qa-tidal-playthrough
##   Export:  the-lost-island.exe --headless --fixed-fps 60 -- --qa-tidal-playthrough
## island_game starts Island 2 fresh with saving disabled and calls attach(game, user_args). User args: --shots, --attempts=N.
## Exit code 0 = ending reached and verified (island_completed flag, Pulau 2 outro title and map return), 1 = failure.
## Log: res://tmp/tidal_playthrough/run.log (editor) or user://tidal_playthrough/run.log (export).

const T_EDITOR_OUT_DIR := "res://tmp/tidal_playthrough/"
const T_EXPORT_OUT_DIR := "user://tidal_playthrough/"
const T_STAGE_ENTRY := 13.0  ## module-local z of the south approach point shared by all three trials

var trials: Node3D
var pump: Node3D
var valves: Node3D
var aqueduct: Node3D


func attach(game_node: Node3D, args: PackedStringArray) -> void:
	super.attach(game_node, args)
	OUT_DIR = T_EDITOR_OUT_DIR if OS.has_feature("editor") else T_EXPORT_OUT_DIR


# ======================================================================================================================
# Variant tables (read from the boss; the base fight logic is reused unchanged)
# ======================================================================================================================

func _attack_cfg(kind: StringName) -> Dictionary:
	return ENC.TIDAL_ATTACKS[kind] if ENC.TIDAL_ATTACKS.has(kind) else {}


func _pause_length() -> float:
	return ENC.TIDAL_PAUSE_PHASE_TWO if boss.phase == 2 else ENC.TIDAL_PAUSE_PHASE_ONE


func _check_ending() -> String:
	if not bool(session.puzzle_progress.get(&"island_completed", false)):
		return "boss.completed fired but puzzle_progress[island_completed] is not set"
	var constants: Dictionary = presentation.get_script().get_script_constant_map()
	var title: Label = presentation.get("_end_title")
	if title == null or not constants.has("OUTRO_TITLE_2") or title.text != String(constants["OUTRO_TITLE_2"]):
		return "completion screen title is '%s', expected the Pulau 2 outro title" % [title.text if title != null else "<none>"]
	var voyage: Button = presentation.get("_voyage_button")
	if voyage == null or not voyage.is_visible_in_tree() or voyage.text != "Kembali ke Peta Pelayaran":
		return "Pulau 2 ending must let the player return to the voyage map"
	if get_tree().get_nodes_in_group(&"player").is_empty():
		return "player left the player group at the ending"
	return ""


# ======================================================================================================================
# Main script
# ======================================================================================================================

func _run() -> void:
	await get_tree().physics_frame
	_start_frame = Engine.get_physics_frames()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await _wait(0.5)
	await _bind()
	await _wait(1.0)
	_stage = "spawn"
	var start := player.global_position
	_say("start pos=%s hp=%d potions=%d camera_yaw=%.2f" % [start, player.get_health().current_health, player.potion_count, camera.get_yaw()])
	var spawn_anchor: Vector3 = game.get_world_anchor(&"spawn")
	if _flat(start - spawn_anchor).length() > 0.5 or not player.is_on_floor():
		await _fail("not standing on the initial spawn anchor %s: %s floor=%s" % [spawn_anchor, start, player.is_on_floor()])
	await _shot("00-spawn")
	await _play(_stage_pump_house)
	await _play(_stage_valve_array)
	await _play(_stage_aqueduct)
	await _play(_stage_tidal_boss)
	await _stage_ending()


func _bind() -> void:
	player = game.get_node_or_null(^"Player")
	camera = game.get_node_or_null(^"Camera3D")
	session = game.get("session")
	interactor = game.get("interactor")
	terrain = game.get("terrain")
	boss = game.get("boss")
	presentation = game.get("presentation")
	trials = game.get("objectives")
	if int(game.get("island_index")) != 2:
		await _fail("island_game is not running Island 2 (island_index=%s)" % [game.get("island_index")])
	if player == null or camera == null or session == null or interactor == null or terrain == null or boss == null or trials == null:
		await _fail("island_game is missing Player/Camera3D/session/interactor/terrain/boss/objectives")
	if not trials.has_method("get_module"):
		await _fail("objectives root has no get_module(); is TidalTrials attached?")
	pump = trials.get_module(&"symbol")
	valves = trials.get_module(&"energy")
	aqueduct = trials.get_module(&"summit")
	symbol = pump
	energy = valves
	summit = aqueduct
	if pump == null or valves == null or aqueduct == null:
		await _fail("TidalTrials modules symbol/energy/summit not built")
	var needs := {
		"player": [player, ["is_dead", "get_health", "is_attacking", "is_drinking", "is_dodging", "can_interact"]],
		"camera": [camera, ["get_yaw", "is_mouse_captured", "is_paused"]],
		"terrain": [terrain, ["get_route_points"]],
		"pump": [pump, ["get_switch_count", "get_switch_interactable", "get_switch_stand", "get_progress", "get_target", "get_affected", "is_solved", "get_artifact", "get_artifact_stand"]],
		"valves": [valves, ["get_valve_count", "get_valve_interactable", "get_valve_stand", "get_levels", "get_press_order", "is_solved", "get_artifact", "get_artifact_stand"]],
		"aqueduct": [aqueduct, ["get_route_waypoints", "get_jump_segments", "get_platforms", "get_shortcut_lever", "get_shortcut_stand", "get_shortcut_waypoints", "is_shortcut_open", "get_exit_point", "get_artifact", "get_artifact_stand"]],
		"boss": [boss, ["get_attack_state", "get_attack_kind", "get_attack_timing", "get_telegraph", "get_boss", "get_mode_name", "get_arena", "is_won"]],
		"interactor": [interactor, ["get_target", "get_prompt"]],
	}
	for key in needs:
		var node: Object = needs[key][0]
		for method: String in needs[key][1]:
			if not node.has_method(method):
				await _fail("dependency %s lacks method %s()" % [key, method])
	if not bool(boss.get("tidal_variant")):
		await _fail("boss is not the tidal variant")
	if get_tree().get_nodes_in_group(&"player").is_empty():
		await _fail("player is not in group `player` (combat_enabled false?)")
	boss.completed.connect(func() -> void: _completed = true)
	boss.get_arena().gate_opened.connect(func() -> void: _gate_opened = true)
	if get_tree().paused or camera.is_paused():
		await _fail("game is paused at start (menu/intro visible?)")
	if not camera.is_mouse_captured():
		await _fail("camera mouse-look is not captured; mouse motion would be ignored")
	_mouse_motion(Vector2(1.0, 0.0))
	await _step()


# ======================================================================================================================
# Shared module helpers
# ======================================================================================================================

func _enter_module(module: Node3D) -> void:
	await _walk_to(module.to_global(Vector3(0, 0, T_STAGE_ENTRY)), 1.5, true)
	await _walk_to(module.to_global(Vector3(0, 0, 9.0)), 0.8, false)


func _leave_module(module: Node3D) -> void:
	await _walk_to(module.to_global(Vector3(0, 0, 9.0)), 0.8, false)
	await _walk_to(module.to_global(Vector3(0, 0, T_STAGE_ENTRY)), 1.5, true)


## spawn -> module via the named route (join nearest point after a respawn), ending at its south approach.
func _spawn_to(route: StringName, module: Node3D) -> void:
	var spawn_anchor: Vector3 = game.get_world_anchor(&"spawn")
	await _follow(_route_world(route, false, spawn_anchor, 0.0, module.global_position, 14.0), 2.0, true)
	await _enter_module(module)


# ======================================================================================================================
# Rumah Pompa: nine switches, each press flips itself and its four neighbours
# ======================================================================================================================

func _pump_node_local(col: int, row: int) -> Vector3:
	return pump.to_local(pump.get_switch_stand(row * 3 + col))


## Minimal press set (switch indices) that turns the current lit state into the target board, from the module's own
## get_affected() graph. Empty when the board already matches.
func _pump_plan() -> Array[int]:
	var state: Array = pump.get_progress()
	var target: Array = pump.get_target()
	var count: int = state.size()
	var best_mask := -1
	var best_bits := 99
	for mask in (1 << count):
		var lit := state.duplicate()
		var bits := 0
		for i in count:
			if mask & (1 << i):
				bits += 1
				for j: int in pump.get_affected(i):
					lit[j] = not lit[j]
		if lit == target and bits < best_bits:
			best_bits = bits
			best_mask = mask
	var plan: Array[int] = []
	if best_mask > 0:
		for i in count:
			if best_mask & (1 << i):
				plan.append(i)
	return plan


func _pump_goto_node(from: Vector2i, to: Vector2i) -> void:
	# Stand nodes sit in the corridors between pedestals; axis-aligned moves between them stay clear of every pedestal.
	if from.x != to.x:
		await _walk_to(pump.to_global(_pump_node_local(to.x, from.y)), 0.3, false)
	if from.y != to.y:
		await _walk_to(pump.to_global(_pump_node_local(to.x, to.y)), 0.3, false)


func _stage_pump_house() -> void:
	_stage = "pump_house"
	if session.is_collected(&"forest_artifact"):
		return
	await _spawn_to(&"spawn_symbol", pump)
	if _restart:
		return
	await _shot("01-pump-house")
	var node := Vector2i(2, 2)
	await _walk_to(pump.to_global(Vector3(0, 0, _pump_node_local(2, 2).z)), 0.5, false)
	await _walk_to(pump.to_global(_pump_node_local(2, 2)), 0.3, false)
	if not pump.is_solved():
		while not pump.is_solved():
			if _restart:
				return
			var plan := _pump_plan()
			if plan.is_empty():
				await _fail("pump board has no solving press set from %s (target %s)" % [pump.get_progress(), pump.get_target()])
			var pick := plan[0]
			var best := 99
			for index in plan:
				var dist := absi(index % 3 - node.x) + absi(index / 3 - node.y)
				if dist < best:
					best = dist
					pick = index
			var goal := Vector2i(pick % 3, pick / 3)
			await _pump_goto_node(node, goal)
			node = goal
			if _restart:
				return
			# One step in from the diagonal stand so this pedestal is unambiguously the nearest target.
			var near: Vector3 = _pump_node_local(goal.x, goal.y) - Vector3(0.35, 0.0, 0.35)
			await _walk_to(pump.to_global(near), 0.2, false)
			var before: Array = pump.get_progress()
			var item: Node3D = pump.get_switch_interactable(pick)
			await _interact(item, "pump switch %d (plan %s)" % [pick + 1, plan],
				func() -> bool: return pump.get_progress() != before or pump.is_solved())
			await _wait(0.2)
			await _walk_to(pump.to_global(_pump_node_local(goal.x, goal.y)), 0.3, false)
		_say("pump house solved, lit=%s" % [pump.get_progress()])
	await _shot("02-pump-solved")
	await _wait(1.4)
	if _restart:
		return
	await _pump_goto_node(node, Vector2i(2, 0))
	await _walk_to(pump.to_global(Vector3(0, 0, _pump_node_local(2, 0).z)), 0.4, false)
	await _walk_to(pump.to_global(Vector3(0, 0, -1.0)), 0.5, false)
	await _walk_to(pump.get_artifact_stand(), 0.4, false)
	var artifact: Node3D = pump.get_artifact()
	await _interact(artifact, "forest artifact", func() -> bool: return session.is_collected(&"forest_artifact"))
	_say("forest_artifact collected")
	await _shot("03-forest-artifact")
	await _walk_to(pump.to_global(Vector3(0, 0, _pump_node_local(2, 0).z)), 0.6, false)
	await _leave_module(pump)


# ======================================================================================================================
# Katup Pasang: four valves, each interaction raises its level by one
# ======================================================================================================================

func _stage_valve_array() -> void:
	_stage = "valve_array"
	if session.is_collected(&"energy_artifact"):
		return
	var spawn_anchor: Vector3 = game.get_world_anchor(&"spawn")
	# Back out of the pump house's route to spawn (reverse spawn_symbol), then spawn_energy; each skips what is already behind.
	if _flat(player.global_position - pump.global_position).length() < 30.0:
		await _follow(_route_world(&"spawn_symbol", true, pump.global_position, 14.0), 2.0, true)
	await _follow(_route_world(&"spawn_energy", false, spawn_anchor, 0.0, valves.global_position, 14.0), 2.0, true)
	await _enter_module(valves)
	if _restart:
		return
	await _shot("04-valve-array")
	if not valves.is_solved():
		while true:
			if _restart:
				return
			var order: Array = valves.get_press_order()
			if order.is_empty():
				break
			var index: int = order[0]
			await _walk_to(valves.get_valve_stand(index), 0.3, false)
			var before: int = valves.get_levels()[index]
			var item: Node3D = valves.get_valve_interactable(index)
			await _interact(item, "valve %d (level %d, order %s)" % [index, before, order],
				func() -> bool: return valves.get_levels()[index] != before or valves.is_solved())
			await _wait(0.25)
		await _wait(0.5)
		if not valves.is_solved():
			await _fail("valves at target levels but the array is not solved; levels=%s" % [valves.get_levels()])
		_say("valve array solved, levels=%s" % [valves.get_levels()])
	await _shot("05-valves-solved")
	await _wait(1.4)
	if _restart:
		return
	await _walk_to(valves.to_global(Vector3(0, 0, 7.6)), 0.5, false)
	await _walk_to(valves.to_global(Vector3(0, 0, 5.5)), 0.3, false)
	await _walk_to(valves.to_global(Vector3(0, 0, 2.5)), 0.4, false)
	await _walk_to(valves.to_global(Vector3(0, 0, -2.0)), 0.5, false)
	await _walk_to(valves.get_artifact_stand(), 0.4, false)
	var artifact: Node3D = valves.get_artifact()
	await _interact(artifact, "energy artifact", func() -> bool: return session.is_collected(&"energy_artifact"))
	_say("energy_artifact collected")
	await _shot("06-energy-artifact")
	await _walk_to(valves.to_global(Vector3(0, 0, 2.5)), 0.6, false)
	await _walk_to(valves.to_global(Vector3(0, 0, 5.5)), 0.4, false)
	await _walk_to(valves.to_global(Vector3(0, 0, 9.0)), 0.8, false)
	await _walk_to(valves.to_global(Vector3(0, 0, T_STAGE_ENTRY)), 1.5, true)


# ======================================================================================================================
# Akuaduk: ramp, four sprint jumps, summit artifact, lever, return ramp
# ======================================================================================================================

func _stage_aqueduct() -> void:
	_stage = "aqueduct"
	var needs_top: bool = not session.is_collected(&"summit_artifact") or not aqueduct.is_shortcut_open()
	if needs_top:
		if player.global_position.z > 54.0:
			var start: Vector3 = game.get_world_anchor(&"spawn")
			await _follow(_route_world(&"spawn_summit", false, start, 0.0, aqueduct.global_position, 16.0), 2.0, true)
		else:
			await _follow(_route_world(&"energy_summit", false, valves.global_position, 14.0, aqueduct.global_position, 16.0), 2.0, true)
		await _walk_to(aqueduct.to_global(Vector3(14.0, 0, 14.0)), 1.5, true)
		await _walk_to(aqueduct.to_global(Vector3(8.0, 0, 13.5)), 1.0, true)
		if _restart:
			return
		await _shot("07-aqueduct-foot")
		await _climb()
		if _restart:
			return
		_stage = "aqueduct_artifact"
		if not session.is_collected(&"summit_artifact"):
			await _walk_to(aqueduct.get_artifact_stand(), 0.4, false)
			await _interact(aqueduct.get_artifact(), "summit artifact", func() -> bool: return session.is_collected(&"summit_artifact"))
		_say("summit_artifact collected")
		await _shot("09-summit-artifact")
		_stage = "aqueduct_lever"
		if _restart:
			return
		if not aqueduct.is_shortcut_open():
			await _walk_to(aqueduct.get_shortcut_stand(), 0.4, false)
			await _interact(aqueduct.get_shortcut_lever(), "return-ramp lever", func() -> bool: return aqueduct.is_shortcut_open())
			await _wait(1.8)
		if _restart:
			return
		_stage = "aqueduct_descent"
		_say("descending the opened return ramp")
		var ramp: Array[Vector3] = aqueduct.get_shortcut_waypoints()
		_react = false
		await _walk_to(aqueduct.to_global(ramp[1]), 0.6, false)
		await _walk_to(aqueduct.to_global(ramp[2]), 1.0, false)
		_react = true
		await _walk_to(aqueduct.to_global(Vector3(ramp[2].x, 0.0, 11.5)), 1.0, false)
	else:
		await _walk_to(aqueduct.to_global(Vector3(0.0, 0.0, 11.5)), 2.0, true)
	await _walk_to(aqueduct.to_global(Vector3(0.0, 0.0, 11.5)), 1.0, false)
	await _walk_to(aqueduct.get_exit_point(), 1.2, true)
	await _shot("10-aqueduct-exit")


## Ground -> ramp -> platforms -> summit block. A missed jump (fall) resumes from the nearest waypoint below.
func _climb() -> void:
	_stage = "aqueduct_climb"
	var wps: Array[Vector3] = aqueduct.get_route_waypoints()
	var segments: Array[Dictionary] = aqueduct.get_jump_segments()
	var goal: Vector3 = wps[wps.size() - 1]
	for attempt in 6:
		if _restart:
			return
		var local := aqueduct.to_local(player.global_position)
		if _flat(local - goal).length() < 1.0 and absf(local.y - goal.y) < 0.8:
			return
		var from := _nearest_waypoint(wps, local)
		if attempt > 0:
			_say("climb retry %d from waypoint %d (local %s)" % [attempt, from, local])
		var fell := false
		await _walk_to(aqueduct.to_global(wps[from]), 0.5, false)
		for i in range(from, wps.size() - 1):
			if _restart:
				return
			var a: Vector3 = wps[i]
			var b: Vector3 = wps[i + 1]
			var jump := false
			for seg in segments:
				if (seg["from"] as Vector3).is_equal_approx(a) and (seg["to"] as Vector3).is_equal_approx(b):
					jump = true
			if jump:
				var landed: bool = await _leap(a, b)
				if not landed:
					fell = true
					break
				_say("jump %d landed at %s" % [i, aqueduct.to_local(player.global_position)])
			else:
				await _walk_to(aqueduct.to_global(b), 0.6 if i + 1 < wps.size() - 1 else 0.5, false)
		if not fell:
			_say("aqueduct top reached at %s" % [aqueduct.to_local(player.global_position)])
			return
		await _wait(0.6)
	await _fail("could not complete the aqueduct jumps in 6 attempts (pos %s)" % [aqueduct.to_local(player.global_position)])


func _nearest_waypoint(wps: Array[Vector3], local: Vector3) -> int:
	var best := 0
	var best_d := 1.0e9
	for i in wps.size():
		if absf(wps[i].y - local.y) > 0.9:
			continue
		var d := _flat(wps[i] - local).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func _on_platform(point: Vector3, top: float, margin: float) -> bool:
	for platform: Dictionary in aqueduct.get_platforms():
		if absf(float(platform["top"]) - top) > 0.2:
			continue
		if point.x >= float(platform["x0"]) + margin and point.x <= float(platform["x1"]) - margin \
				and point.z >= float(platform["z0"]) + margin and point.z <= float(platform["z1"]) - margin:
			return true
	return false


## Run up along the platform, sprint-jump at the edge, keep steering toward the landing waypoint. Returns false if we fell.
func _leap(a: Vector3, b: Vector3) -> bool:
	var dir := _flat(b - a).normalized()
	var run_up := a
	for d in [3.0, 2.5, 2.0, 1.5, 1.0, 0.6]:
		var p: Vector3 = a - dir * d
		p.y = a.y
		if _on_platform(p, a.y, 0.3):
			run_up = p
			break
	var edge := 0.0
	while edge < 6.0 and _on_platform(a + dir * edge, a.y, -0.02):
		edge += 0.05
	_say("leap %s -> %s: run-up %s, edge %.2f m ahead" % [a, b, run_up, edge])
	await _walk_to(aqueduct.to_global(run_up), 0.25, false)
	var a_world := aqueduct.to_global(a)
	var b_world := aqueduct.to_global(b)
	var jumped := false
	var air_frames := 0
	var frames := 0
	while frames < 60 * 5:
		frames += 1
		if _restart:
			return true
		var pos := player.global_position
		var travelled := _flat(pos - a_world).dot(dir)
		var to_b := _flat(b_world - pos)
		if not jumped:
			_drive(to_b if travelled > -1.0 else _flat(a_world - pos), true)
			if player.is_on_floor() and travelled >= edge - 0.15:
				jumped = true
				_pulse(&"jump")
		else:
			_drive(to_b, true)
			air_frames += 1
			if air_frames > 8 and player.is_on_floor():
				_stop()
				var local := aqueduct.to_local(pos)
				return _flat(local - b).length() < 1.6 and absf(local.y - b.y) < 0.7
		await _step()
	_stop()
	return false


# ======================================================================================================================
# Boss approach (the arena itself is the inherited _boss_arena / _boss_fight / _stage_ending)
# ======================================================================================================================

func _stage_tidal_boss() -> void:
	_stage = "boss_approach"
	var exit_point: Vector3 = aqueduct.get_exit_point()
	var b_origin: Vector3 = boss.global_position
	var lane: Array[Vector3] = []
	for p in _route_world(&"summit_boss", false, aqueduct.global_position, 0.0):
		if p.z > exit_point.z - 3.0:
			continue
		if p.z - b_origin.z < 14.5:
			continue
		lane.append(p)
	await _follow(lane, 2.0, true)
	await _walk_to(boss.to_global(Vector3(2.0, 0, 13.0)), 1.0, true)
	if _restart:
		return
	await _shot("11-arena-entrance")
	await _boss_arena()
