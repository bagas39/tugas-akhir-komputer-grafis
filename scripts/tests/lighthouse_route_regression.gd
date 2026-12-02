extends "res://scripts/tests/island_completion_regression.gd"
## Pulau 3 (Tanjung Mercusuar) real-terrain route acceptance for the fixed layout and procedural seeds 42 and 777.
##   1. Terrain report valid and every pad/route sample has collision under it.
##   2. Determinism: authored anchors, mandatory routes, jump gaps and the optional supply (stable id/position) are identical
##      in fixed/42/777 and across a reload of the same seed; encounters keep their ids and only wander inside their pads.
##   3. A player-sized capsule swept along every route (mandatory and optional) hits no layer-1 solid; trial modules, the boss
##      arena footprint and the gap spans are skipped (intentionally prop-filled / intentionally open).
##   4. Reflector (symbol) and weights (energy) pads and the summit pad are flat, collidable, prop-free and reachable by route.
##   5. The summit approach is physically walkable: a kinematic walker with the player's speed, gravity and jump impulse walks
##      spawn -> summit through every real gap (it must jump: the pit is open) and back down; the same for summit <-> arena.
##   6. Real Penembak bolts stop on authored cover; the same shot in the open hurts (control).
##   7. The optional supply is off the mandatory routes; no encounter camps on a puzzle pad.
## Run: C:/Godot/godot.exe --headless --fixed-fps 60 --path . --script res://scripts/tests/lighthouse_route_regression.gd -- --qa-no-save

const SPECS: Array = [[20261201, false, "fixed"], [42, true, "seed 42"], [777, true, "seed 777"], [42, true, "seed 42 reload"]]
const MANDATORY: Array[StringName] = [&"spawn_summit", &"summit_boss"]
const PUZZLE_ANCHORS: Array[StringName] = [&"symbol", &"energy"]
const MODULE_ANCHORS: Array[StringName] = [&"symbol", &"energy", &"summit"]
const MODULE_SKIP := 5.2
const SAMPLE_STEP := 1.0
const FLOOR_TOLERANCE := 0.35
const PAD_HALF := 11.5
const PAD_SAMPLE := 2.5
const SUPPLY_OFF_ROUTE := 6.0
const CAMP_CLEARANCE := 12.0
const GAP_MAX_WIDTH := 3.7
const PAD_FLAT := 11.0
const JUMP_TRIGGER := 0.9
const WALK_SPEED := 6.0
const WALK_MAX_SECONDS := 90.0
const GROUND_OFFSET := 0.3
const TORSO := 1.0
const SHOT_SECONDS := 2.0
const COVER_BEHIND := 2.5
const NEAR_COVER := 22.0
const OPEN_DISTANCE := 7.0

var game: Node
var terrain: Node3D
var _snapshots: Dictionary = {}


func _main() -> void:
	_suite = "lighthouse-route"
	guard_user_save()
	for spec: Array in SPECS:
		_suite = "lighthouse-route/%s" % spec[2]
		print("== %s" % _suite)
		await _load(spec)
		_test_terrain()
		_snapshots[spec[2]] = _snapshot()
		_test_pads()
		_test_supply_and_camping()
		if spec[2] != "seed 42 reload":
			await _test_sealed_topology()
			await _test_walks()
			await _test_shortcut()
			await _test_cover()
		else:
			await _test_summit_gate()
		_test_routes()
		await end_game(game)
		await frames(6)
	_suite = "lighthouse-route/restore"
	print("== %s" % _suite)
	await _load([20261201, false, "restore", {"summit_artifact": String(_artifact_kind)}])
	await _test_summit_restore()
	await end_game(game)
	await frames(6)
	_suite = "determinism"
	_test_determinism()
	await shutdown_cleanly()
	_suite = "save-guard"
	restore_user_save()
	check(_checks >= 120, "regression ran to completion: %d checks" % _checks)
	print("lighthouse_route_regression: %d checks, %d failed" % [_checks, _failed.size()])
	for line in _failed:
		print("  FAIL " + line)
	quit(0 if _failed.is_empty() else 1)


