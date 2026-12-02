extends "res://scripts/tests/tidal_playthrough.gd"
## Tanjung Mercusuar (Pulau 3) route + puzzles + Penjaga Mercusuar + lantern altar, input-only like the island bots it
## extends (real InputEvents through the inherited helpers, no teleports, no state writes, no healing, no AI changes).
## Not an entry point of its own: campaign_playthrough.gd (the real-input campaign runner) extends this and calls the
## `_stage_*` functions for island 3. The bot only READS module/boss/session state.
## Route: spawn -> Kebun Cermin (mirrors) -> forest_artifact -> back via spawn -> Ruang Pemberat (balance crates) ->
## energy_artifact -> Punggung Tebing (shortcut lever, summit_artifact) -> summit_boss route -> Gatekeeper arena (3 sockets,
## altar, real combat with retries) -> gate -> lantern altar (beacon) -> dock -> ending.

const L_ROUTE_SYMBOL := &"spawn_symbol"
const L_ROUTE_ENERGY := &"spawn_energy"
const L_ROUTE_SUMMIT := &"spawn_summit"
const L_ROUTE_BOSS := &"summit_boss"
const L_SUMMIT_FOOTPRINT := 7.0  ## route points closer than this to the summit centre are handed over to the module stands

const GAP_RUN_UP := 3.0
const GAP_TAKEOFF_LEAD := 1.1  ## press jump this far before the takeoff edge: at sprint speed (0.15 m/frame) the floor is gone one frame after the lip and the press lands a frame later
const GAP_LANDING_RADIUS := 1.8
const GAP_ATTEMPTS := 4


## Mandatory jump gaps from terrain.layout["gaps"] ({id, start, end, width, depth}, terrain-local) in world space: {id, a, b}.
func _gaps_world() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var layout: Variant = terrain.get("layout")
	if not layout is Dictionary:
		return out
	for raw: Variant in (layout as Dictionary).get("gaps", []):
		var gap := raw as Dictionary
		out.append({"id": gap["id"], "a": terrain.to_global(gap["start"] as Vector3), "b": terrain.to_global(gap["end"] as Vector3)})
	return out


