extends SceneTree
## Tanjung Mercusuar objective regression (Kebun Cermin, Ruang Pemberat, Punggung Tebing) on the real modules with a real
## session and the objects' own interactables (the same calls the Interactor makes on E); no teleports, no save files.
##   garden  exhaustive trace over all 1024 mirror states (finite, face-on absorbs, edge-on passes, pillar/wall stop, solved states
##           are exactly the lens arrivals), the visible beam pieces follow the trace, solving by get_press_order only at the last
##           press, gate + artifact, locking, rebuild from the saved flag.
##   weights every reachable crate arrangement has a solving press order (no dead end), crates never share a slot, the beam tilts
##           toward the heavier arm, board numbers match, solve/gate/artifact, rebuild.
##   ridge   one-way handle (second pull refused, flag persists, rebuild open), independent of artifact order.
##   layout  colliders inside the flat pad, stands free for a player capsule and within interact range, labels legible.
## Run: C:/Godot/godot.exe --headless --fixed-fps 60 --path . --script res://scripts/tests/lighthouse_trials_regression.gd

const TRIALS := preload("res://scripts/objectives/lighthouse_trials.gd")
const GARDEN := preload("res://scripts/objectives/lighthouse_mirror_garden.gd")
const WEIGHTS := preload("res://scripts/objectives/lighthouse_weight_room.gd")
const SESSION_SCRIPT := preload("res://scripts/world/session_progress.gd")

const ANCHORS := {&"symbol": Vector3(0, 0, 0), &"energy": Vector3(60, 0, 0), &"summit": Vector3(120, 0, 0)}
const REACH := 2.4

var _checks := 0
var _failed: Array[String] = []
var _suite := ""
var _player: Node3D
var _session: Node
var _trials: Node3D


func _initialize() -> void:
	_main.call_deferred()


func check(cond: bool, msg: String) -> bool:
	_checks += 1
	if not cond:
		_failed.append("[%s] %s" % [_suite, msg])
		printerr("FAIL [%s] %s" % [_suite, msg])
	return cond


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func _fresh(progress: Dictionary = {}) -> void:
	for child in root.get_children():
		child.free()
	_player = Node3D.new()
	_player.name = "Player"
	root.add_child(_player)
	_session = SESSION_SCRIPT.new()
	_session.name = "Session"
	root.add_child(_session)
	_session.puzzle_progress = progress.duplicate()
	_trials = TRIALS.new()
	_trials.name = "Objectives"
	root.add_child(_trials)
	_trials.build(_player, _session, ANCHORS)


func _main() -> void:
	_suite = "garden"
	await _test_garden_logic()
	await _test_garden_play()
	_suite = "weights"
	await _test_weights_logic()
	await _test_weights_play()
	_suite = "partial"
	await _test_partial()
	_suite = "ridge"
	await _test_ridge()
	_suite = "layout"
	await _test_layout()
	check(_checks >= 120, "regression ran to completion: %d checks" % _checks)
	print("lighthouse_trials_regression: %d checks, %d failed" % [_checks, _failed.size()])
	for line in _failed:
		print("  FAIL " + line)
	quit(0 if _failed.is_empty() else 1)


func _interact(item: Node) -> bool:
	if not item.can_interact(_player):
		return false
	return item.interact(_player)

# ============================================================================================================ garden

