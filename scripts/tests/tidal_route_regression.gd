extends "res://scripts/tests/island_completion_regression.gd"
## Pulau 2 real-terrain route acceptance for the fixed layout and procedural seeds 42 and 777.
##   1. Terrain report valid, every pad/route sample has collision under it (no missing floor), and a player-sized capsule
##      swept along every route centreline hits no layer-1 solid (no blocked path). Samples inside the symbol/energy trial
##      modules and the boss arena are skipped: those routes end at an anchor that is intentionally filled with props.
##   2. A real enemy_projectile fired by the real Penembak (muzzle, radius, speed from its config) at torso height at a player
##      standing behind each authored cover piece must stop on that cover and not hurt the player; the same shot at a player
##      in the open must hurt (otherwise the cover check would be vacuous).
##   3. Walking up to each pack with the real enemy AI: that pack engages and no pack further along the route (later in
##      enc_pads) leaves idle. A pack behind the player waking up is printed as a NOTE (it is not "pulling the next pack").
## Fixture: Pulau 2 from an in-memory pending_save; the base class points the save at scratch and verifies the real save bytes.
## Run: C:/Godot/godot.exe --headless --fixed-fps 60 --path . --script res://scripts/tests/tidal_route_regression.gd -- --qa-no-save

const SPECS: Array = [[20261201, false, "fixed"], [42, true, "seed 42"], [777, true, "seed 777"]]
const MODULE_SKIP := 11.0
const SAMPLE_STEP := 1.0
const FLOOR_TOLERANCE := 0.35
const TORSO := 1.0
const SHOT_SECONDS := 1.5
const COVER_BEHIND := 2.5
const OPEN_DISTANCE := 7.0
const ENGAGE_FRAMES := 40
const APPROACH := 6.0
const NEAR_COVER := 22.0

var game: Node
var terrain: Node3D


func _main() -> void:
	_suite = "tidal-route"
	guard_user_save()
	for spec: Array in SPECS:
		_suite = "tidal-route/%s" % spec[2]
		print("== %s" % _suite)
		await _load(spec)
		_test_terrain()
		_test_routes()
		await _test_cover()
		await _test_packs()
		await end_game(game)
		await frames(6)
	await shutdown_cleanly()
	_suite = "save-guard"
	restore_user_save()
	check(_checks >= 80, "regression ran to completion: %d checks" % _checks)
	print("tidal_route_regression: %d checks, %d failed" % [_checks, _failed.size()])
	for line in _failed:
		print("  FAIL " + line)
	quit(0 if _failed.is_empty() else 1)


func _load(spec: Array) -> void:
	var state := {
		"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 77))),
		"collected": {}, "killed": [], "puzzle_progress": {},
	}
	var prior := state.duplicate()
	prior["puzzle_progress"] = {"gatekeeper_defeated": true, "gatekeeper_gate_open": true, "island_completed": true}
	var saved := {"version": SAVE.VERSION, "island_seed": spec[0], "procedural": spec[1], "elapsed_seconds": 1.0, "active_island": 2,
		"completed_island_sessions": {"1": prior}, "session": state, "player": {"hp": 100, "stamina": 50.0, "potions": 2}}
	game = load_game(saved)
	await frames(10)
	quiet_enemies()
	terrain = game.terrain
	game.player.set_physics_process(false)
	check(game.island_index == 2 and int(game.island_seed) == int(spec[0]) and bool(game.procedural) == bool(spec[1]),
		"fixture is Pulau 2 with the requested seed/mode")


# ============================================================================================================ terrain

func _test_terrain() -> void:
	check(bool(terrain.last_report["ok"]), "layout reports valid: %s" % [terrain.last_report["errors"]])
	var probe: Dictionary = terrain.probe_collision()
	check(int(probe["missed"]) == 0, "every pad/route sample has collision under it (%d of %d missed)" % [probe["missed"], probe["checked"]])


