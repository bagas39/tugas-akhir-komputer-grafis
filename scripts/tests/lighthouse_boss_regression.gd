extends "res://scripts/tests/island_completion_regression.gd"
## Penjaga Mercusuar (Pulau 3) consumer-level regression with the real Player, Interactor, Health and Session.
## Covers the signature "Jalur Cahaya" attack (three light lanes): phase-one and phase-two geometry, target lock (the lanes track
## before the lock and never move afterwards), the DISPLAYED lanes against the real damage consumer (inside = exactly one hit,
## the gap between lanes and the outside = untouched), block, dodge, and a real lethal strike -> retry with the exact altar
## snapshot (HP / stamina / ramuan) and a clean first chain. Beacon/dock gating and Continue are covered elsewhere.
## Fixture: a v4 save (two cleared predecessor sessions, Pulau 3 active) loaded in memory; other enemies' AI is off; the player is
## placed inside or outside the DISPLAYED lanes (never by editing boss state); phase and death come from real Health damage.
## Assumptions: boss anchor/artifact consoles come from the generated third island (`island_game.boss`, `get_world_anchor`).
## USER SAVE SAFETY: the base class redirects the save path to scratch and verifies the real save bytes afterwards.
## Run: C:/Godot/godot.exe --headless --fixed-fps 60 --path . --script res://scripts/tests/lighthouse_boss_regression.gd -- --qa-no-save
## Options: --only=zones,lock,block,dodge,phase2,retry

const BEAM_DAMAGE := 28
const BEAM_WINDUP := 1.4
const SNAPSHOT_HP := 68
const SNAPSHOT_STAMINA := 49.0
const SNAPSHOT_POTIONS := 2

var game: Node
var player: Node
var boss: Node
var arena: Node


func _main() -> void:
	_suite = "lighthouse-boss"
	guard_user_save()
	var cleared := func(guard: String) -> Dictionary:
		return {"checkpoint_id": "camp", "checkpoint_transform": SAVE.encode_transform(Transform3D.IDENTITY), "collected": {},
			"killed": [guard], "puzzle_progress": {"gatekeeper_defeated": true, "gatekeeper_gate_open": true, "island_completed": true}}
	var state := {
		"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0))),
		"collected": {"forest_artifact": "artifact", "energy_artifact": "artifact", "summit_artifact": "artifact"},
		"killed": [], "puzzle_progress": {},
	}
	var saved := {"version": 4, "island_seed": 42, "procedural": false, "elapsed_seconds": 1.0, "active_island": 3,
		"tutorial_step": 0, "at_voyage_map": false,
		"completed_island_sessions": {"1": cleared.call("g1"), "2": cleared.call("g2")},
		"session": state, "player": {"hp": SNAPSHOT_HP, "stamina": SNAPSHOT_STAMINA, "potions": SNAPSHOT_POTIONS}}
	game = load_game(saved)
	await frames(10)
	await teleport(game, game.get_world_anchor(&"boss_checkpoint"))
	await frames(10)
	quiet_enemies()
	player = game.player
	boss = game.boss
	arena = boss.get_arena()
	player.stamina_regen = 0.0
	if not check(game.island_index == 3 and boss.lighthouse_variant and not boss.tidal_variant and not paused, "fixture is the unpaused Pulau 3 with the lighthouse variant"):
		quit(1)
		return
	for id: StringName in ARTIFACTS:
		check(await use(game, arena.consoles[id], SOCKET_OFFSETS), "socket accepts %s" % id)
	player.get_health().current_health = SNAPSHOT_HP
	player.stamina = SNAPSHOT_STAMINA
	player.potion_count = SNAPSHOT_POTIONS
	check(await use(game, arena.altar, ALTAR_OFFSETS), "real altar starts Penjaga Mercusuar")
	check(await until(func(): return boss.get_mode_name() == &"fighting", 8.0), "wake enters combat")
	check(snapshot_is(boss.get_snapshot(), SNAPSHOT_HP, SNAPSHOT_STAMINA, SNAPSHOT_POTIONS), "altar snapshot is the exact HP/stamina/ramuan")
	var hud: Dictionary = boss.get_hud_state()
	check(hud["name"] == "Penjaga Mercusuar" and hud["phase"] == 1 and hud["hp"] == 420 and hud["max_hp"] == 420, "fight opens as phase one at full health, unbuffed")
	player.stamina = player.max_stamina

	var only := ""
	for argument in _args:
		if argument.begins_with("--only="):
			only = argument.substr(7)
	var sections := {"zones": _test_zones, "lock": _test_lock, "block": _test_block, "dodge": _test_dodge,
		"phase2": _test_phase_two, "retry": _test_retry}
	for name: String in sections:
		if only.is_empty() or only.split(",").has(name):
			await (sections[name] as Callable).call()

	Input.action_release(&"block")
	Input.action_release(&"dodge")
	await shutdown_cleanly()
	_suite = "save-guard"
	restore_user_save()
	check(not only.is_empty() or _checks >= 90, "lighthouse boss regression ran all cases (%d checks)" % _checks)
	print("lighthouse_boss_regression: %d checks, %d failed" % [_checks, _failed.size()])
	for line in _failed:
		print("  FAIL " + line)
	quit(0 if _failed.is_empty() else 1)