static func _seg_dist(point: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var length_sq := ab.length_squared()
	var p := Vector2(point.x - a.x, point.z - a.z)
	if length_sq < 0.0001:
		return p.length()
	return (p - ab * clampf(p.dot(ab) / length_sq, 0.0, 1.0)).length()


## Like _follow, but route points lying over a gap are dropped and every gap on a leg is crossed with a real sprint-jump
## from its takeoff edge (the end nearer to us). Without gaps this is _follow.
func _follow_gapped(points: Array[Vector3], tol: float, sprint: bool) -> void:
	var gaps := _gaps_world()
	var kept: Array[Vector3] = []
	for p in points:
		var over := false
		for gap in gaps:
			if _seg_dist(p, gap["a"], gap["b"]) < 0.6:
				over = true
		if not over:
			kept.append(p)
	var from := 0
	if _deaths > 0 and kept.size() > 2:
		var best := 1.0e9
		for i in kept.size():
			var d := _flat(kept[i] - player.global_position).length()
			if d < best:
				best = d
				from = i
	for i in range(from, kept.size()):
		if _restart:
			return
		await _cross_gaps_toward(kept[i], gaps)
		if _restart:
			return
		await _walk_to(kept[i], tol, sprint)


## Cross every gap lying on the straight leg from here to `target`, nearest first; a gap already behind us is skipped.
func _cross_gaps_toward(target: Vector3, gaps: Array[Dictionary]) -> void:
	for _round in gaps.size():
		var here := player.global_position
		var pick: Dictionary = {}
		var pick_dist := 1.0e9
		var takeoff := Vector3.ZERO
		var landing := Vector3.ZERO
		for gap in gaps:
			var a: Vector3 = gap["a"]
			var b: Vector3 = gap["b"]
			if _seg_dist(a, here, target) > 1.5 or _seg_dist(b, here, target) > 1.5:
				continue
			var da := _flat(a - here).length()
			var db := _flat(b - here).length()
			var near := minf(da, db)
			if near < pick_dist and absf(da - db) > 0.5 and near > 0.3:
				pick = gap
				pick_dist = near
				takeoff = a if da < db else b
				landing = b if da < db else a
		if pick.is_empty():
			return
		var crossed := false
		for attempt in GAP_ATTEMPTS:
			if _restart:
				return
			if await _leap_gap(takeoff, landing):
				crossed = true
				break
			_say("gap %s: jump attempt %d missed (pos %s)" % [pick["id"], attempt + 1, player.global_position])
			await _wait(0.6)
		if not crossed:
			await _fail("could not cross gap %s from %s to %s in %d attempts" % [pick["id"], takeoff, landing, GAP_ATTEMPTS])
		if _restart:
			return


## Run up to the takeoff edge, jump from valid floor only, keep steering (sprinting) to the landing until grounded.
func _leap_gap(takeoff: Vector3, landing: Vector3) -> bool:
	var dir := _flat(landing - takeoff).normalized()
	await _walk_to(takeoff - dir * GAP_RUN_UP, 0.35, false)
	if _restart:
		return true
	_say("gap leap %s -> %s (width %.1f m)" % [takeoff, landing, _flat(landing - takeoff).length()])
	var jumped := false
	var air_frames := 0
	var frames := 0
	while frames < 60 * 5:
		frames += 1
		if _restart:
			return true
		var pos := player.global_position
		var travelled := _flat(pos - takeoff).dot(dir)
		var to_landing := _flat(landing - pos)
		if not jumped:
			_drive(to_landing if travelled > -GAP_RUN_UP else _flat(takeoff - pos), true)
			if player.is_on_floor() and travelled >= -GAP_TAKEOFF_LEAD:
				jumped = true
				_pulse(&"jump")
		else:
			_drive(to_landing, true)
			air_frames += 1
			if air_frames > 8 and player.is_on_floor():
				_stop()
				return _flat(player.global_position - landing).length() < GAP_LANDING_RADIUS and absf(player.global_position.y - landing.y) < 1.0
		await _step()
	_stop()
	return false


func _lighthouse_attack_cfg(kind: StringName) -> Dictionary:
	return ENC.LIGHTHOUSE_ATTACKS[kind] if ENC.LIGHTHOUSE_ATTACKS.has(kind) else {}


# ======================================================================================================================
# Binding
# ======================================================================================================================

func _bind_lighthouse() -> void:
	player = game.get_node_or_null(^"Player")
	camera = game.get_node_or_null(^"Camera3D")
	session = game.get("session")
	interactor = game.get("interactor")
	terrain = game.get("terrain")
	boss = game.get("boss")
	presentation = game.get("presentation")
	trials = game.get("objectives")
	if int(game.get("island_index")) != 3:
		await _fail("island_game is not running Island 3 (island_index=%s)" % [game.get("island_index")])
	if player == null or camera == null or session == null or interactor == null or terrain == null or boss == null or trials == null:
		await _fail("island_game is missing Player/Camera3D/session/interactor/terrain/boss/objectives")
	if not trials.has_method("get_module"):
		await _fail("objectives root has no get_module(); is LighthouseTrials attached?")
	symbol = trials.get_module(&"symbol")
	energy = trials.get_module(&"energy")
	summit = trials.get_module(&"summit")
	if symbol == null or energy == null or summit == null:
		await _fail("LighthouseTrials modules symbol/energy/summit not built")
	var needs := {
		"mirrors": [symbol, ["get_mirror_interactable", "get_mirror_stand", "get_angles", "get_press_order", "is_solved", "get_artifact", "get_artifact_stand"]],
		"weights": [energy, ["get_crate_count", "get_crate_interactable", "get_crate_stand", "get_slots", "get_press_order", "is_solved", "get_artifact", "get_artifact_stand"]],
		"cliff": [summit, ["get_shortcut_lever", "get_shortcut_stand", "is_shortcut_open", "is_solved", "get_artifact", "get_artifact_stand"]],
		"terrain": [terrain, ["get_route_points"]],
		"boss": [boss, ["get_attack_state", "get_attack_kind", "get_attack_timing", "get_telegraph", "get_boss", "get_mode_name", "get_arena", "is_won", "get_beacon_console", "is_beacon_lit"]],
		"camera": [camera, ["get_yaw", "is_mouse_captured", "is_paused"]],
		"interactor": [interactor, ["get_target", "get_prompt"]],
	}
	for key in needs:
		var node: Object = needs[key][0]
		for method: String in needs[key][1]:
			if not node.has_method(method):
				await _fail("dependency %s lacks method %s()" % [key, method])
	if not bool(boss.get("lighthouse_variant")):
		await _fail("boss is not the lighthouse variant")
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


## Terrain route that must exist (an authored island must carry every named route the bot walks).
func _require_route(route: StringName) -> void:
	if terrain.get_route_points(route).is_empty():
		await _fail("terrain has no route '%s'" % route)


func _from_spawn_to(route: StringName, module: Node3D) -> void:
	await _require_route(route)
	await _spawn_to(route, module)


# ======================================================================================================================
# Kebun Cermin: five mirrors, each E press turns one 45 degrees; the module reports the minimal remaining press order
# ======================================================================================================================

func _stage_mirror_garden() -> void:
	_stage = "mirror_garden"
	if session.is_collected(&"forest_artifact"):
		return
	await _from_spawn_to(L_ROUTE_SYMBOL, symbol)
	if _restart:
		return
	await _shot("01-mirror-garden")
	# The rules sign (local x -5..-1, z 4.5) and the name sign (x 1.1..4.1) wall the south edge: pass between them on the axis.
	await _walk_to(symbol.to_global(Vector3(0, 0, 2.5)), 0.5, false)
	if not symbol.is_solved():
		var presses := 0
		while not symbol.is_solved():
			if _restart:
				return
			var order: Array = symbol.get_press_order()
			if order.is_empty():
				await _fail("mirror garden unsolved but get_press_order() is empty; angles=%s" % [symbol.get_angles()])
			if presses > 24:
				await _fail("mirror garden not solved after %d presses; angles=%s order=%s" % [presses, symbol.get_angles(), order])
			var index: int = order[0]
			await _walk_to(symbol.get_mirror_stand(index), 0.3, false)
			var before: Array[int] = symbol.get_angles()
			var item: Node3D = symbol.get_mirror_interactable(index)
			await _interact(item, "mirror %d (angles %s, order %s)" % [index, before, order],
				func() -> bool: return symbol.get_angles() != before or symbol.is_solved())
			presses += 1
			await _wait(0.25)
		_say("mirror garden solved in %d presses, angles=%s" % [presses, symbol.get_angles()])
	await _shot("02-mirrors-solved")
	await _wait(1.4)
	await _take_module_artifact(symbol, &"forest_artifact", "03-forest-artifact", 4.0)
	if _restart:
		return
	await _leave_module(symbol)


## Seal opened: in through the module's own axis to the artifact stand, take it, back out to the approach.
func _take_module_artifact(module: Node3D, id: StringName, shot: String, via_z: float) -> void:
	await _walk_to(module.to_global(Vector3(0, 0, via_z)), 0.6, false)
	await _walk_to(module.to_global(Vector3(0, 0, 0.5)), 0.5, false)
	await _walk_to(module.get_artifact_stand(), 0.4, false)
	await _interact(module.get_artifact(), String(id), func() -> bool: return session.is_collected(id))
	_say("%s collected" % id)
	await _shot(shot)
	await _walk_to(module.to_global(Vector3(0, 0, 0.5)), 0.6, false)
	await _walk_to(module.to_global(Vector3(0, 0, via_z)), 0.6, false)


# ======================================================================================================================
# Ruang Pemberat: crates on a balance beam, each E moves a crate to the next free slot
# ======================================================================================================================

func _stage_weight_room() -> void:
	_stage = "weight_room"
	if session.is_collected(&"energy_artifact"):
		return
	await _require_route(L_ROUTE_ENERGY)
	var spawn_anchor: Vector3 = game.get_world_anchor(&"spawn")
	if _flat(player.global_position - symbol.global_position).length() < 30.0:
		await _follow_gapped(_route_world(L_ROUTE_SYMBOL, true, symbol.global_position, 14.0), 2.0, true)
	await _follow_gapped(_route_world(L_ROUTE_ENERGY, false, spawn_anchor, 0.0, energy.global_position, 14.0), 2.0, true)
	await _enter_module(energy)
	if _restart:
		return
	await _shot("04-weight-room")
	if not energy.is_solved():
		var presses := 0
		while not energy.is_solved():
			if _restart:
				return
			var order: Array = energy.get_press_order()
			if order.is_empty():
				await _fail("weight room unsolved but get_press_order() is empty; slots=%s" % [energy.get_slots()])
			if presses > 24:
				await _fail("weight room not solved after %d presses; slots=%s order=%s" % [presses, energy.get_slots(), order])
			var index: int = order[0]
			await _walk_to(energy.get_crate_stand(index), 0.3, false)
			var before: Array[int] = energy.get_slots()
			var item: Node3D = energy.get_crate_interactable(index)
			await _interact(item, "crate %d (slots %s, order %s)" % [index, before, order],
				func() -> bool: return energy.get_slots() != before or energy.is_solved())
			presses += 1
			await _wait(0.3)
		_say("weight room solved in %d presses, slots=%s torques=%s" % [presses, energy.get_slots(), energy.get_torques()])
	await _shot("05-weights-solved")
	await _wait(1.4)
	await _take_module_artifact(energy, &"energy_artifact", "06-energy-artifact", 4.0)
	if _restart:
		return
	await _leave_module(energy)


# ======================================================================================================================
# Punggung Tebing: handle (shortcut) + summit artifact, then the road to the arena
# ======================================================================================================================

func _stage_cliff_ridge() -> void:
	_stage = "cliff_ridge"
	if not (session.is_collected(&"summit_artifact") and summit.is_shortcut_open()):
		# The summit is reached by the mandatory spawn_summit ascent (it carries the real jump gaps): back to spawn first.
		await _require_route(L_ROUTE_SUMMIT)
		var start: Vector3 = game.get_world_anchor(&"spawn")
		if _flat(player.global_position - energy.global_position).length() < 30.0:
			await _follow_gapped(_route_world(L_ROUTE_ENERGY, true, energy.global_position, 14.0), 2.0, true)
		elif _flat(player.global_position - symbol.global_position).length() < 30.0:
			await _follow_gapped(_route_world(L_ROUTE_SYMBOL, true, symbol.global_position, 14.0), 2.0, true)
		# The summit ring wall (z -5) is open only where the ascent crosses it: stay on the road until 8 m from the pad centre,
		# then take the module's own axis (local z 9) instead of the generic south approach point, which sits on the wall line.
		await _follow_gapped(_route_world(L_ROUTE_SUMMIT, false, start, 0.0, summit.global_position, 8.0), 1.5, true)
		await _walk_to(summit.to_global(Vector3(0, 0, 9.0)), 0.8, false)
		if _restart:
			return
		await _shot("07-cliff-ridge")
		if not summit.is_shortcut_open():
			await _walk_to(summit.get_shortcut_stand(), 0.4, false)
			await _interact(summit.get_shortcut_lever(), "cliff shortcut handle", func() -> bool: return summit.is_shortcut_open())
			await _wait(1.8)
		if _restart:
			return
		_stage = "cliff_artifact"
		if not session.is_collected(&"summit_artifact"):
			await _walk_to(summit.get_shortcut_stand(), 0.5, false)
			await _walk_to(summit.get_artifact_stand(), 0.4, false)
			await _interact(summit.get_artifact(), "summit artifact", func() -> bool: return session.is_collected(&"summit_artifact"))
		_say("summit_artifact collected; shortcut open=%s" % summit.is_shortcut_open())
		await _shot("09-summit-artifact")


func _stage_lighthouse_boss() -> void:
	_stage = "boss_approach"
	await _require_route(L_ROUTE_BOSS)
	var s_origin: Vector3 = summit.global_position
	var b_origin: Vector3 = boss.global_position
	var lane: Array[Vector3] = []
	for p in _route_world(L_ROUTE_BOSS, false, s_origin, L_SUMMIT_FOOTPRINT):
		if p.z - b_origin.z < 14.5:
			continue
		lane.append(p)
	# Leave the summit pad by the handle stand (local (3,0,1.9)): a straight line from the artifact to the east exit would
	# clip the handle post at (3,0,0.5), and the entry axis carries a sign at (0,0,3.9).
	await _walk_to(summit.get_shortcut_stand(), 0.5, false)
	await _follow_gapped(lane, 2.0, true)
	await _walk_to(boss.to_global(Vector3(2.0, 0, 13.0)), 1.0, true)
	if _restart:
		return
	await _shot("11-arena-entrance")
	await _boss_arena()


## After the gate opened: the lantern altar (E), then round it to the dock. The dock only completes once the beacon is lit.
func _stage_beacon() -> void:
	_stage = "beacon"
	var altar: Node3D = boss.get_beacon_console()
	if altar == null:
		await _fail("lighthouse boss has no beacon console")
	if boss.is_beacon_lit():
		await _fail("beacon already lit before the player used the lantern altar")
	if _completed:
		await _fail("dock completed before the lantern altar was lit")
	await _walk_to(boss.to_global(Vector3(0, 0, -6.5)), 1.0, false)
	await _walk_to(boss.to_global(Vector3(0, 0, -8.6)), 0.4, false)
	await _interact(altar, "lantern altar (beacon)", func() -> bool: return boss.is_beacon_lit())
	if not bool(session.puzzle_progress.get(&"lighthouse_beacon_lit", false)):
		await _fail("beacon lit but puzzle_progress[lighthouse_beacon_lit] is not set")
	_say("beacon lit: %s" % boss.get_status())
	await _shot("12b-beacon-lit")
	# The altar body is solid (r=1.0 at local z -10.5): pass it on the side before the dock.
	await _walk_to(boss.to_global(Vector3(2.6, 0, -10.5)), 0.6, false)
	await _walk_to(boss.to_global(Vector3(0, 0, -14.0)), 1.0, false)


func _check_lighthouse_ending() -> String:
	if not bool(session.puzzle_progress.get(&"island_completed", false)):
		return "boss.completed fired but puzzle_progress[island_completed] is not set"
	if not bool(session.puzzle_progress.get(&"lighthouse_beacon_lit", false)):
		return "boss.completed fired but puzzle_progress[lighthouse_beacon_lit] is not set"
	var constants: Dictionary = presentation.get_script().get_script_constant_map()
	var title: Label = presentation.get("_end_title")
	if title == null or not constants.has("OUTRO_TITLE_3") or title.text != String(constants["OUTRO_TITLE_3"]):
		return "completion screen title is '%s', expected the Pulau 3 outro title" % [title.text if title != null else "<none>"]
	var voyage: Button = presentation.get("_voyage_button")
	if voyage == null or not voyage.is_visible_in_tree() or voyage.text != "Kembali ke Peta Pelayaran":
		return "Pulau 3 ending must let the player return to the voyage map"
	if get_tree().get_nodes_in_group(&"player").is_empty():
		return "player left the player group at the ending"
	return ""