func _test_garden_logic() -> void:
	var solved_states: Array = []
	var ends := {}
	var finite := true
	var face_stops := true
	for code in 1024:
		var state: Array[int] = []
		var rest := code
		for _i in 5:
			state.append(rest % 4)
			rest = floori(rest / 4.0)
		var t: Dictionary = GARDEN.trace_state(state)
		var pts: Array = t["points"]
		ends[t["end"]] = true
		finite = finite and pts.size() <= GARDEN.MAX_STEPS + 2 and t["end"] in [&"lens", &"wall", &"pillar", &"face", &"loop"]
		for p: Vector2 in pts:
			finite = finite and is_finite(p.x) and is_finite(p.y) and absf(p.x) <= 4.9 and absf(p.y) <= 4.9
		if t["solved"]:
			solved_states.append(state)
		if t["end"] == &"face":
			face_stops = face_stops and (t["outcomes"] as Array).back().ends_with("terserap")
	check(finite, "every one of 1024 mirror states traces to a finite, in-bounds ray")
	check(face_stops, "a face-on mirror always ends the ray as absorbed")
	check(ends.has(&"wall") and ends.has(&"pillar") and ends.has(&"face") and ends.has(&"lens"), "walls, pillar, absorbing mirror and lens all occur: %s" % [ends.keys()])
	check(solved_states.size() == 4, "exactly the four E-variants solve it (%d solved)" % solved_states.size())
	for state: Array in solved_states:
		check(state.slice(0, 4) == [3, 3, 0, 3], "solved states need A=135 B=135 C=0 D=135: %s" % [state])
	# Hand-checked edge cases.
	var start: Dictionary = GARDEN.trace_state(GARDEN.START)
	check(not start["solved"] and start["hits"] == ["A"] and start["end"] == &"wall", "start: ray turns south at A and ends at the wall")
	var edge: Dictionary = GARDEN.trace_state([0, 0, 0, 0, 3])
	check(edge["hits"] == ["A", "E"] and edge["end"] == &"pillar" and edge["outcomes"][0] == "A: lurus", "edge-on A passes straight, E turns north into the pillar: %s" % [edge["outcomes"]])
	var face: Dictionary = GARDEN.trace_state([2, 0, 0, 0, 0])
	check(face["end"] == &"face" and face["hits"] == ["A"], "face-on A (90 deg) absorbs the ray")
	var back: Dictionary = GARDEN.trace_state([3, 3, 3, 3, 3])
	check(back["end"] == &"wall" and back["hits"] == ["A", "B", "C"], "A north, B east, C north: ends at the wall without reaching the lens: %s %s" % [back["hits"], back["end"]])
	var lens_wrong: Dictionary = GARDEN.trace_state([3, 3, 0, 0, 0])
	check(lens_wrong["end"] == &"wall" and not lens_wrong["solved"], "D edge-on lets the ray run past the lens column to the wall")
	var best: Dictionary = GARDEN._best_solution(GARDEN.START)
	check(best["presses"] == 7 and best["state"] == [3, 3, 0, 3, 3], "cheapest solution from the start is 7 presses: %s" % [best])


func _test_garden_play() -> void:
	_fresh()
	await frames(3)
	var g: Node3D = _trials.get_module(&"symbol")
	check(g == _trials.get_mirror_garden() and g.get_mirror_count() == 5, "five fixed mirrors")
	check(not g.is_solved() and not Kit_is(&"symbol_pillars"), "unsolved at start")
	var pieces: Array = g.get_beam_pieces()
	var visible: int = pieces.filter(func(p: Node3D) -> bool: return p.visible).size()
	check(visible == (g.get_trace()["points"] as Array).size() - 1 and visible >= 2, "visible beam pieces equal trace segments (%d)" % visible)
	var order: Array = g.get_press_order()
	check(order == [0, 0, 1, 2, 3, 3, 3], "press order from the start: %s" % [order])
	var item: Node = g.get_mirror_interactable(0)
	check(item.get_prompt().contains("45°") and item.get_prompt().contains("90°"), "prompt names current and next angle: %s" % item.get_prompt())
	check(g.get_angles() == [45, 90, 135, 0, 135], "start angles")
	# Real presses: the beam changes with each; solved only after the last.
	var before: Array = g.get_trace()["points"]
	for n in order.size():
		var ok := _interact(g.get_mirror_interactable(order[n]))
		check(ok, "mirror press %d accepted" % n)
		check(g.is_solved() == (n == order.size() - 1), "solved only after the last press (n=%d)" % n)
	check(g.get_trace()["end"] == &"lens" and g.get_trace()["hits"] == ["A", "B", "C", "D"], "trace reaches the lens via A B C D: %s" % [g.get_trace()["hits"]])
	check(g.get_trace()["points"] != before, "beam path changed")
	check(Kit_is(&"symbol_pillars"), "session flag symbol_pillars set")
	await frames(3)
	for body: StaticBody3D in g.get_seal_bodies():
		check(body.collision_layer == 0, "gate collision removed")
	check(_stand_free(g.get_artifact_stand()), "garden artifact stand is free once the gate is open")
	check(not _interact(g.get_mirror_interactable(1)) and not g.rotate_mirror(1), "solved mirrors lock (no way to break it)")
	check(g.get_press_order().is_empty(), "no presses needed when solved")
	var artifact: Node = g.get_artifact()
	check(_interact(artifact) and _session.is_collected(&"forest_artifact") and not _interact(artifact), "artifact collected once")
	await frames(70)
	var live: int = (g.get_beam_pieces().filter(func(p: Node3D) -> bool: return p.visible)).size()
	check(live == (g.get_trace()["points"] as Array).size() - 1, "beam fully revealed after the stepping animation (%d)" % live)
	# Rebuild from the saved flag: solved, open and consistent.
	var saved: Dictionary = _session.puzzle_progress.duplicate()
	_fresh(saved)
	await frames(3)
	g = _trials.get_module(&"symbol")
	check(g.is_solved() and g.get_trace()["solved"] and g.get_seal_bodies()[0].collision_layer == 0, "rebuilt garden shows solved trace and open gate")
	# Unsolved mid-way state never reaches the lens even after a full lap of one mirror.
	_fresh()
	await frames(2)
	g = _trials.get_module(&"symbol")
	for _i in 4:
		g.rotate_mirror(4)
	check(not g.is_solved() and g.get_angles() == [45, 90, 135, 0, 135], "four presses wrap a mirror back to its angle, never dead-ending")