func _load(spec: Array) -> void:
	var claimed: Dictionary = spec[3] if spec.size() > 3 else {}
	var spawn: Vector3 = Vector3(0, 0.1, 77)
	var state := {
		"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D(Basis.IDENTITY, spawn)),
		"collected": claimed, "killed": [], "puzzle_progress": {},
	}
	var done := {"gatekeeper_defeated": true, "gatekeeper_gate_open": true, "island_completed": true}
	var prior := state.duplicate()
	prior["puzzle_progress"] = done
	var saved := {"version": SAVE.VERSION, "island_seed": spec[0], "procedural": spec[1], "elapsed_seconds": 1.0, "active_island": 3,
		"completed_island_sessions": {"1": prior, "2": prior.duplicate(true)}, "session": state,
		"player": {"hp": 100, "stamina": 50.0, "potions": 2}}
	game = load_game(saved)
	await frames(10)
	quiet_enemies()
	terrain = game.terrain
	game.player.set_physics_process(false)
	check(game.island_index == 3 and int(game.island_seed) == int(spec[0]) and bool(game.procedural) == bool(spec[1]),
		"fixture is Pulau 3 with the requested seed/mode")


# ============================================================================================================ helpers

func _anchor(key: StringName) -> Vector3:
	return terrain.layout["anchors"][key]


func _gaps() -> Array:
	return terrain.layout["gaps"]


func _in_module(p: Vector2) -> bool:
	for key in MODULE_ANCHORS:
		var a := _anchor(key)
		if absf(p.x - a.x) <= MODULE_SKIP and absf(p.y - a.z) <= MODULE_SKIP:
			return true
	var arena: Rect2 = terrain.layout["footprints"][&"boss"]
	return arena.has_point(p)


func _in_gap(p: Vector2) -> bool:
	for g: Dictionary in _gaps():
		var a: Vector3 = g["start"]
		var b: Vector3 = g["end"]
		if _seg_dist(p, Vector2(a.x, a.z), Vector2(b.x, b.z)) < 0.45:
			return true
	return false


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))


## Route centreline resampled every `step` metres, terrain-local XZ.
func _route_samples(route: StringName, step: float = SAMPLE_STEP) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var pts: PackedVector3Array = terrain.get_route_points(route)
	for i in range(pts.size() - 1):
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var steps := maxi(1, int(a.distance_to(b) / step))
		for k in steps:
			out.append(a.lerp(b, float(k) / steps))
	if pts.size() > 0:
		out.append(Vector2(pts[pts.size() - 1].x, pts[pts.size() - 1].z))
	return out


func _floor_hit(q: Vector2) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = terrain.get_world_3d().direct_space_state
	var ground: float = terrain.height_at(q.x, q.y)
	var from: Vector3 = terrain.to_global(Vector3(q.x, ground + 40.0, q.y))
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -80.0, 0), 1))

## Bare terrain surface under q: puzzle/trial apparatus standing on a pad is skipped, only the ground body counts.
func _ground_hit(q: Vector2) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = terrain.get_world_3d().direct_space_state
	var from: Vector3 = terrain.to_global(Vector3(q.x, terrain.height_at(q.x, q.y) + 40.0, q.y))
	var params := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -80.0, 0), 1)
	var hit := space.intersect_ray(params)
	while not hit.is_empty() and (hit["collider"] as Node).name != &"Terrain":
		params.exclude = params.exclude + [(hit["collider"] as CollisionObject3D).get_rid()]
		hit = space.intersect_ray(params)
	return hit


func _snapshot() -> Dictionary:
	var routes := {}
	for r: StringName in terrain.route_names():
		routes[r] = terrain.get_route_points(r)
	var enc := {}
	for e: Dictionary in terrain.layout["encounters"]:
		enc[e["id"]] = e["position"]
	var gaps: Array = []
	for g: Dictionary in _gaps():
		gaps.append([g["id"], g["start"], g["end"], g["width"], g["depth"]])
	var potions: Array = []
	for p: Dictionary in terrain.layout["potions"]:
		potions.append([p["id"], p["position"]])
	return {"anchors": terrain.layout["anchors"].duplicate(), "routes": routes, "enc": enc, "gaps": gaps, "potions": potions}


# ============================================================================================================ terrain

func _test_terrain() -> void:
	check(bool(terrain.last_report["ok"]), "layout reports valid: %s" % [terrain.last_report["errors"]])
	var probe: Dictionary = terrain.probe_collision()
	check(int(probe["missed"]) == 0, "every pad/route sample has collision under it (%d of %d missed)" % [probe["missed"], probe["checked"]])
	for key: StringName in [&"spawn", &"camp", &"symbol", &"energy", &"summit", &"boss", &"beacon", &"dock_start", &"dock_end",
			&"symbol_checkpoint", &"energy_checkpoint", &"foothill_checkpoint", &"summit_checkpoint", &"boss_checkpoint", &"shortcut_gate"]:
		check(terrain.layout["anchors"].has(key), "anchor %s exists" % key)
	for key: StringName in MANDATORY:
		check(terrain.route_names().has(key), "mandatory route %s exists" % key)
	check(_gaps().size() >= 1, "summit approach has at least one real gap (%d)" % _gaps().size())