func _in_trial_module(p: Vector2) -> bool:
	for key: StringName in [&"symbol", &"energy", &"boss"]:
		var a: Vector3 = terrain.layout["anchors"][key]
		if absf(p.x - a.x) <= MODULE_SKIP and absf(p.y - a.z) <= MODULE_SKIP:
			return true
	return false


func _test_routes() -> void:
	var space: PhysicsDirectSpaceState3D = terrain.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var blocked: Array[String] = []
	var gaps: Array[String] = []
	var samples := 0
	for route: StringName in terrain.route_names():
		var pts: PackedVector3Array = terrain.get_route_points(route)
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var steps := maxi(1, int(a.distance_to(b) / SAMPLE_STEP))
			for k in steps + 1:
				var q := a.lerp(b, float(k) / steps)
				if _in_trial_module(q):
					continue
				samples += 1
				var ground: float = terrain.height_at(q.x, q.y)
				var from: Vector3 = terrain.to_global(Vector3(q.x, ground + 40.0, q.y))
				var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -80.0, 0), 1)
				var hit := space.intersect_ray(ray)
				if hit.is_empty() or absf(terrain.to_local(hit["position"]).y - ground) > FLOOR_TOLERANCE:
					gaps.append("%s (%.1f,%.1f)" % [route, q.x, q.y])
				query.transform = Transform3D(Basis.IDENTITY, terrain.to_global(Vector3(q.x, ground + 1.0, q.y)))
				if not space.intersect_shape(query, 1).is_empty():
					blocked.append("%s (%.1f,%.1f)" % [route, q.x, q.y])
	check(samples > 150, "routes were actually sampled (%d)" % samples)
	check(gaps.is_empty(), "no gap in the floor along any route: %s" % [gaps.slice(0, 6)])
	check(blocked.is_empty(), "no solid blocks a player capsule on any route: %s" % [blocked.slice(0, 6)])


# ============================================================================================================ cover

func _pack_of(enemy: Node) -> StringName:
	for entry: Dictionary in terrain.layout["encounters"]:
		if entry["id"] == enemy.enemy_id:
			return entry["pad"]
	return &""


func _enemies() -> Array:
	return game.get_node("Enemies").get_children()


func _projectile_from(shooter: Node) -> Node:
	for node in get_nodes_in_group(&"enemy_projectiles"):
		if node.get("shooter") == shooter:
			return node
	return null


## Fires one real bolt from `shooter` at `target` (torso height). Returns {fired, hurt, stop} - stop is where the bolt ended.
func _shoot(shooter: Node, target: Vector3) -> Dictionary:
	var player: Node = game.player
	player.global_position = target
	player.velocity = Vector3.ZERO
	await frames(2)
	var hp: int = player.get_health().current_health
	var muzzle: Vector3 = shooter.call("_muzzle_position")
	shooter.set("_aim_dir", (target + Vector3.UP * TORSO - muzzle).normalized())
	shooter.set("_fired", false)
	shooter.call("_fire_projectile")
	var bolt := _projectile_from(shooter)
	var result := {"fired": bolt != null, "hurt": false, "stop": muzzle}
	if bolt == null:
		return result
	var ticks := int(SHOT_SECONDS * Engine.physics_ticks_per_second)
	for i in ticks:
		if not is_instance_valid(bolt) or bolt.is_queued_for_deletion():
			break
		result["stop"] = bolt.global_position
		await physics_frame
	result["hurt"] = player.get_health().current_health < hp
	player.get_health().current_health = hp
	return result