func Kit_is(key: StringName) -> bool:
	return bool(_session.puzzle_progress.get(key, false))


# ============================================================================================================ weights

func _test_weights_logic() -> void:
	# Every arrangement of 4 crates on 6 slots can reach balance (no dead end) and presses never collide.
	var states := 0
	var stuck := 0
	var longest := 0
	for a in 6:
		for b in 6:
			for c in 6:
				for d in 6:
					var s: Array[int] = [a, b, c, d]
					var uniq := {}
					for v in s:
						uniq[v] = true
					if uniq.size() != 4:
						continue
					states += 1
					var plan: Dictionary = WEIGHTS._plan(s)
					var order: Array = plan["order"]
					var walk := s.duplicate()
					for crate: int in order:
						walk[crate] = WEIGHTS.next_free(walk, crate)
					var seen := {}
					for v: int in walk:
						seen[v] = true
					if seen.size() != 4:
						stuck += 1
					var t: Dictionary = WEIGHTS.torques(walk)
					if t["north"] != t["south"]:
						stuck += 1
					longest = maxi(longest, order.size())
	check(states == 360, "360 arrangements enumerated")
	check(stuck == 0, "every arrangement has a press order that ends balanced (%d problems)" % stuck)
	check(longest <= 8, "worst case needs at most %d presses" % longest)
	var from_start: Dictionary = WEIGHTS._plan(WEIGHTS.START_SLOTS)
	check((from_start["order"] as Array).size() == 4, "fresh start needs 4 presses: %s" % [from_start["order"]])
	var t0: Dictionary = WEIGHTS.torques(WEIGHTS.START_SLOTS)
	check(t0["north"] == 16 and t0["south"] == 5, "start torques 16 vs 5")