func _test_determinism() -> void:
	var base: Dictionary = _snapshots["fixed"]
	for name: String in ["seed 42", "seed 777", "seed 42 reload"]:
		var s: Dictionary = _snapshots[name]
		check(_stable(s["anchors"]) == _stable(base["anchors"]), "%s: authored anchors identical to the fixed layout (optional cache excluded)" % name)
		check(_stable(s["routes"]) == _stable(base["routes"]), "%s: every mandatory/pad route point identical to the fixed layout" % name)
		check(s["gaps"] == base["gaps"], "%s: jump gaps identical to the fixed layout" % name)
		check(_ids(s["potions"]) == _ids(base["potions"]), "%s: optional supply ids stable (position may vary per seed)" % name)
	check(_snapshots["seed 42"]["potions"] == _snapshots["seed 42 reload"]["potions"], "same seed reproduces the supply position exactly")
	check(_snapshots["seed 42"]["anchors"] == _snapshots["seed 42 reload"]["anchors"] and _snapshots["seed 42"]["routes"] == _snapshots["seed 42 reload"]["routes"],
		"same seed reproduces every anchor and route exactly")
	check(_snapshots["seed 42"]["enc"] == _snapshots["seed 42 reload"]["enc"], "same seed reproduces encounter positions exactly")


## Everything except the explicitly optional supply (its anchor and spur may vary with the seed).
func _stable(d: Dictionary) -> Dictionary:
	var out := d.duplicate()
	out.erase(&"lighthouse_cache")
	out.erase(&"cache_spur")
	return out


func _ids(list: Array) -> Array:
	var out: Array = []
	for p in list:
		out.append(p[0])
	return out


# ============================================================================================================ routes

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
	var gate := Vector2(_anchor(&"shortcut_gate").x, _anchor(&"shortcut_gate").z)
	for route: StringName in terrain.route_names():
		for q in _route_samples(route):
			if _in_module(q) or _in_gap(q) or q.distance_to(gate) < 2.5:
				continue
			samples += 1
			var ground: float = terrain.height_at(q.x, q.y)
			var hit := _floor_hit(q)
			if hit.is_empty() or absf(terrain.to_local(hit["position"]).y - ground) > FLOOR_TOLERANCE:
				gaps.append("%s (%.1f,%.1f)" % [route, q.x, q.y])
			query.transform = Transform3D(Basis.IDENTITY, terrain.to_global(Vector3(q.x, ground + 1.3, q.y)))
			if not space.intersect_shape(query, 1).is_empty():
				blocked.append("%s (%.1f,%.1f)" % [route, q.x, q.y])
	check(samples > 200, "routes were actually sampled (%d)" % samples)
	check(gaps.is_empty(), "no unintended gap in the floor along any route: %s" % [gaps.slice(0, 6)])
	check(blocked.is_empty(), "no solid blocks a player capsule on any route: %s" % [blocked.slice(0, 6)])
	for g: Dictionary in _gaps():
		var a: Vector3 = g["start"]
		var b: Vector3 = g["end"]
		var width := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		check(width >= 1.5 and width <= GAP_MAX_WIDTH, "%s is a real but short gap (%.2f m)" % [g["id"], width])
		check(not _floor_hit(Vector2(a.x, a.z)).is_empty() and not _floor_hit(Vector2(b.x, b.z)).is_empty(),
			"%s has floor on both takeoff and landing edges" % g["id"])
		var mid := Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), 0.5)
		var pit: Dictionary = _floor_hit(mid)
		var mid_y := -INF if pit.is_empty() else float(terrain.to_local(pit["position"]).y)
		check(mid_y <= minf(a.y, b.y) - 0.5, "%s: the span is open (floor %.2f vs edge %.2f)" % [g["id"], mid_y, minf(a.y, b.y)])
	for key: StringName in [&"spawn_symbol", &"spawn_energy"]:
		var pts: PackedVector3Array = terrain.get_route_points(key)
		check(pts.size() > 3, "route %s has points" % key)


# ============================================================================================================ pads