# ===================================================================================================== sections

## [label, lateral metres from the boss's aim line at lock, expected hit]. Phase one: three 2.4 m lanes 6.2 m apart.
func _test_zones() -> void:
	_suite = "zones"
	var cases := [
		["centre lane", 0.0, true], ["inside centre lane edge", 1.0, true], ["body circle touching the lane edge", 1.5, true],
		["just beside the centre lane", 2.0, false], ["middle of the gap", 3.1, false], ["other gap", -3.1, false],
		["left flank lane", -6.2, true], ["right flank lane", 6.2, true], ["beyond the flank lane", 9.5, false],
		["behind the boss", 0.0, false],
	]
	for c: Array in cases:
		var spec := {"lateral": c[1]}
		if c[0] == "behind the boss":
			spec = {"ahead": -3.0, "lateral": 0.0}
		var r := await strike(spec)
		var expected: bool = c[2]
		check(r["lanes"] == 3 and r["visible_whole_strike"] and not r["leak"], "%s: three lanes stay visible from wind-up to the last active tick and vanish in recovery" % c[0])
		check(r["zone_contains"] == expected, "%s: the displayed lanes %s the player" % [c[0], "cover" if expected else "exclude"])
		check(r["damage"].size() == (1 if expected else 0), "%s: damage %s the displayed lanes (%s)" % [c[0], "matches" if r["damage"].size() == (1 if expected else 0) else "contradicts", r["damage"]])
		if expected:
			check(r["damage"][0][0] == BEAM_DAMAGE and not r["damage"][0][1], "%s: one full %d hit and no second tick" % [c[0], BEAM_DAMAGE])
			check(r["hp"] == 100 - BEAM_DAMAGE, "%s: HP lost exactly once" % c[0])
		else:
			check(r["hp"] == 100, "%s: untouched in the safe space" % c[0])
		check(r["lock_stable"] and is_equal_approx(r["windup"], BEAM_WINDUP), "%s: warning lasts %.2f s and the locked lanes never move" % [c[0], BEAM_WINDUP])


func _test_lock() -> void:
	_suite = "lock"
	var r := await strike({"retarget": true, "ahead": -3.0, "lateral": 0.0})
	check(r["yaw_swing"] > 0.15, "the lanes still track a moving target before they lock")
	check(r["lock_stable"], "after locking, lane geometry and facing never follow the player")
	check(r["damage"].is_empty(), "stepping behind the boss after the lock avoids every lane")
	check(r["lock_time"] > 0.8 and r["lock_time"] < 1.1, "the lock lands at about 68%% of the wind-up (%.2f s)" % r["lock_time"])