func _test_weights_play() -> void:
	_fresh()
	await frames(3)
	var w: Node3D = _trials.get_module(&"energy")
	check(w == _trials.get_weight_room() and w.get_crate_count() == 4 and w.get_crate_weights() == [2, 3, 4, 5], "four crates 2..5 kg")
	check(not w.is_solved(), "unsolved at start")
	check(w._pivot.rotation_degrees.x < -5.0, "beam tilts toward the heavy north arm (%.1f)" % w._pivot.rotation_degrees.x)
	check(w._board_text.text.contains("Utara: 16") and w._board_text.text.contains("Selatan: 5") and w._board_text.text.contains("Selisih 11") and w._board_text.text.contains("Utara"), "board shows both torques and the verdict")
	check(w._bar_north.scale.x > w._bar_south.scale.x * 2.0, "comparison bars: north longer")
	var slots_before: Array = w.get_slots()
	var ok := _interact(w.get_crate_interactable(3))
	check(ok and w.get_slots()[3] == 4 and w.get_slots().size() == 4, "crate 3 moves to the next free slot (south, distance 2)")
	# Skips occupied: crate 2 (slot 2) -> next free from 2 is 3 (free now).
	_interact(w.get_crate_interactable(2))
	check(w.get_slots()[2] == 3, "crate moves into the freed slot")
	_interact(w.get_crate_interactable(1))
	var distinct := {}
	for s: int in w.get_slots():
		distinct[s] = true
	check(distinct.size() == 4, "crates never share a slot")
	check(w.get_crate_stand(2).x == w.to_global(Vector3(-2.4, 0, 0)).x, "stand follows the crate")
	# Solve from wherever we are by the reported order.
	var order: Array = w.get_press_order()
	for n in order.size():
		check(not w.is_solved(), "not solved before the last press")
		check(_interact(w.get_crate_interactable(order[n])), "press %d accepted" % n)
	check(w.is_solved() and Kit_is(&"energy_path"), "balance solves and sets energy_path")
	check(w.get_torques()["north"] == w.get_torques()["south"], "torques equal")
	await frames(3)
	check(w.get_seal_bodies()[0].collision_layer == 0 and w.get_seal_bodies()[1].collision_layer == 0, "gate open")
	check(_stand_free(w.get_artifact_stand()), "weights artifact stand is free once the gate is open")
	check(not _interact(w.get_crate_interactable(0)) and not w.press_crate(0), "solved crates lock")
	check(_interact(w.get_artifact()) and _session.is_collected(&"energy_artifact"), "artifact collected")
	var saved: Dictionary = _session.puzzle_progress.duplicate()
	_fresh(saved)
	await frames(3)
	w = _trials.get_module(&"energy")
	check(w.is_solved() and w.get_torques()["north"] == w.get_torques()["south"] and w.get_seal_bodies()[0].collision_layer == 0, "rebuilt room is balanced and open")
	check(slots_before == [0, 1, 2, 3], "start slots")

# ============================================================================================================ ridge

func _test_ridge() -> void:
	_fresh()
	await frames(3)
	var r: Node3D = _trials.get_module(&"summit")
	check(r == _trials.get_cliff_ridge() and not r.is_shortcut_open() and not r.is_solved(), "ridge starts closed, artifact uncollected")
	check(_trials.get_artifacts().keys().size() == 3, "three artifact pickups with ids: %s" % [_trials.get_artifacts().keys()])
	for id: StringName in [&"forest_artifact", &"energy_artifact", &"summit_artifact"]:
		check(_trials.get_artifacts().has(id), "artifact %s present" % id)
	# Handle before artifact: allowed and permanent; artifact can still be taken afterwards.
	var opened := [0]
	r.shortcut_opened.connect(func() -> void: opened[0] += 1)
	var lever: Node = r.get_shortcut_lever()
	check(_interact(lever) and r.is_shortcut_open() and Kit_is(&"summit_shortcut"), "handle opens the shortcut and records it")
	check(not _interact(lever) and not r.open_shortcut() and opened[0] == 1, "one-way: second pull refused, signal once")
	check(_interact(r.get_artifact()) and r.is_solved(), "artifact still collectable after the handle")
	check(r._handle_label.text.contains("terbuka"), "handle text states the shortcut is open")
	var saved: Dictionary = _session.puzzle_progress.duplicate()
	_fresh(saved)
	await frames(3)
	r = _trials.get_module(&"summit")
	check(r.is_shortcut_open() and not r.get_shortcut_lever().can_interact(_player), "rebuilt ridge: shortcut open and handle spent")
	# Other order: artifact first.
	_fresh()
	await frames(2)
	r = _trials.get_module(&"summit")
	check(_interact(r.get_artifact()) and not r.is_shortcut_open(), "artifact first does not open the shortcut")
	check(_interact(r.get_shortcut_lever()) and r.is_shortcut_open(), "handle after artifact opens it")