func _test_pads() -> void:
	var targets: Dictionary = {&"symbol": _anchor(&"symbol").y, &"energy": _anchor(&"energy").y, &"summit": _anchor(&"summit").y}
	for key: StringName in targets:
		var c := _anchor(key)
		var bad: Array[String] = []
		var n := 0
		var x := -PAD_FLAT
		while x <= PAD_FLAT:
			var z := -PAD_FLAT
			while z <= PAD_FLAT:
				n += 1
				var hy: float = terrain.height_at(c.x + x, c.z + z)
				var hit := _ground_hit(Vector2(c.x + x, c.z + z))
				if absf(hy - float(targets[key])) > 0.05 or hit.is_empty() or absf(terrain.to_local(hit["position"]).y - hy) > FLOOR_TOLERANCE:
					bad.append("(%.1f,%.1f)" % [x, z])
				z += PAD_SAMPLE
			x += PAD_SAMPLE
		check(n > 30 and bad.is_empty(), "%s pad is flat at y=%.1f with collision under all %d samples: %s" % [key, targets[key], n, bad.slice(0, 5)])
	for key: StringName in PUZZLE_ANCHORS:
		var c := _anchor(key)
		var props: Array[String] = []
		for o: Dictionary in terrain.get_obstacles():
			var p: Vector2 = o["pos"]
			if absf(p.x - c.x) <= PAD_HALF and absf(p.y - c.z) <= PAD_HALF:
				props.append("%s@(%.1f,%.1f)" % [o.get("piece", o["kind"]), p.x, p.y])
		check(props.is_empty(), "%s pad footprint has no terrain props: %s" % [key, props.slice(0, 4)])
	var links := {&"symbol": &"spawn_symbol", &"energy": &"spawn_energy"}
	for key: StringName in links:
		var pts: PackedVector3Array = terrain.get_route_points(links[key])
		var end := Vector2(pts[pts.size() - 1].x, pts[pts.size() - 1].z)
		var c := _anchor(key)
		check(end.distance_to(Vector2(c.x, c.z)) <= PAD_HALF, "route %s ends on the %s pad" % [links[key], key])
	var summit_pts: PackedVector3Array = terrain.get_route_points(&"spawn_summit")
	var s_end := summit_pts[summit_pts.size() - 1]
	check(Vector2(s_end.x, s_end.z).distance_to(Vector2(_anchor(&"summit").x, _anchor(&"summit").z)) <= PAD_HALF, "spawn_summit ends on the summit pad")
	var boss_pts: PackedVector3Array = terrain.get_route_points(&"summit_boss")
	check(Vector2(boss_pts[0].x, boss_pts[0].z).distance_to(Vector2(_anchor(&"summit").x, _anchor(&"summit").z)) <= PAD_HALF, "summit_boss starts on the summit pad")
	var b_end := boss_pts[boss_pts.size() - 1]
	var arena: Rect2 = terrain.layout["footprints"][&"boss"]
	check(arena.grow(1.0).has_point(Vector2(b_end.x, b_end.z)), "summit_boss reaches the arena footprint")


# ============================================================================================================ supply

func _test_supply_and_camping() -> void:
	var potions: Array = terrain.layout["potions"]
	check(potions.size() == 1 and potions[0]["id"] == &"lighthouse_cache", "one optional supply with the stable id lighthouse_cache")
	for p: Dictionary in potions:
		var pos: Vector3 = p["position"]
		var q := Vector2(pos.x, pos.z)
		var hit := _floor_hit(q)
		check(not hit.is_empty() and absf(terrain.to_local(hit["position"]).y - pos.y) <= 0.6, "supply %s stands on collision" % p["id"])
		var nearest := 1.0e9
		for route: StringName in MANDATORY:
			for s in _route_samples(route, 2.0):
				nearest = minf(nearest, s.distance_to(q))
		check(nearest >= SUPPLY_OFF_ROUTE, "supply %s is optional: %.1f m off the mandatory routes" % [p["id"], nearest])
	check(terrain.route_names().has(&"cache_spur"), "optional cache_spur route exists")
	for e: Dictionary in terrain.layout["encounters"]:
		var pos: Vector3 = e["position"]
		for key in PUZZLE_ANCHORS:
			var c := _anchor(key)
			check(Vector2(pos.x, pos.z).distance_to(Vector2(c.x, c.z)) >= CAMP_CLEARANCE, "encounter %s does not camp the %s pad" % [e["id"], key])


# ============================================================================================================ walk