func _test_block() -> void:
	_suite = "block"
	var r := await strike({"block": true})
	check(r["damage"].size() == 1 and r["damage"][0][1], "a held guard blocks the beam")
	if r["damage"].size() == 1:
		check(r["damage"][0][0] == 7, "blocked beam damage is 7 (got %d)" % r["damage"][0][0])
		var drained: float = float(r["damage"][0][5]) - float(r["damage"][0][3])
		check(absf(drained - 22.4) < 0.8, "the blocked impact drains 22.4 stamina (drained %.2f)" % drained)
	check(r["hp"] == 93, "HP only loses the reduced hit")
	var broken := await strike({"block": true, "stamina_at_active": 10.0})
	check(broken["damage"].size() == 1 and not broken["damage"][0][1] and broken["damage"][0][0] == BEAM_DAMAGE, "an unaffordable guard breaks and takes the full %d" % BEAM_DAMAGE)
	Input.action_release(&"block")


func _test_dodge() -> void:
	_suite = "dodge"
	var hit := await strike({})
	check(hit["damage"].size() == 1 and hit["hp"] == 100 - BEAM_DAMAGE, "control without dodging takes %d" % BEAM_DAMAGE)
	var r := await strike({"dodge": true})
	check(r["damage"].is_empty() and r["hp"] == 100, "a dodge timed into the strike avoids the beam (%s, dodges %d)" % [r["damage"], r["dodges"]])
	check(r["dodges"] == 1 and player.stamina <= player.max_stamina - 25.0 + 0.01, "the dodge really spent 25 stamina")


func _test_phase_two() -> void:
	_suite = "phase2"
	var health: Node = boss.get_boss_health()
	health.apply_damage(209)
	check(boss.get_hud_state()["phase"] == 1 and health.current_health == 211, "one point above half health is still phase one")
	health.apply_damage(1)
	check(boss.get_hud_state()["phase"] == 2 and health.current_health == 210, "exactly half health enters phase two")
	# Phase two: narrower spacing (5 m) and flank lanes fan outward 16 deg: at 5 m ahead they sit about 6.4 m off the aim line.
	var cases := [
		["centre lane", 0.0, true], ["middle of the gap", 3.2, false], ["other gap", -3.2, false],
		["left flank lane", -6.4, true], ["right flank lane", 6.4, true], ["beyond the flank lane", 10.0, false],
	]
	for c: Array in cases:
		var r := await strike({"lateral": c[1]})
		var expected: bool = c[2]
		check(r["lanes"] == 3 and r["visible_whole_strike"] and not r["leak"] and r["lock_stable"], "phase two %s: three locked lanes, visible until recovery" % c[0])
		check(r["zone_contains"] == expected and r["damage"].size() == (1 if expected else 0), "phase two %s: the displayed lanes %s the player and real damage agrees (%s)" % [c[0], "cover" if expected else "exclude", r["damage"]])
		if expected:
			check(r["damage"][0][0] == BEAM_DAMAGE and r["hp"] == 100 - BEAM_DAMAGE, "phase two %s: the same %d damage as phase one, once" % [c[0], BEAM_DAMAGE])
	var chain := await strike({"lateral": 3.2, "chain": true})
	check(chain["damage"].is_empty() and chain["lanes"] == 3, "a phase-two chain opening with the beam also leaves its gap untouched")