# ============================================================================================================ layout

func _test_layout() -> void:
	_fresh()
	await frames(4)
	var space := root.world_3d.direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	for id: StringName in [&"symbol", &"energy", &"summit"]:
		var m: Node3D = _trials.get_module(id)
		var limit := 4.5 if id == &"summit" else 5.2
		var worst := 0.0
		for body: StaticBody3D in m.find_children("*", "StaticBody3D", true, false):
			for shape_node: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
				var local := m.to_local(body.global_position)
				var half := Vector3.ZERO
				if shape_node.shape is BoxShape3D:
					var size := (shape_node.shape as BoxShape3D).size * 0.5
					var basis := body.global_transform.basis
					half = Vector3(absf(basis.x.x) * size.x + absf(basis.y.x) * size.y + absf(basis.z.x) * size.z, 0.0,
							absf(basis.x.z) * size.x + absf(basis.y.z) * size.y + absf(basis.z.z) * size.z)
				elif shape_node.shape is CylinderShape3D:
					half = Vector3.ONE * (shape_node.shape as CylinderShape3D).radius
				worst = maxf(worst, maxf(absf(local.x) + half.x, absf(local.z) + half.z))
		check(worst <= limit + 0.01, "%s colliders stay within +/-%.1f m (worst %.2f)" % [id, limit, worst])
	# Stands: free for a player capsule and inside interact range of their target.
	var g: Node3D = _trials.get_module(&"symbol")
	for i in g.get_mirror_count():
		_check_stand(space, query, g.get_mirror_stand(i), g.get_mirror_interactable(i), "mirror %d" % i)
	# (garden artifact stand: see _test_garden_play)
	var w: Node3D = _trials.get_module(&"energy")
	for slot in 6:
		var stand: Vector3 = w.to_global(Vector3(WEIGHTS.STAND_X, 0, WEIGHTS.SLOT_Z[slot]))
		var target: Vector3 = w.to_global(Vector3(WEIGHTS.BEAM_X, 0.5, WEIGHTS.SLOT_Z[slot]))
		_check_stand(space, query, stand, null, "slot %d" % slot)
		check(Vector3(stand.x, 0, stand.z).distance_to(Vector3(target.x, 0, target.z)) <= REACH, "slot %d stand within reach" % slot)
	# The artifact stands are checked free after the gate opens (the closed gate legitimately blocks them).
	var r: Node3D = _trials.get_module(&"summit")
	_check_stand(space, query, r.get_shortcut_stand(), r.get_shortcut_lever(), "ridge handle")
	_check_stand(space, query, r.get_artifact_stand(), r.get_artifact(), "ridge artifact")
	# Gate closed: the artifact stand is still reachable, the artifact itself is behind the closed seal (collision).
	var seal_hit := false
	for body: StaticBody3D in g.get_seal_bodies():
		seal_hit = seal_hit or body.collision_layer == 1
	check(seal_hit, "closed gate collides")
	# Legible labels at the real camera: world height of text >= 0.15 m and outlined.
	var small: Array[String] = []
	for label: Label3D in _trials.find_children("*", "Label3D", true, false):
		if label.text.strip_edges() == "":
			continue
		if label.font_size * label.pixel_size < 0.15 and label.text.length() > 2:
			small.append(label.text.left(20))
	check(small.is_empty(), "no illegibly small labels: %s" % [small.slice(0, 5)])
	var all_labels: Array = _trials.find_children("*", "Label3D", true, false)
	check(all_labels.size() >= 30, "styled labels present (%d)" % all_labels.size())
	# No gameplay hazards or timers in the modules.
	check(_trials.find_children("*", "Timer", true, false).is_empty() and _trials.find_children("*", "Area3D", true, false).is_empty(), "no timers or damage areas")