## Real physics walk: a CharacterBody3D with the player's capsule, speed, gravity and jump impulse follows the route
## centreline and jumps at the takeoff edge of every gap it meets. Leading/trailing module or arena samples are trimmed.
func _walk(route: StringName, reverse: bool) -> Dictionary:
	var pts := _route_samples(route, 1.0)
	if reverse:
		pts.reverse()
	while pts.size() > 1 and _in_module(pts[0]):
		pts.remove_at(0)
	while pts.size() > 1 and _in_module(pts[pts.size() - 1]):
		pts.remove_at(pts.size() - 1)
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	terrain.add_child(body)
	var start := pts[0]
	body.position = Vector3(start.x, terrain.height_at(start.x, start.y) + GROUND_OFFSET, start.y)
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var jump_v: float = float(game.player.jump_velocity)
	var edges: Array[Vector2] = []
	for g: Dictionary in _gaps():
		edges.append(Vector2((g["start"] as Vector3).x, (g["start"] as Vector3).z))
		edges.append(Vector2((g["end"] as Vector3).x, (g["end"] as Vector3).z))
	var index := 1
	var jumps := 0
	var result := {"ok": false, "jumps": 0, "why": "time budget"}
	var dt := 1.0 / Engine.physics_ticks_per_second
	var budget := int(WALK_MAX_SECONDS * Engine.physics_ticks_per_second)
	for tick in budget:
		await physics_frame
		var here := Vector2(body.position.x, body.position.z)
		while index < pts.size() and here.distance_to(pts[index]) < 0.5:
			index += 1
		if index >= pts.size():
			result = {"ok": true, "jumps": jumps, "why": ""}
			break
		var target := pts[index]
		if body.position.y < terrain.FALL_Y:
			result = {"ok": false, "jumps": jumps, "why": "fell at (%.1f,%.1f)" % [here.x, here.y]}
			break
		var dir := (target - here).normalized()
		body.velocity.x = dir.x * WALK_SPEED
		body.velocity.z = dir.y * WALK_SPEED
		body.velocity.y -= gravity * dt
		if body.is_on_floor():
			body.velocity.y = 0.0
			for edge in edges:
				if here.distance_to(edge) < JUMP_TRIGGER and target.distance_to(edge) > here.distance_to(edge) and _crosses_gap(here, target, edge):
					body.velocity.y = jump_v
					jumps += 1
					break
		body.move_and_slide()
	body.queue_free()
	return result


## True when the straight line from `here` toward `target` reaches the *other* edge of the gap that owns `edge`.
func _crosses_gap(here: Vector2, target: Vector2, edge: Vector2) -> bool:
	for g: Dictionary in _gaps():
		var a := Vector2((g["start"] as Vector3).x, (g["start"] as Vector3).z)
		var b := Vector2((g["end"] as Vector3).x, (g["end"] as Vector3).z)
		var other := b if edge.is_equal_approx(a) else (a if edge.is_equal_approx(b) else Vector2(INF, INF))
		if other.x == INF:
			continue
		if here.distance_to(other) > target.distance_to(other) + 0.2 or target.distance_to(other) < 1.5:
			return true
	return false


func _test_walks() -> void:
	var up: Dictionary = await _walk(&"spawn_summit", false)
	check(up["ok"], "walker reaches the summit pad from spawn (%s)" % up["why"])
	check(int(up["jumps"]) >= _gaps().size(), "ascent needed a real jump for every gap (%d jumps, %d gaps)" % [up["jumps"], _gaps().size()])
	var down: Dictionary = await _walk(&"spawn_summit", true)
	check(down["ok"], "walker returns from the summit to spawn (%s)" % down["why"])
	await _test_summit_gate()
	var arena: Dictionary = await _walk(&"summit_boss", false)
	check(arena["ok"], "walker reaches the arena from the summit (%s)" % arena["why"])
	var back: Dictionary = await _walk(&"summit_boss", true)
	check(back["ok"], "walker returns from the arena to the summit (%s)" % back["why"])
	for key: StringName in [&"symbol_summit", &"energy_summit"]:
		var r: Dictionary = await _walk(key, false)
		check(r["ok"], "walker follows %s pad to the hillside (%s)" % [key, r["why"]])
	var spur: Dictionary = await _walk(&"cache_spur", false)
	check(spur["ok"], "walker reaches the optional cache (%s)" % spur["why"])


# ============================================================================================================ shortcut