## A REAL lethal strike in the middle of phase two, then the retry: exact snapshot, whole phase-one boss, clean first strike.
func _test_retry() -> void:
	_suite = "retry"
	if boss.get_hud_state()["phase"] != 2:
		boss.get_boss_health().apply_damage(210)
	var r := await strike({"hp": 25, "keep_going": true})
	check(r["damage"].size() == 1 and boss.get_mode_name() == &"player_down" and player.is_dead(), "a real lethal beam sends the encounter to player_down")
	check(not any_shown() and boss.get_attack_state() == &"pause" and boss.get_attack_timing()["chain_index"] == 0, "player death clears every lane and the pending chain")
	check(await until(func(): return boss.get_mode_name() == &"rearmed", 12.0), "respawn returns the boss to the retry altar")
	check(not player.is_dead() and resources_match(resources(player), SNAPSHOT_HP, SNAPSHOT_STAMINA, SNAPSHOT_POTIONS), "retry restores the original resource snapshot, not a heal")
	var hud: Dictionary = boss.get_hud_state()
	check(hud["phase"] == 1 and hud["hp"] == 420 and not any_shown(), "boss is whole, phase one and shows no stale lane")
	var hp: int = player.get_health().current_health
	await frames(150)
	check(player.get_health().current_health == hp and boss.get_attack_state() == &"pause", "no stale strike reaches the rearmed player")
	check(await use(game, arena.altar, ALTAR_OFFSETS), "retry altar restarts the fight")
	check(await until(func(): return boss.get_mode_name() == &"fighting", 8.0), "retry enters combat again")
	check(snapshot_is(boss.get_snapshot(), SNAPSHOT_HP, SNAPSHOT_STAMINA, SNAPSHOT_POTIONS), "the retry keeps the original snapshot")
	player.stamina = player.max_stamina
	var gap := await strike({"lateral": 3.1})
	check(gap["lanes"] == 3 and gap["damage"].is_empty() and is_equal_approx(gap["windup"], BEAM_WINDUP), "the first strike after the retry is the clean phase-one beam and its gap is safe")
	var lane := await strike({"lateral": 0.0})
	check(lane["damage"].size() == 1 and lane["damage"][0][0] == BEAM_DAMAGE, "the first strike after the retry hits inside its lane for the unbuffed %d" % BEAM_DAMAGE)


# ===================================================================================================== helpers

func any_shown() -> bool:
	for tg in get_nodes_in_group(&"boss_telegraph"):
		if tg.is_shown():
			return true
	return false


func shown_polys() -> Array:
	var out := []
	for tg in get_nodes_in_group(&"boss_telegraph"):
		if tg.is_shown():
			out.append((tg.polygon as PackedVector2Array).duplicate())
	return out


func any_contains(pos: Vector3) -> bool:
	for tg in get_nodes_in_group(&"boss_telegraph"):
		if tg.is_shown() and tg.contains_circle(pos):
			return true
	return false