func _check_stand(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, stand: Vector3, target: Node3D, label: String) -> void:
	query.transform = Transform3D(Basis.IDENTITY, stand + Vector3(0, 0.95, 0))
	check(space.intersect_shape(query, 1).is_empty(), "%s: stand is free for a player capsule" % label)
	if target != null:
		var focus: Vector3 = target.get_focus_point()
		check(stand.distance_to(focus) <= REACH + 0.3 and Vector2(stand.x - target.global_position.x, stand.z - target.global_position.z).length() <= REACH, "%s: stand within reach of target" % label)


func _stand_free(stand: Vector3) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, stand + Vector3(0, 0.95, 0))
	return root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty()


## One non-solving E input on each unsolved puzzle, then a rebind from a COPY of the session progress: exact restore.
func _test_partial() -> void:
	_fresh()
	await frames(3)
	var g: Node3D = _trials.get_module(&"symbol")
	var w: Node3D = _trials.get_module(&"energy")
	var changes := [0]
	_session.status_changed.connect(func() -> void: changes[0] += 1)
	check(not _session.puzzle_progress.has(&"lighthouse_mirror_angles") and not _session.puzzle_progress.has(&"lighthouse_weight_slots"), "fresh session stores no partial keys before an input")
	check(_interact(g.get_mirror_interactable(4)) and not g.is_solved(), "one non-solving mirror input")
	check(_interact(w.get_crate_interactable(3)) and not w.is_solved(), "one non-solving crate input")
	check(changes[0] >= 2, "session.status_changed emitted for each mutation (%d)" % changes[0])
	var angles: Variant = _session.puzzle_progress.get(&"lighthouse_mirror_angles")
	var slots: Variant = _session.puzzle_progress.get(&"lighthouse_weight_slots")
	check(angles == [1, 2, 3, 0, 0] and slots == [0, 1, 2, 4], "stored indices: %s %s" % [angles, slots])
	var before_angles: Array = g.get_angles()
	var before_slots: Array = w.get_slots()
	# Aliasing: further moves must not rewrite what was already stored.
	var stored: Array = (angles as Array).duplicate()
	g.rotate_mirror(4)
	check(stored == [1, 2, 3, 0, 0] and angles != _session.puzzle_progress[&"lighthouse_mirror_angles"], "stored copy is not aliased to live state")
	g.rotate_mirror(4)
	g.rotate_mirror(4)
	g.rotate_mirror(4)
	var saved: Dictionary = _session.puzzle_progress.duplicate(true)
	check(saved[&"lighthouse_mirror_angles"] == [1, 2, 3, 0, 0], "a full lap stores the same indices again")
	_fresh(saved)
	await frames(3)
	g = _trials.get_module(&"symbol")
	w = _trials.get_module(&"energy")
	check(g.get_angles() == before_angles and not g.is_solved(), "mirror orientations restored exactly: %s" % [g.get_angles()])
	check(w.get_slots() == before_slots and not w.is_solved(), "crate slots restored exactly: %s" % [w.get_slots()])
	check(g.get_trace()["hits"] == GARDEN.trace_state([1, 2, 3, 0, 0])["hits"], "restored beam matches the restored angles")
	check(w._pivot.rotation_degrees.x != 0.0 and w._board_text.text.contains("Utara"), "restored beam tilt and board match")
	# Invalid stored data falls back to the fresh state instead of half-applying.
	_fresh({&"lighthouse_mirror_angles": [1, 2, 3, 9, 0], &"lighthouse_weight_slots": [0, 0, 1, 2]})
	await frames(2)
	check(_trials.get_module(&"symbol").get_angles() == [45, 90, 135, 0, 135] and _trials.get_module(&"energy").get_slots() == [0, 1, 2, 3], "invalid partial data is ignored")
	# Solving still wins over stale partial data, and the solved view is the solution.
	_fresh({&"symbol_pillars": true, &"energy_path": true, &"lighthouse_mirror_angles": [1, 2, 3, 0, 3], &"lighthouse_weight_slots": [0, 1, 2, 3]})
	await frames(2)
	check(_trials.get_module(&"symbol").is_solved() and _trials.get_module(&"symbol").get_trace()["solved"] and _trials.get_module(&"energy").is_solved(), "solved provenance beats partial data")