## Sealed gate -> the real summit lever through the Interactor -> gate collider released -> summit_shortcut reaches camp.
func _gate_cross_hit() -> Dictionary:
	var gate := _anchor(&"shortcut_gate")
	var line := _route_samples(&"summit_shortcut")
	var best := 0
	for i in line.size():
		if line[i].distance_to(Vector2(gate.x, gate.z)) < line[best].distance_to(Vector2(gate.x, gate.z)):
			best = i
	var a := line[maxi(best - 3, 0)]
	var b := line[mini(best + 3, line.size() - 1)]
	var ya: float = terrain.height_at(a.x, a.y) + 1.0
	var yb: float = terrain.height_at(b.x, b.y) + 1.0
	var from: Vector3 = terrain.to_global(Vector3(a.x, ya, a.y))
	var to: Vector3 = terrain.to_global(Vector3(b.x, yb, b.y))
	return terrain.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _test_shortcut() -> void:
	var gate := _anchor(&"shortcut_gate")
	var body := terrain.get_node_or_null(^"GerbangPintas/GerbangCollision") as StaticBody3D
	check(body != null, "the shortcut gate has a collider")
	var closed_hit := _gate_cross_hit()
	check(not terrain.is_shortcut_open() and not game.session.puzzle_progress.get(&"summit_shortcut", false), "the shortcut starts sealed")
	var near_gate: bool = not closed_hit.is_empty() and Vector2(terrain.to_local(closed_hit["position"]).x, terrain.to_local(closed_hit["position"]).z).distance_to(Vector2(gate.x, gate.z)) < 1.5
	check(near_gate, "a sealed gate physically blocks the summit_shortcut centreline")
	await _test_closed_gate_probe()
	var ridge: Node3D = game.objectives.get_cliff_ridge()
	var lever: Node3D = ridge.get_shortcut_lever()
	check(lever != null and not ridge.is_shortcut_open(), "the top lever exists and is unpulled")
	check(await use(game, lever, RING), "E at the top lever is reachable through the Interactor")
	await frames(4)
	check(ridge.is_shortcut_open() and bool(game.session.puzzle_progress.get(&"summit_shortcut", false)), "pulling the lever opens the shortcut and persists the session flag")
	check(terrain.is_shortcut_open(), "the world gate follows the session flag")
	check(_gate_cross_hit().is_empty(), "the open gate no longer blocks the summit_shortcut centreline")
	if body != null and body.get_child_count() > 0:
		check((body.get_child(0) as CollisionShape3D).disabled, "the gate collider is disabled once open")
	var down: Dictionary = await _walk(&"summit_shortcut", false)
	check(down["ok"], "walker goes from the summit to camp through the opened shortcut (%s)" % down["why"])


# ============================================================================================================ cover

func _enemies() -> Array:
	return game.get_node("Enemies").get_children()


func _projectile_from(shooter: Node) -> Node:
	for node in get_nodes_in_group(&"enemy_projectiles"):
		if node.get("shooter") == shooter:
			return node
	return null


func _has_clear_line(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	return terrain.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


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
	for i in int(SHOT_SECONDS * Engine.physics_ticks_per_second):
		if not is_instance_valid(bolt) or bolt.is_queued_for_deletion():
			break
		result["stop"] = bolt.global_position
		await physics_frame
	result["hurt"] = player.get_health().current_health < hp
	player.get_health().current_health = hp
	return result


func _on_any_cover(covers: Array[Dictionary], point: Vector3) -> bool:
	for o in covers:
		var p: Vector2 = o["pos"]
		if Vector2(point.x, point.z).distance_to(p) <= float(o["r"]) + 0.5 and point.y >= terrain.height_at(p.x, p.y) + 0.5:
			return true
	return false


func _test_cover() -> void:
	var covers: Array[Dictionary] = []
	for o: Dictionary in terrain.get_obstacles():
		if bool(o.get("cover", false)):
			covers.append(o)
	check(covers.size() >= 2, "authored cover pieces exist (%d)" % covers.size())
	var tested := 0
	var archers := 0
	for shooter in _enemies():
		if shooter.archetype != "ranged":
			continue
		archers += 1
		var origin: Vector3 = shooter.global_position
		var muzzle: Vector3 = shooter.call("_muzzle_position")
		var open_target := Vector3.ZERO
		var found := false
		for dir in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1)]:
			open_target = origin + dir * OPEN_DISTANCE
			open_target.y = terrain.height_at(open_target.x, open_target.z) + 0.1
			if _has_clear_line(muzzle, open_target + Vector3.UP * TORSO) and not _floor_hit(Vector2(open_target.x, open_target.z)).is_empty():
				found = true
				break
		if check(found, "an open firing lane exists for %s" % shooter.enemy_id):
			var open_shot: Dictionary = await _shoot(shooter, open_target)
			check(open_shot["fired"] and open_shot["hurt"], "control: the same bolt hurts a player in the open (%s)" % shooter.enemy_id)
		for o in covers:
			var p: Vector2 = o["pos"]
			if Vector2(origin.x, origin.z).distance_to(p) > NEAR_COVER:
				continue
			var away := (p - Vector2(origin.x, origin.z)).normalized()
			var behind := p + away * COVER_BEHIND
			var spot := Vector3(behind.x, terrain.height_at(behind.x, behind.y) + 0.1, behind.y)
			if _has_clear_line(muzzle, spot + Vector3.UP * TORSO):
				continue
			var shot: Dictionary = await _shoot(shooter, spot)
			tested += 1
			var stop: Vector3 = shot["stop"]
			check(shot["fired"], "archer fires toward the cover (%s)" % o["piece"])
			check(not shot["hurt"], "bolt does not reach a player behind %s at (%.1f,%.1f)" % [o["piece"], p.x, p.y])
			check(_on_any_cover(covers, stop), "bolt stopped on authored cover (ended %.1f,%.1f,%.1f)" % [stop.x, stop.y, stop.z])
	check(archers >= 1, "the island has at least one ranged enemy (%d)" % archers)
	check(tested >= 1, "at least one solid cover shot was exercised (%d)" % tested)