## Teleports onto the real floor under `pos` (a dodge is only accepted while grounded).
func put(pos: Vector3) -> void:
	var body: Node3D = boss.get_boss()
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 3.0, pos + Vector3.DOWN * 3.0, 1, [body.get_rid(), player.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	pos.y = (hit["position"].y + 0.03) if not hit.is_empty() else body.global_position.y + 0.1
	player.global_position = pos
	player.velocity = Vector3.ZERO


func place(ahead: float, right_offset: float) -> void:
	var body: Node3D = boss.get_boss()
	var forward: Vector3 = body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	put(body.global_position + forward * ahead + forward.cross(Vector3.UP).normalized() * right_offset)


func stand(distance: float) -> void:
	place(distance, 0.0)


func press(action: StringName, pressed: bool) -> void:
	var event: InputEvent = InputMap.action_get_events(action)[0].duplicate()
	if event is InputEventKey or event is InputEventMouseButton:
		event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Runs one forced beam against the real player. spec: lateral / ahead (metres from the boss at lock, default 5 ahead),
## retarget (step off the aim while it still tracks), block, stamina_at_active, dodge, chain, hp (health at the strike),
## keep_going (the strike is lethal: do not restore). Returns lanes, zone_contains, lock_stable, damage[[amount, blocked, ...]],
## hp, dodges, windup, lock_time, yaw_swing, visible_whole_strike, leak.
func strike(spec: Dictionary) -> Dictionary:
	Input.action_release(&"block")
	press(&"dodge", false)
	await physics_frame
	var guard: bool = spec.get("block", false)
	var damage: Array = []
	var before := [player.stamina]
	var received := func(amount: int, blocked: bool):
		damage.append([amount, blocked, 0, player.stamina, Engine.get_physics_frames(), before[0]])
	player.damage_taken.connect(received)
	var forced := false
	for attempt in 4:
		if guard:
			Input.action_press(&"block")
		check(await until(func(): return boss.get_attack_state() == &"pause", 14.0), "beam: ready for a forced attack")
		player.get_health().restore_full()
		if spec.has("hp"):
			player.get_health().current_health = int(spec["hp"])
		player.stamina = player.max_stamina
		stand(4.0)
		damage.clear()
		if guard:
			await until(func(): return player.is_blocking(), 0.3)
		if boss.force_attack(&"beam", spec.get("chain", false)):
			forced = true
			break
	check(forced, "beam: force_attack accepted")
	var r := {"lanes": 0, "zone_contains": false, "lock_stable": true, "windup": 0.0, "lock_time": 0.0, "yaw_swing": 0.0,
		"visible_whole_strike": true, "leak": false, "dodges": 0, "finished": false}
	var locked_polys: Array = []
	var locked_yaw := 0.0
	var first_yaw := 0.0
	var fixed := Vector3.ZERO
	var press_tick := -10
	var recovery_ticks := 0
	var ticks_in_windup := 0
	var started := false
	for tick in 900:
		before[0] = player.stamina  # last sample before a hit: excludes the guard-hold drain over the wind-up
		var state: StringName = boss.get_attack_state()
		var timing: Dictionary = boss.get_attack_timing()
		if state == &"windup" and not started:
			started = true
			r["windup"] = float(timing["duration"])
			first_yaw = boss.get_boss().global_rotation.y
		if state == &"windup" or state == &"active":
			r["visible_whole_strike"] = r["visible_whole_strike"] and any_shown()
		if state == &"windup" and not bool(timing["locked"]):
			ticks_in_windup += 1
			if spec.get("retarget", false) and ticks_in_windup > 3:
				place(1.5, 5.0)
			else:
				stand(4.0)
			r["yaw_swing"] = absf(angle_difference(first_yaw, boss.get_boss().global_rotation.y))
		if (state == &"windup" or state == &"active") and bool(timing["locked"]):
			if locked_polys.is_empty():
				r["lock_time"] = float(timing["elapsed"])
				locked_polys = shown_polys()
				locked_yaw = boss.get_boss().global_rotation.y
				r["lanes"] = locked_polys.size()
				place(float(spec.get("ahead", 5.0)), float(spec.get("lateral", 0.0)))
				fixed = player.global_position
				r["zone_contains"] = any_contains(fixed)
			else:
				r["lock_stable"] = r["lock_stable"] and shown_polys() == locked_polys and is_equal_approx(locked_yaw, boss.get_boss().global_rotation.y)
			put(fixed)
		if state == &"active" and spec.has("stamina_at_active") and not r.get("stamina_set", false):
			r["stamina_set"] = true
			player.stamina = float(spec["stamina_at_active"])
		if state == &"active" and spec.get("dodge", false) and not r.get("dodged", false):
			# Beam hit resolves 0.135 s into the 0.45 s active phase; press inside the safe window (repeat once if a press is dropped).
			if player.is_dodging():
				r["dodged"] = true
			elif float(timing["elapsed"]) >= 0.045 and float(timing["elapsed"]) <= 0.125 and tick >= press_tick + 2:
				press(&"dodge", true)
				press_tick = tick
				if not r.get("pressed", false):
					r["pressed"] = true
					r["dodges"] = 1
		if tick == press_tick + 2:
			press(&"dodge", false)
		if state == &"recovery":
			recovery_ticks += 1
			if recovery_ticks > 1 and any_shown():
				r["leak"] = true
			if recovery_ticks >= 4:
				r["finished"] = true
				break
		if boss.get_mode_name() != &"fighting" and started:
			break
		await physics_frame
	press(&"dodge", false)
	r["hp"] = player.get_health().current_health
	player.damage_taken.disconnect(received)
	Input.action_release(&"block")
	r["damage"] = damage
	return r