func _test_cover() -> void:
	var covers: Array[Dictionary] = []
	for o: Dictionary in terrain.get_obstacles():
		if bool(o.get("cover", false)) and o["kind"] == &"ruin":
			covers.append(o)
	check(covers.size() >= 2, "authored cover pieces exist (%d)" % covers.size())
	var tested := 0
	for shooter in _enemies():
		if shooter.archetype != "ranged":
			continue
		var origin: Vector3 = shooter.global_position
		var muzzle: Vector3 = shooter.call("_muzzle_position")
		var open_dir := Vector3(0, 0, 1)
		var open_target: Vector3 = origin + open_dir * OPEN_DISTANCE
		open_target.y = terrain.height_at(open_target.x, open_target.z) + 0.1
		var open_shot: Dictionary = await _shoot(shooter, open_target)
		check(open_shot["fired"] and open_shot["hurt"], "control: the same bolt hurts a player in the open (%s)" % shooter.enemy_id)
		for o in covers:
			var p: Vector2 = o["pos"]
			if Vector2(origin.x, origin.z).distance_to(p) > NEAR_COVER:
				continue
			var away := (Vector2(p.x, p.y) - Vector2(origin.x, origin.z)).normalized()
			var behind := Vector2(p.x, p.y) + away * COVER_BEHIND
			var spot := Vector3(behind.x, terrain.height_at(behind.x, behind.y) + 0.1, behind.y)
			var clear_before := _has_clear_line(muzzle, spot + Vector3.UP * TORSO)
			check(not clear_before, "%s at (%.1f,%.1f) really interrupts the torso-height line from the archer" % [o["piece"], p.x, p.y])
			var shot: Dictionary = await _shoot(shooter, spot)
			tested += 1
			var stop: Vector3 = shot["stop"]
			check(shot["fired"], "archer fires toward the cover (%s)" % o["piece"])
			check(not shot["hurt"], "bolt does not reach a player behind %s at (%.1f,%.1f)" % [o["piece"], p.x, p.y])
			check(_on_any_cover(covers, stop), "bolt stopped on authored cover (ended %.1f,%.1f,%.1f)" % [stop.x, stop.y, stop.z])
	check(tested >= 1, "at least one authored cover shot was exercised (%d)" % tested)


## True when `point` lies within a cover piece's collision radius (+ bolt slack) and above the ground (a torso-height hit).
func _on_any_cover(covers: Array[Dictionary], point: Vector3) -> bool:
	for o in covers:
		var p: Vector2 = o["pos"]
		if Vector2(point.x, point.z).distance_to(p) <= float(o["r"]) + 0.5 and point.y >= terrain.height_at(p.x, p.y) + 0.5:
			return true
	return false


func _has_clear_line(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	return terrain.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# ============================================================================================================ packs

func _test_packs() -> void:
	var packs: Array = terrain.layout["enc_pads"]
	for index in packs.size():
		var pad: StringName = packs[index]
		for e in _enemies():
			e.set_physics_process(false)
			e.reset_encounter()
		for e in get_nodes_in_group(&"enemy_projectiles"):
			e.queue_free()
		await frames(2)
		var c: Vector3 = terrain.layout["anchors"][pad]
		game.player.global_position = c + Vector3(0, 0.1, APPROACH)
		game.player.velocity = Vector3.ZERO
		for e in _enemies():
			e.set_physics_process(true)
		await frames(ENGAGE_FRAMES)
		var engaged := false
		var pulled: Array[String] = []
		for e in _enemies():
			var idle: bool = e.get_state_name() == &"idle"
			var owner := _pack_of(e)
			if owner == pad:
				engaged = engaged or not idle
			elif not idle and packs.find(owner) > index:
				pulled.append("%s(%s)" % [e.enemy_id, owner])
			elif not idle:
				print("NOTE [%s] approaching %s also woke %s behind the player (%.1f m)" % [_suite, pad, e.enemy_id,
					Vector2(game.player.global_position.x - e.global_position.x, game.player.global_position.z - e.global_position.z).length()])
		check(engaged, "pack %s detects a player walking up to it" % pad)
		check(pulled.is_empty(), "approaching pack %s does not pull another pack: %s" % [pad, pulled])
	for e in _enemies():
		e.set_physics_process(false)