# ============================================================================================================ sealed topology

## Slope-limited flood fill below: real ground heights, real solids (rails, gate, props) as blockers; pits and water are lethal.
func _cell_free(c: Vector2i, query: PhysicsShapeQueryParameters3D, cache: Dictionary) -> bool:
	if cache.has(c):
		return cache[c]
	var h: float = terrain.height_at(float(c.x), float(c.y))
	var free := h > -1.0
	if free:
		query.transform = Transform3D(Basis.IDENTITY, terrain.to_global(Vector3(c.x, h + 1.3, c.y)))
		free = terrain.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
	cache[c] = free
	return free


## True when `to` can be walked to from `from` (jump-less, slope <= 45 degrees); `blocked_routes` are routes whose 4 m corridor is off limits.
func _walk_reach(from: Vector2, to: Vector2, blocked_routes: Array[StringName], bounds: Rect2) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var cache: Dictionary = {}
	var banned: Dictionary = {}
	for route in blocked_routes:
		for q in _route_samples(route, 1.0):
			if (terrain.layout["footprints"][&"summit"] as Rect2).grow(2.0).has_point(q):
				continue
			for dx in range(-8, 9):
				for dz in range(-8, 9):
					if dx * dx + dz * dz <= 64:
						banned[Vector2i(roundi(q.x) + dx, roundi(q.y) + dz)] = true
	var start := Vector2i(from.round())
	var goal := Vector2i(to.round())
	var seen := {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		if c.distance_to(goal) <= 1.5:
			return true
		var hc: float = terrain.height_at(float(c.x), float(c.y))
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var n := c + d
			if seen.has(n) or banned.has(n) or not bounds.has_point(Vector2(n)):
				continue
			var hn: float = terrain.height_at(float(n.x), float(n.y))
			if absf(hn - hc) / Vector2(d).length() > 1.0 or not _cell_free(n, query, cache):
				continue
			seen[n] = true
			stack.append(n)
	return false


func _test_sealed_topology() -> void:
	var bounds := Rect2(-72.0, -38.0, 84.0, 125.0)
	var gate := _anchor(&"shortcut_gate")
	var line := _route_samples(&"summit_shortcut", 1.0)
	var best := 0
	for i in line.size():
		if line[i].distance_to(Vector2(gate.x, gate.z)) < line[best].distance_to(Vector2(gate.x, gate.z)):
			best = i
	var summit := Vector2(_anchor(&"summit").x, _anchor(&"summit").z)
	var below := line[mini(best + 25, line.size() - 1)]
	check(not terrain.is_shortcut_open(), "topology probe runs against the sealed gate")
	var none: Array[StringName] = []
	check(not _walk_reach(summit, below, none, bounds),
		"closed gates: nothing leads from the summit pad down the shortcut corridor (no hillside walkaround)")
	check(_walk_reach(summit, line[maxi(best - 6, 0)], none, bounds), "control: the corridor above the gate is reachable from the pad")
	var spawn := Vector2(_anchor(&"spawn").x, _anchor(&"spawn").z)
	check(not _walk_reach(spawn, summit, none, bounds),
		"no jump-less walk from spawn to the summit pad, boss exit included, until the artifact is claimed")


## A real walker pushes straight at the far side of the closed gate from several lateral offsets and at the retaining walls: it must never get past.
func _probe_push(start: Vector2, goal: Vector2, seconds: float) -> Vector3:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	terrain.add_child(body)
	body.position = Vector3(start.x, terrain.height_at(start.x, start.y) + GROUND_OFFSET, start.y)
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var dt := 1.0 / Engine.physics_ticks_per_second
	for tick in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		var here := Vector2(body.position.x, body.position.z)
		var dir := (goal - here).normalized()
		body.velocity.x = dir.x * WALK_SPEED
		body.velocity.z = dir.y * WALK_SPEED
		body.velocity.y = 0.0 if body.is_on_floor() else body.velocity.y - gravity * dt
		body.move_and_slide()
		if body.position.y < terrain.FALL_Y:
			break
	var out := body.position
	body.queue_free()
	return out


func _test_closed_gate_probe() -> void:
	var gate := _anchor(&"shortcut_gate")
	var gate2 := Vector2(gate.x, gate.z)
	var line := _route_samples(&"summit_shortcut", 1.0)
	var best := 0
	for i in line.size():
		if line[i].distance_to(gate2) < line[best].distance_to(gate2):
			best = i
	var tangent := (line[best + 3] - line[best - 3]).normalized()
	var normal := Vector2(-tangent.y, tangent.x)
	var up := line[best - 5]
	var passed: Array[String] = []
	for lateral in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		for reach in [0.0, 9.0, -9.0]:
			var goal := gate2 + tangent * 8.0 + normal * (float(lateral) + float(reach))
			var end := await _probe_push(up + normal * float(lateral), goal, 5.0)
			var spot := Vector2(end.x, end.z)
			if end.y > terrain.FALL_Y and (spot - gate2).dot(tangent) > 0.8 and not (terrain.layout["footprints"][&"summit"] as Rect2).grow(2.0).has_point(spot):
				passed.append("lateral %.1f reach %.0f ended %.1f,%.1f" % [lateral, reach, end.x, end.z])
	check(passed.is_empty(), "a walker pushing at the sealed gate (and at the walls beside it) never gets past: %s" % [passed.slice(0, 4)])


# ============================================================================================================ boss-exit gate

var _artifact_kind: StringName = &"artifact"


func _boss_sides() -> Dictionary:
	var line := _route_samples(&"summit_boss", 1.0)
	var pad: Rect2 = (terrain.layout["footprints"][&"summit"] as Rect2).grow(2.0)
	var ex := 0
	while ex < line.size() - 1 and pad.has_point(line[ex]):
		ex += 1
	return {"outside": line[mini(ex + 8, line.size() - 1)], "inside": line[maxi(ex - 6, 0)], "pad": pad}


## Pushes a real walker through the boss exit of the summit ring in both directions.
func _boss_exit_probe(expect_open: bool, label: String) -> void:
	var sides := _boss_sides()
	var pad: Rect2 = sides["pad"]
	var summit := Vector2(_anchor(&"summit").x, _anchor(&"summit").z)
	var entered := await _probe_push(sides["outside"], summit, 6.0)
	var left := await _probe_push(sides["inside"], sides["outside"], 6.0)
	check(pad.has_point(Vector2(entered.x, entered.z)) == expect_open, "%s: a walker from the boss side %s the summit pad" % [label, "enters" if expect_open else "cannot enter"])
	check(not pad.has_point(Vector2(left.x, left.z)) == expect_open, "%s: a walker from the pad %s the boss route" % [label, "reaches" if expect_open else "cannot leave by"])


func _test_summit_gate() -> void:
	check(not terrain.is_summit_gate_open() and not game.session.is_collected(&"summit_artifact"), "the boss exit starts sealed")
	await _boss_exit_probe(false, "sealed")
	var artifact: Node3D = game.objectives.get_cliff_ridge().get_artifact()
	check(artifact != null, "the summit artifact exists")
	_artifact_kind = StringName(artifact.get("kind"))
	check(await use(game, artifact, RING), "E at the summit artifact is reachable through the Interactor")
	await frames(4)
	check(game.session.is_collected(&"summit_artifact") and terrain.is_summit_gate_open(), "claiming the artifact opens the boss exit gate")
	var shapes := terrain.get_node("GerbangPuncak/PuncakCollision").get_children()
	var enabled := 0
	for cs in shapes:
		if not (cs as CollisionShape3D).disabled:
			enabled += 1
	check(not shapes.is_empty() and enabled == 0, "every boss-exit gate collider is released (%d of %d still solid)" % [enabled, shapes.size()])
	await _boss_exit_probe(true, "open")


func _test_summit_restore() -> void:
	check(terrain.is_summit_gate_open(), "a restored save with the artifact starts with the boss exit open")
	await _boss_exit_probe(true, "restored")
